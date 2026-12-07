local encounters = HudMap3D:GetModule("Encounters")
local HudMap3D = _G.HudMap3D
local UnitName, UnitIsDead = _G.UnitName, _G.UnitIsDead
local parent = HudMap3D
local L = LibStub("AceLocale-3.0"):GetLocale("HudMap3D")
local SN = parent.SN

local function register(e)
	encounters:RegisterEncounterMarker(e)
	return e
end

local free = parent.free

------------------------------------------------------------
-- 共用動畫
------------------------------------------------------------
-- 範圍預警（像 FF14）：外框先出現，內圈從中心慢慢填滿到施法結束，之後外框閃爍到消失
--   where：玩家名字（跟著人走）或 {x, y}（固定在地上）
local function Telegraph(where, radius, castTime, r, g, b, label, linger)
	local life = castTime + (linger or 1.5)
	local outer, fill
	if type(where) == "table" then
		outer = HudMap3D:PlaceRangeMarker("fatring", where[1], where[2], radius, life, r, g, b, 0.9)
		fill = HudMap3D:PlaceRangeMarker("glow", where[1], where[2], radius, life, r, g, b, 0.55)
	else
		outer = HudMap3D:PlaceRangeMarkerOnPartyMember("fatring", where, radius, life, r, g, b, 0.9)
		fill = HudMap3D:PlaceRangeMarkerOnPartyMember("glow", where, radius, life, r, g, b, 0.55)
	end
	register(outer:Appear():RegisterForAlerts())
	if label then outer:SetLabel(label) end
	register(fill:Charge(castTime))
	local token = outer.lifetime
	encounters:Delay(function()
		if not outer.freed and outer.lifetime == token then outer:Pulse(1.12, 0.22) end
	end, castTime)
	return outer, fill
end

-- 點名／追趕：準星轉圈＋外圈反轉＋脈動，名字標在上面（被點的是自己會寫「你！」）
local function Marked(name, radius, duration, r, g, b, label)
	local isMe = UnitIsUnit(name, "player")
	local ring = HudMap3D:PlaceRangeMarkerOnPartyMember("reticle", name, radius, duration, r, g, b, 0.95)
	ring:Appear():Rotate(360, 1.5):Pulse(1.25, 0.4)
	ring:SetLabel(isMe and ("|cffff3030你！|r " .. label) or (label .. "：" .. name), nil, nil, r, g, b, 1)
	local halo = HudMap3D:PlaceRangeMarkerOnPartyMember("targeting", name, radius * 1.7, duration, r, g, b, 0.6)
	halo:Rotate(-360, 3)
	return register(ring), register(halo)
end

-- 地上的危險區（持續一段時間）：慢慢轉的計時圈
local function GroundZone(x, y, radius, duration, r, g, b, label)
	local z = HudMap3D:PlaceRangeMarker("timer", x, y, radius, duration, r, g, b, 0.7)
	register(z:Appear():Rotate(360, duration):RegisterForAlerts())
	if label then z:SetLabel(label) end
	return z
end

local function IsMe(name) return name and UnitIsUnit(name, "player") end

-- 幫標記加上擁有者＋編號；FreeTagged 只會釋放「還是同一個」的標記（標記會被回收重用）
local tagSerial = 0
local function Tag(owner, ...)
	local list = {}
	for i = 1, select("#", ...) do
		local e = select(i, ...)
		if e then
			tagSerial = tagSerial + 1
			local id = "tag" .. tagSerial
			e:Identify(owner, id)
			list[#list + 1] = { e = e, id = id }
		end
	end
	return list
end
local function FreeTagged(owner, list)
	if not list then return end
	for _, x in ipairs(list) do free(x.e, owner, x.id) end
end

-- 是不是隊伍／團隊成員（排除怪物）
local function IsMember(name)
	return name and name ~= "" and (UnitInRaid(name) or UnitInParty(name) or UnitIsUnit(name, "player"))
end

-- 找某一隻怪（用 GUID）現在的目標：看自己的目標／專注／滑鼠指向，再看每個團員的目標
local function TargetOfGUID(guid)
	if not guid then return end
	for _, u in ipairs({ "target", "focus", "mouseover" }) do
		if UnitGUID(u) == guid then
			local n = UnitName(u .. "target")
			if IsMember(n) then return n end
		end
	end
	for index, unit in encounters.group() do
		if UnitGUID(unit .. "target") == guid then
			local n = UnitName(unit .. "targettarget")
			if IsMember(n) then return n end
		end
	end
end

-- 跟 DBM 一樣找首領技能目標：每 interval 秒看一次，最多 tries 次；換到「不是施法當下那個人」就是目標
local function ScanMobTarget(mobID, callback, tries, interval)
	local initial = encounters:GetMobTarget(mobID)
	local n = 0
	local function step()
		n = n + 1
		local t = encounters:GetMobTarget(mobID)
		if t and t ~= initial then return callback(t) end
		if n >= (tries or 15) then
			if t then callback(t) end
			return
		end
		encounters:Delay(function() step() end, interval or 0.02) -- 每次用新函式排程
	end
	step()
end

------------------------------------------------------------
-- 老一：骨刺領主馬洛加
------------------------------------------------------------
local marrowgar = {
	name = L["Marrowgar"],
	startEncounterIDs = 36612,
	endEncounterIDs = 36612,
	options = {
		spikeRadius = {
			name = L["Bone Spike Radius"],
			type = "range",
			min = 1,
			max = 5,
			step = 1,
			bigStep = 1
		},
		spikes = SN[73143],
		coldflame = SN[69146],
	},
	defaults = {
		spikeRadius = 3,
		spikesColor = {r = 1, g = 0, b = 0, a = 0.6},
		coldflameColor = {r = 0.3, g = 0.7, b = 1, a = 0.8},
	},
	spikes = {},
	lastFlame = 0,
	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		-- 骨刺（被串住的人）：準星＋脈動，打掉骨刺才消失
		if self:Option("spikesEnabled") and spellID == 69065 then
			local radius = self:Option("spikeRadius")
			local r, g, b = self:Option("spikesColor")
			FreeTagged(self, self.spikes[destName])
			self.spikes[destName] = Tag(self, Marked(destName, radius, 30, r, g, b, "骨刺"))
		-- 冷焰：自己踩到時腳下閃藍圈提醒離開
		elseif (spellID == 69146 or spellID == 70823 or spellID == 70824 or spellID == 70825) and self:Option("coldflameEnabled") then
			if IsMe(destName) and GetTime() - self.lastFlame > 2 then
				self.lastFlame = GetTime()
				local r, g, b = self:Option("coldflameColor")
				register(HudMap3D:PlaceRangeMarkerOnPartyMember("highlight", destName, 4, 2, r, g, b, 0.9):Pulse(1.3, 0.25):SetLabel("冷焰！快離開", nil, nil, r, g, b, 1))
			end
		end
	end,
	SPELL_AURA_REMOVED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 69065 then
			FreeTagged(self, self.spikes[destName])
			self.spikes[destName] = nil
		end
	end,
	-- 這個伺服器的 DBM：骨刺是「召喚」事件，來源＝被串住的人
	SPELL_SUMMON = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if (spellID == 69062 or spellID == 72669 or spellID == 72670) and self:Option("spikesEnabled") and IsMember(sourceName) then
			local radius = self:Option("spikeRadius")
			local r, g, b = self:Option("spikesColor")
			FreeTagged(self, self.spikes[sourceName])
			self.spikes[sourceName] = Tag(self, Marked(sourceName, radius, 30, r, g, b, "骨刺"))
		end
	end,
	-- 這個伺服器的 DBM：冷焰是「持續傷害」事件（踩在火裡每秒一次）
	SPELL_PERIODIC_DAMAGE = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if (spellID == 69146 or spellID == 70823 or spellID == 70824 or spellID == 70825) and self:Option("coldflameEnabled")
			and destGUID == UnitGUID("player") and GetTime() - self.lastFlame > 2 then
			self.lastFlame = GetTime()
			local r, g, b = self:Option("coldflameColor")
			register(HudMap3D:PlaceRangeMarkerOnPartyMember("highlight", UnitName("player"), 4, 2, r, g, b, 0.9):Pulse(1.3, 0.25):SetLabel("冷焰！快離開", nil, nil, r, g, b, 1))
		end
	end,
	SPELL_PERIODIC_MISSED = function(self, ...) return self.SPELL_PERIODIC_DAMAGE(self, ...) end,
}

------------------------------------------------------------
-- 老二：亡語女士
------------------------------------------------------------
local deathwhisper = {
	name = L["Lady Deathwhisper"],
	startEncounterIDs = 36855,
	endEncounterIDs = 36855,
	options = {
		mindControl = SN[71289],
		dnd = SN[71001],
		shade = SN[71426],
	},
	defaults = {
		mindControlColor = {r = 1, g = 0.35, b = 0, a = 0.4},
		dndColor = {r = 0.5, g = 0.2, b = 0.8, a = 0.7},
		shadeColor = {r = 0.6, g = 0.3, b = 1, a = 0.9},
	},
	zones = {},
	shadeTargets = {},
	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 71289 and self:Option("mindControlEnabled") then
			local r, g, b, a = self:Option("mindControlColor")
			register(HudMap3D:PlaceRangeMarkerOnPartyMember("timer", destName, 8, 12, r, g, b, a):Rotate(360, 12):Appear():RegisterForAlerts():SetLabel(destName))
		-- 枯萎凋零：有人踩到時，在那個位置標出 10 碼的範圍（附近 8 碼內已經有標的就不重複）
		elseif (spellID == 71001 or spellID == 72108 or spellID == 72109 or spellID == 72110) and self:Option("dndEnabled") then
			local x, y = HudMap3D:GetUnitPosition(destName)
			if not x or (x == 0 and y == 0) then return end
			local now = GetTime()
			for i = #self.zones, 1, -1 do
				local z = self.zones[i]
				if now - z.t > 10 then
					table.remove(self.zones, i)
				elseif (z.x - x) ^ 2 + (z.y - y) ^ 2 < 64 then
					return
				end
			end
			table.insert(self.zones, { x = x, y = y, t = now })
			local r, g, b = self:Option("dndColor")
			GroundZone(x, y, 10, 10, r, g, b, SN[71001])
		end
	end,
	-- 復仇之魂：召喚出來後，透過團員的目標找出它追的人
	SPELL_SUMMON = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 71426 and self:Option("shadeEnabled") then
			for _, d in ipairs({ 0.3, 0.8, 1.5, 2.5, 4 }) do
				encounters:Delay(function() self:ScanShade() end, d)
			end
		end
	end,
	ScanShade = function(self)
		local target = encounters:GetMobTarget(38222)
		if target and (not self.shadeTargets[target] or GetTime() - self.shadeTargets[target] > 6) then
			self.shadeTargets[target] = GetTime()
			local r, g, b = self:Option("shadeColor")
			Marked(target, 4, 8, r, g, b, "幽魂追")
		end
	end,
	-- 這個伺服器沒有召喚事件：改看首領施放「召喚幽魂」（跟 DBM 一樣）
	--   自己沒有目標時被強制切到亡語女士＝幽魂追的是你；同時掃描團員的目標找其他被追的人
	OnSummonSpirit = function(self)
		if not self:Option("shadeEnabled") then return end
		if GetTime() - (self.lastSummon or 0) < 5 then return end
		self.lastSummon = GetTime()
		self.hadTarget = UnitGUID("target") and true or false
		self.watchTargetUntil = GetTime() + 0.3
		for _, d in ipairs({ 0.3, 0.8, 1.5, 2.5, 4 }) do
			encounters:Delay(function() self:ScanShade() end, d)
		end
	end,
	OnTargetChanged = function(self)
		if self.hadTarget or not self.watchTargetUntil or GetTime() > self.watchTargetUntil then return end
		self.watchTargetUntil = nil
		if encounters.GuidToMobID[UnitGUID("target")] == 36855 then
			local r, g, b = self:Option("shadeColor")
			Marked(UnitName("player"), 4, 8, r, g, b, "幽魂追")
		end
	end,
}
do
	local f = CreateFrame("Frame")
	f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	f:RegisterEvent("PLAYER_TARGET_CHANGED")
	f:SetScript("OnEvent", function(self, event, unit, spellName)
		if event == "PLAYER_TARGET_CHANGED" then
			deathwhisper:OnTargetChanged()
		elseif spellName == SN[71426] and unit and encounters.GuidToMobID[UnitGUID(unit)] == 36855 then
			deathwhisper:OnSummonSpirit()
		end
	end)
end

------------------------------------------------------------
-- 老四：死亡使者薩魯法爾
------------------------------------------------------------
local saurfang = {
	name = SN[72378] and ("薩魯法爾") or "Saurfang",
	startEncounterIDs = 37813,
	endEncounterIDs = 37813,
	options = {
		bloodNova = SN[72378],
		mark = SN[72293],
		boiling = SN[72385],
	},
	defaults = {
		bloodNovaColor = {r = 1, g = 0.1, b = 0.1, a = 0.8},
		markColor = {r = 1, g = 0.2, b = 0.2, a = 0.9},
		boilingColor = {r = 1, g = 0.5, b = 0.1, a = 0.7},
	},
	marks = {},
	NovaTarget = function(self)
		local target = encounters:GetMobTarget(37813)
		if target then
			local r, g, b = self:Option("bloodNovaColor")
			-- 血液新星：打中目標和身邊 12 碼的人
			Telegraph(target, 12, 2, r, g, b, SN[72378] .. "：" .. target, 1)
		end
	end,
	SPELL_CAST_START = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if (spellID == 72378 or spellID == 73058 or spellID == 72380 or spellID == 72438 or spellID == 72439 or spellID == 72440) and self:Option("bloodNovaEnabled") then
			self.novaInvoker = self.novaInvoker or function() self:NovaTarget() end
			encounters:Delay(self.novaInvoker, 0.15)
		end
	end,
	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		-- 墮落勇士印記：骷髏＋紅圈，直到那個人死掉
		if spellID == 72293 and self:Option("markEnabled") then
			local r, g, b = self:Option("markColor")
			self:ClearMark(destName)
			self.marks[destName] = Tag(self,
				register(HudMap3D:PlaceRangeMarkerOnPartyMember("skull", destName, "26px", 600, 1, 1, 1, 1):Appear()),
				register(HudMap3D:PlaceRangeMarkerOnPartyMember("highlight", destName, 3, 600, r, g, b, 0.6):Rotate(360, 4)))
		-- 沸騰之血：小橘圈
		elseif (spellID == 72385 or spellID == 72441 or spellID == 72442 or spellID == 72443) and self:Option("boilingEnabled") then
			local r, g, b = self:Option("boilingColor")
			self.boils = self.boils or {}
			FreeTagged(self, self.boils[destName])
			self.boils[destName] = Tag(self, register(HudMap3D:PlaceRangeMarkerOnPartyMember("fuzzyring", destName, 3, 24, r, g, b, 0.7):Appear()))
		end
	end,
	ClearMark = function(self, name)
		FreeTagged(self, self.marks[name])
		self.marks[name] = nil
	end,
	SPELL_AURA_REMOVED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 72293 then
			self:ClearMark(destName)
		elseif spellID == 72385 or spellID == 72441 or spellID == 72442 or spellID == 72443 then
			if self.boils then FreeTagged(self, self.boils[destName]) self.boils[destName] = nil end
		end
	end,
	UNIT_DIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if destName then self:ClearMark(destName) end
	end,
}

------------------------------------------------------------
-- 膿腸
------------------------------------------------------------
local festergut = {
	name = L["Festergut"],
	startEncounterIDs = 36626,
	endEncounterIDs = 36626,
	options = {
		spores = SN[69279],
		gas = SN[69240],
	},
	defaults = {
		sporesColor = {r = 1, g = 0.5, b = 0, a = 0.8},
		gasColor = {r = 0.5, g = 0.5, b = 0, a = 0.8}
	},
	-- 氣體孢子：12 秒後爆炸，8 碼
	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 69279 and self:Option("sporesEnabled") then
			local r, g, b = self:Option("sporesColor")
			Telegraph(destName, 8, 12, r, g, b, SN[69279] .. "：" .. destName, 0.5)
		elseif (spellID == 69240 or spellID == 69248 or spellID == 71218 or spellID == 72272 or spellID == 72273 or spellID == 73019 or spellID == 73020) and self:Option("gasEnabled") then
			local r, g, b = self:Option("gasColor")
			Marked(destName, 8, 6, r, g, b, SN[69240])
		end
	end
}

------------------------------------------------------------
-- 腐臉
------------------------------------------------------------
local rotface = {
	name = L["Rotface"],
	startEncounterIDs = 36627,
	endEncounterIDs = 36627,
	options = {
		splash = L["Splash Zones"],
		infection = L["Infection Arrow"],
		vile = SN[72272],
	},
	defaults = {
		splashColor = {r = 0, g = 1, b = 0, a = 0.5},
		infectionColor = {r = 0, g = 1, b = 0, a = 0.8},
		vileColor = {r = 1, g = 0.5, b = 0, a = 0.8}
	},
	-- 防止重複觸發（感謝原作者的修正）
	lastSplash = 0,
	-- 大軟泥爆炸（施法 4 秒）：軟泥會飛到「爆炸當下每個人站的位置」
	--   施法中：每個人腳下一個跟著走、慢慢填滿的預警圈（提醒散開，圈內有別人會變紅）
	--   爆炸那一刻：在每個人當時的位置留下落點圈 6 秒
	showSplashes = function(self)
		local r, g, b = self:Option("splashColor")
		for index, unit in encounters.group() do
			local n = UnitName(unit)
			if n and not UnitIsDead(unit) then
				register(HudMap3D:PlaceRangeMarkerOnPartyMember("fatring", n, 6, 4, r, g, b, 0.8):Appear():RegisterForAlerts())
				register(HudMap3D:PlaceRangeMarkerOnPartyMember("glow", n, 6, 4, r, g, b, 0.4):Charge(4))
			end
		end
		encounters:Delay(function()
			for index, unit in encounters.group() do
				if not UnitIsDead(unit) then
					local x, y = HudMap3D:GetUnitPosition(unit, true)
					if x and not (x == 0 and y == 0) then
						register(HudMap3D:PlaceRangeMarker("fatring", x, y, 6, 6, r, g, b, 0.9):Appear():Pulse(1.12, 0.3):RegisterForAlerts():SetLabel(SN[69839]))
						register(HudMap3D:PlaceRangeMarker("glow", x, y, 6, 6, r, g, b, 0.35))
					end
				end
			end
		end, 4)
	end,

	SPELL_CAST_START = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		-- 大軟泥爆炸
		if spellID == 69839 and self:Option("splashEnabled") and self.lastSplash < GetTime() - 5 then
			self.lastSplash = GetTime()
			self:showSplashes()
		end
	end,

	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		-- 邪惡毒氣
		if (spellID == 72272 or spellID == 72273) and self:Option("vileEnabled") then
			local r, g, b = self:Option("vileColor")
			Marked(destName, 8, 6, r, g, b, SN[72272])
		-- 突變感染
		elseif (spellID == 69674 or spellID == 73022 or spellID == 71224 or spellID == 73023) and self:Option("infectionEnabled") then
			local target = encounters:GetMobTarget(36899)
			if target then
				local r, g, b, a = self:Option("infectionColor")
				self.navArrow = HudMap3D:AddEdge(r, g, b, a, 10, "player", target):Identify(self, "navArrow")
			end
		end
	end,

	SPELL_AURA_REMOVED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 69674 or spellID == 73022 or spellID == 71224 or spellID == 73023 then
			self.navArrow = free(self.navArrow, self, "navArrow")
		end
	end,

	UNIT_DIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if encounters.GuidToMobID[destGUID] == 36897 then
			self.navArrow = free(self.navArrow, self, "navArrow")
		end
	end,

	SPELL_CAST_SUCCESS = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if encounters.GuidToMobID[destGUID] == 36897 then
			self.navArrow = free(self.navArrow, self, "navArrow")
		end
	end
}

------------------------------------------------------------
-- 普崔希德教授（保留原本的功能）
------------------------------------------------------------
local putricide = {
	name = L["Professor Putricide"],
	startEncounterIDs = { 37562, 36678, 37697},
	endEncounterIDs = 36678,
	options = {
		goo = SN[72295],
		allGooSpots = L["All Malleable Goo Positions"],
		plague = SN[72855],
		oozeVariable = SN[74118],
		gasVariable = SN[74119],
		adhesive = SN[70447],
		bloat = SN[70672],
	},
	defaults = {
		gooColor = {r = 0, g = 1, b = 0, a = 0.8},
		allGooSpotsColor = {r = 1, g = 1, b = 0, a = 0.25},

		plagueColor = {r = 1, g = 0.5, b = 0, a = 0.8},
		oozeVariableColor = {r = 0, g = 1, b = 0, a = 0.35},
		gasVariableColor = {r = 1, g = 0.5, b = 0, a = 0.35},
		adhesiveColor = {r = 0.2, g = 1, b = 0.2, a = 0.8},
		bloatColor = {r = 1, g = 0.45, b = 0.1, a = 0.9},
	},

	markers = {},
	-- 延展黏液：這個伺服器丟黏液時王不會轉向目標（DBM 也拿掉了目標掃描），看不出丟給誰
	--   所以：除了坦（王的目標）以外，每個人腳下一個 7 碼、2.5 秒填滿的預警圈（提醒散開，圈內有別人會變紅）
	gooTargetFunc = function(self)
		local r, g, b = self:Option("gooColor")
		local tank = encounters:GetMobTarget(36678)
		for index, unit in encounters.group() do
			local n = UnitName(unit)
			if n and not UnitIsDead(unit) and n ~= tank then
				register(HudMap3D:PlaceRangeMarkerOnPartyMember("fatring", n, 7, 3, r, g, b, 0.85):Appear():RegisterForAlerts())
				register(HudMap3D:PlaceRangeMarkerOnPartyMember("glow", n, 7, 3, r, g, b, 0.4):Charge(2.5))
			end
		end
	end,
	SPELL_CAST_SUCCESS = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if (spellID == 72295 or spellID == 74280 or spellID == 72615 or spellID == 74281) then
			if self:Option("gooEnabled") then
				self.invoker = self.invoker or function() self:gooTargetFunc() end
				encounters:Delay(self.invoker, 0.1)
			end
			if self:Option("allGooSpotsEnabled") and encounters:GetDungeonSize() == 25 then
				for index, unit in encounters.group() do
					if not UnitIsDead(unit) then
						local x, y = HudMap3D:GetUnitPosition(unit, true)
						local r, g, b, a = self:Option("allGooSpotsColor")
						register(HudMap3D:PlaceRangeMarker("rune1", x, y, 7, 7, r, g, b, a):RegisterForAlerts():Appear())
					end
				end
			end
		end
	end,
	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		-- 綠色軟泥黏著：軟泥衝向這個人，大家要「疊在他身邊」分攤傷害 → 綠色集合圈
		if (spellID == 70447 or spellID == 72836 or spellID == 72837 or spellID == 72838) and self:Option("adhesiveEnabled") then
			local r, g, b = self:Option("adhesiveColor")
			FreeTagged(self, self.markers["adh"])
			local ring = HudMap3D:PlaceRangeMarkerOnPartyMember("fatring", destName, 8, 30, r, g, b, 0.85)
			ring:Appear():Pulse(1.1, 0.6):SetLabel("集合：" .. destName, nil, nil, r, g, b, 1)
			self.markers["adh"] = Tag(self, register(ring), register(HudMap3D:PlaceRangeMarkerOnPartyMember("glow", destName, 8, 30, r, g, b, 0.3)))
			return
		-- 毒氣膨脹：橘色氣體追這個人，他要跑開 → 追趕標記（20 秒）
		elseif (spellID == 70672 or spellID == 72455 or spellID == 72832 or spellID == 72833) and self:Option("bloatEnabled") then
			local r, g, b = self:Option("bloatColor")
			FreeTagged(self, self.markers["bloat"])
			self.markers["bloat"] = Tag(self, Marked(destName, 6, 20, r, g, b, "毒氣追"))
			return
		end
		if (spellID == 72855 or spellID == 72856 or spellID == 70911) and self:Option("plagueEnabled") then
			local r, g, b, a = self:Option("plagueColor")
			free(self.ping, self, "ping")
			free(self.markers[destGUID], self, "plague" .. destGUID)
			self.markers[destGUID] = register(HudMap3D:PlaceRangeMarkerOnPartyMember("timer", destName, 3, 60, r, g, b, a):Appear():Rotate(360, 10):SetLabel(destName):Identify(self, "plague" .. destGUID))
			self.ping = register(HudMap3D:PlaceRangeMarkerOnPartyMember("targeting", destName, 3, 60, 1, 0.5, 0, 0.8):Appear():Rotate(360, 3):Identify(self, "ping"):Pulse(1.3, 0.5))
		elseif (spellID == 73117 or spellID == 70953) and self:Option("plagueEnabled") then
			free(self.markers[destGUID .. "sick"], self, "sick" .. destGUID)
			free(self.markers[destGUID .. "skull"], self, "skull" .. destGUID)
			self.markers[destGUID .. "sick"] = register(HudMap3D:PlaceRangeMarkerOnPartyMember("highlight", destName, 3, 60, 1, 0, 0, 0.6):Appear():Rotate(360, 10):Identify(self, "sick" .. destGUID))
			self.markers[destGUID .. "skull"] = register(HudMap3D:PlaceRangeMarkerOnPartyMember("skull", destName, "25px", 60, 1, 1, 1, 1):Appear():Identify(self, "skull" .. destGUID))
		elseif (spellID == 70352 or spellID == 74118) and self:Option("oozeVariableEnabled") then
			local r, g, b, a = self:Option("oozeVariableColor")
			free(self.markers[destGUID .. "variable"], self, "variable" .. destGUID)
			self.markers[destGUID .. "variable"] = register(HudMap3D:PlaceRangeMarkerOnPartyMember("fatring", destName, 3, 60, r, g, b, a):Appear():Identify(self, "variable" .. destGUID))
		elseif (spellID == 74119 or spellID == 70353) and self:Option("gasVariableEnabled") then
			local r, g, b, a = self:Option("gasVariableColor")
			self.markers[destGUID .. "variable"] = register(HudMap3D:PlaceRangeMarkerOnPartyMember("fatring", destName, 3, 60, r, g, b, a):Appear():Identify(self, "variable" .. destGUID))
		end
	end,
	SPELL_AURA_REMOVED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 70447 or spellID == 72836 or spellID == 72837 or spellID == 72838 then
			FreeTagged(self, self.markers["adh"])
			self.markers["adh"] = nil
			return
		elseif spellID == 70672 or spellID == 72455 or spellID == 72832 or spellID == 72833 then
			FreeTagged(self, self.markers["bloat"])
			self.markers["bloat"] = nil
			return
		end
		if spellID == 72855 or spellID == 72856 or spellID == 70911 then
			self.markers[destGUID] = free(self.markers[destGUID], self, "plague" .. destGUID)
			self.ping = free(self.ping, self, "ping")
		elseif (spellID == 73117 or spellID == 70953) then
			self.markers[destGUID .. "sick"] = free(self.markers[destGUID .. "sick"], self, "sick" .. destGUID)
			self.markers[destGUID .. "skull"] = free(self.markers[destGUID .. "skull"], self, "skull" .. destGUID)
		elseif spellID == 70352 or spellID == 74118 or spellID == 74119 or spellID == 70353 then
			self.markers[destGUID .. "variable"] = free(self.markers[destGUID .. "variable"], self, "variable" .. destGUID)
		end
	end
}

------------------------------------------------------------
-- 血親王議會（保留原本的功能）
------------------------------------------------------------
local princes = {
	name = L["Blood Council"],
	startEncounterIDs = { 37973, 37972, 37970 },
	endEncounterIDs = { 37973, 37972, 37970 },
	options = {
		princeArrows = L["Prince Arrow"],
		fireArrows = L["Fire Arrow"],
		vortexes = SN[72037],
		empoweredShock = SN[72039],
	},
	defaults = {
		fireArrowsColor = {r = 1, g = 0.8, b = 0, a = 0.8},
		princeArrowsColor = {r = 1, g = 0, b = 0, a = 0.8},
		empoweredShockColor = {r = 1, g = 1, b = 1, a = 0.6},
		vortexesColor = {r = 1, g = 1, b = 1, a = 0.4},
	},
	shockTargetFunc = function(self, shockTarget)
		if shockTarget then
			local x, y = HudMap3D:GetUnitPosition(shockTarget, true)
			local r, g, b = self:Option("vortexesColor")
			-- 震擊漩渦：約 10 秒後啟動，之後持續
			Telegraph({ x, y }, 15, 10, r, g, b, SN[72037], 0.5)
			encounters:Delay(function()
				GroundZone(x, y, 15, 30, r, g, b)
			end, 10)
		end
	end,
	SPELL_CAST_START = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 72037 and self:Option("vortexesEnabled") then
			-- 跟 DBM 一樣：每 0.05 秒看一次瓦拉納王子的目標，最多 6 次
			ScanMobTarget(37970, function(t) self:shockTargetFunc(t) end, 6, 0.05)
		elseif (spellID == 72039 or spellID == 73037 or spellID == 73038 or spellID == 73039) and self:Option("empoweredShockEnabled") then
			local r, g, b, a = self:Option("empoweredShockColor")
			encounters:RangeCheckAll("timer", 12, 5, r, g, b, a, true)
		end
	end,
	SPELL_CAST_SUCCESS = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if (spellID == 72789 or spellID == 71393 or spellID == 72790 or spellID == 72791) then
			self.fireArrow = free(self.fireArrow, self, "fireArrow")
		end
	end,
	-- 強化烈焰（火球點名）：首領表情訊息的「目標」就是被追的人（不比對訊息文字，中英文都能用）
	--   議會其他表情訊息（鮮血祈喚換王子）的目標是王子，不是隊友，所以只認隊友
	CHAT_MSG_RAID_BOSS_EMOTE = function(self, message, sender, language, channelString, target)
		if not target or target == "" or not self:Option("fireArrowsEnabled") then return end
		if not (UnitInRaid(target) or UnitInParty(target) or UnitIsUnit(target, "player")) then return end
		local r, g, b, a = self:Option("fireArrowsColor")
		local tank = encounters:GetMobTarget(37973)
		if tank and tank ~= target then
			self.fireArrow = HudMap3D:AddEdge(r, g, b, a, 10, tank, target):Identify(self, "fireArrow")
		end
		Marked(target, 5, 10, r, g, b, "火球追")
	end
}

------------------------------------------------------------
-- 鮮血女王
------------------------------------------------------------
local bloodqueen = {
	name = L["Blood Queen Lana'thel"],
	startEncounterIDs = 37955,
	endEncounterIDs = 37955,
	options = {
		fear = SN[71900],
		pact = SN[71340],
		swarm = SN[71264],
		bloodbolt = SN[71772],
	},
	defaults = {
		fearColor = {r = 1, g = 0.4, b = 1, a = 0.6},
		pactColor = {r = 1, g = 0.1, b = 0.3, a = 0.8},
		swarmColor = {r = 0.5, g = 0.1, b = 0.7, a = 0.9},
		bloodboltColor = {r = 1, g = 0.15, b = 0.15, a = 0.5},
	},
	pacts = {},
	lastBolt = 0,
	SPELL_CAST_SUCCESS = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 73070 and self:Option("fearEnabled") then
			local r, g, b, a = self:Option("fearColor")
			encounters:RangeCheckAll("timer", 6, 13, r, g, b, a, true)
		end
	end,
	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		-- 血箭旋風：6 秒內一直對人射血箭，濺到身邊的人 → 每個人 6 碼散開圈（圈內有人會變紅）
		if spellID == 71772 and self:Option("bloodboltEnabled") and GetTime() - self.lastBolt > 8 then
			self.lastBolt = GetTime()
			local r, g, b, a = self:Option("bloodboltColor")
			encounters:RangeCheckAll("timer", 6, 6, r, g, b, a, true)
			return
		end
		-- 墮落者之約：中的人之間連線，要聚在一起
		if spellID == 71340 and self:Option("pactEnabled") then
			local r, g, b = self:Option("pactColor")
			local ring = register(HudMap3D:PlaceRangeMarkerOnPartyMember("fatring", destName, 5, 30, r, g, b, 0.8):Appear():Pulse(1.15, 0.5):SetLabel(SN[71340] .. "：" .. destName, nil, nil, r, g, b, 1))
			local entry = { name = destName, ring = Tag(self, ring), edges = {} }
			for _, other in ipairs(self.pacts) do
				local e = HudMap3D:AddEdge(r, g, b, 0.9, 30, destName, other.name)
				local tag = Tag(self, e)[1]
				tag.src, tag.dst = destName, other.name
				table.insert(entry.edges, tag)
			end
			table.insert(self.pacts, entry)
		-- 暗影群集（有些伺服器戰鬥記錄看得到）
		elseif spellID == 71264 and self:Option("swarmEnabled") then
			self:Swarm(destName)
		end
	end,
	-- 暗影群集：這個伺服器只有首領表情訊息（目標＝被點的人），戰鬥記錄看不到
	--   被點的人：準星追蹤圈；接下來 6 秒每秒在他腳下留一塊暗影（跑火的路線），持續 20 秒
	CHAT_MSG_RAID_BOSS_EMOTE = function(self, message, sender, language, channelString, target)
		if not target or target == "" or not self:Option("swarmEnabled") then return end
		if not (UnitInRaid(target) or UnitInParty(target) or UnitIsUnit(target, "player")) then return end
		self:Swarm(target)
	end,
	Swarm = function(self, target)
		if self.lastSwarm and self.lastSwarm.n == target and GetTime() - self.lastSwarm.t < 5 then return end
		self.lastSwarm = { n = target, t = GetTime() }
		local r, g, b = self:Option("swarmColor")
		Marked(target, 6, 6, r, g, b, "暗影群集")
		for i = 1, 6 do
			encounters:Delay(function()
				local x, y = HudMap3D:GetUnitPosition(target)
				if x and not (x == 0 and y == 0) then
					register(HudMap3D:PlaceRangeMarker("glow", x, y, 4, 20, r, g, b, 0.6):Appear():RegisterForAlerts())
				end
			end, i)
		end
	end,
	SPELL_AURA_REMOVED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 71340 then
			for i = #self.pacts, 1, -1 do
				local p = self.pacts[i]
				if p.name == destName then
					FreeTagged(self, p.ring)
					FreeTagged(self, p.edges)
					table.remove(self.pacts, i)
				end
			end
			-- 連線：有一端沒了就整條拿掉
			for _, p in ipairs(self.pacts) do
				for j = #p.edges, 1, -1 do
					local x = p.edges[j]
					if x.dst == destName or x.src == destName then
						free(x.e, self, x.id)
						table.remove(p.edges, j)
					end
				end
			end
		end
	end,
}

------------------------------------------------------------
-- 辛德拉苟莎
------------------------------------------------------------
local sindragosa = {
	name = L["Sindragosa"],
	startEncounterIDs = 36853,
	endEncounterIDs = 36853,
	options = {
		tombs = SN[70157],
		cold = SN[70123],
		instability = SN[69766],
		unchained = SN[69762],
		sindraPositions = {
			type = "toggle",
			name = L["Automatic Ice Tomb Positions"]
		}
	},
	defaults = {
		tombsColor = {r = 0.2, g = 0.9, b = 1, a = 0.7},
		coldColor = {r = 0.3, g = 0.5, b = 1, a = 0.7},
		instabilityColor = {r = 0.7, g = 0.3, b = 1, a = 0.7},
		unchainedColor = {r = 0.6, g = 0.4, b = 1, a = 0.6},
		sindraPositions = false
	},
	positions = {
		[25] = {
			skull = {269.53956118929,337.76000994167},
			cross = {282.47949627156, 339.4313988892},
			square = {294.08739616768, 338.45044344199},
			moon = {276.11522824042, 328.2487865677},
			triangle = {287.29786285233, 328.781499809},
			diamond = {299.06371249616, 327.73900886503}
		},
		[10] = {
			skull = {275.96288167355, 330.19849182024},
			cross = {288.44287170219, 329.66235054601}
		}
	},
	timers = {},
	markBlastRadius = function(self)
		local r, g, b = self:Option("coldColor")
		local x, y = encounters:GetCenterOfRaid(8)
		-- 極寒之風：被拉過去後 5 秒爆炸，30 碼
		Telegraph({ x, y }, 25, 4.5, r, g, b, SN[70123], 0.5)
	end,
	lastTombTime = 0,
	tombsMarked = 0,
	DoTombs = function(self, destName)
		local r, g, b = self:Option("tombsColor")
		-- 冰霜信標：7 秒後變成冰墓，10 碼
		Telegraph(destName, 10, 7, r, g, b, SN[70126] .. "：" .. destName, 0.5)
		if self:Option("sindraPositions") and GetTime() - self.lastTombTime < 5 and GetTime() - self.tombsMarked > 5 then
			for k, v in pairs(self.positions[encounters:GetDungeonSize()]) do
				if k ~= "diamond" or encounters:IsHeroic() then
					HudMap3D:PlaceRangeMarker(k, v[1], v[2], "30px", 10):Appear():Pulse(1.2, 0.5)
				end
			end
			self.tombsMarked = GetTime()
		end
		self.lastTombTime = GetTime()
	end,
	SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 70126 and self:Option("tombsEnabled") then
			self:DoTombs(destName)
		elseif spellID == 69766 and encounters:IsHeroic() and self:Option("instabilityEnabled") then
			local r, g, b, a = self:Option("instabilityColor")
			self.timers[destName] = register(HudMap3D:PlaceRangeMarkerOnPartyMember("highlight", destName, 20, nil, r, g, b, a):Appear():Rotate(360, 3):Identify(self, "instability" .. destName))
		-- 無拘魔法：要散開
		elseif spellID == 69762 and self:Option("unchainedEnabled") then
			local r, g, b, a = self:Option("unchainedColor")
			self.timers["u" .. destName] = register(HudMap3D:PlaceRangeMarkerOnPartyMember("fuzzyring", destName, 6, 30, r, g, b, a):Appear():Pulse(1.1, 0.6):Identify(self, "unchained" .. destName))
		end
	end,
	SPELL_AURA_REMOVED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 69766 then
			self.timers[destName] = free(self.timers[destName], self, "instability" .. destName)
		elseif spellID == 69762 then
			self.timers["u" .. destName] = free(self.timers["u" .. destName], self, "unchained" .. destName)
		end
	end,
	SPELL_CAST_SUCCESS = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if spellID == 70117 and self:Option("coldEnabled") then
			self.markInvoker = self.markInvoker or function() self:markBlastRadius() end
			encounters:Delay(self.markInvoker, 0.5) -- 等大家被拉過去（王的位置≒團隊中心）
		end
	end
}

------------------------------------------------------------
-- 巫妖王
------------------------------------------------------------
local lichking
do
	-- 跟這個伺服器的 DBM 一樣找技能目標：每 0.02 秒看一次巫妖王的目標，最多 0.3 秒
	--   找到「不是施法當下那個人（坦）」的玩家就是目標；一直沒換人，就是坦自己中
	local function ScanBossTarget(mobID, callback, tries)
		local initial = encounters:GetMobTarget(mobID)
		local n = 0
		local function step()
			n = n + 1
			local t = encounters:GetMobTarget(mobID)
			if t and t ~= initial then return callback(t) end
			if n >= (tries or 15) then
				if t then callback(t) end
				return
			end
			encounters:Delay(function() step() end, 0.02) -- 每次用新的函式排程（同一個函式會被計時器清掉）
		end
		step()
	end

	local PLAGUE = { [70337] = true, [73912] = true, [73913] = true, [73914] = true,
		[70338] = true, [73785] = true, [73786] = true, [73787] = true }
	local function IsMember(name)
		return name and (UnitInRaid(name) or UnitInParty(name) or UnitIsUnit(name, "player"))
	end

	lichking = {
		name = L["The Lich King"],
		options = {
			necroticPlague = SN[70337],
			defile = SN[72754],
			shadowTrap = SN[73539],
			harvest = SN[68980],
			ragingSpirit = SN[69200],
			iceSphere = SN[69103],
		},
		defaults = {
			necroticPlagueColor = {r = 0.8, g = 0.6, b = 0, a = 0.4},
			defileColor = {r = 0.4, g = 0.3, b = 0.9, a = 0.8},
			shadowTrapColor = {r = 0.4, g = 0.3, b = 0.9, a = 0.8},
			harvestColor = {r = 0.6, g = 0.8, b = 1, a = 0.9},
			ragingSpiritColor = {r = 0.3, g = 0.6, b = 1, a = 0.9},
			iceSphereColor = {r = 0.5, g = 0.9, b = 1, a = 0.9},
		},
		spheres = {},
		-- 冰霜之球（轉換階段）：跟 DBM 一樣，看團員的目標找到冰球（怪物編號 36633），再看它的目標＝它追的人
		ScanSpheres = function(self)
			if not self:Option("iceSphereEnabled") then return end
			for index, unit in encounters.group() do
				local g = UnitGUID(unit .. "target")
				if g and encounters.GuidToMobID[g] == 36633 and not self.spheres[g] then
					local t = UnitName(unit .. "targettarget")
					if IsMember(t) then
						self.spheres[g] = true
						local r, g2, b = self:Option("iceSphereColor")
						Marked(t, 5, 8, r, g2, b, "冰球追")
					end
				end
			end
		end,
		Start = function(self)
			wipe(self.spheres)
			self.activeUntil = GetTime() + 1200
		end,
		startEncounterIDs = 36597,
		endEncounterIDs = 36597,
		plagues = {},
		lastDefile = 0,
		lastTrap = 0,
		-- 污染：2 秒施法，落在目標「當時的位置」（固定在地上，之後會變大，持續 30 秒）
		Defile = function(self, target)
			local x, y = HudMap3D:GetUnitPosition(target)
			if not x or (x == 0 and y == 0) then return end
			local r, g, b = self:Option("defileColor")
			Telegraph({ x, y }, 6, 2, r, g, b, SN[72754] .. "：" .. target, 3)
			Marked(target, 4, 2, r, g, b, SN[72754])
		end,
		-- 暗影陷阱（英雄）：放在目標腳下，踩到會被彈飛
		Trap = function(self, target)
			local x, y = HudMap3D:GetUnitPosition(target)
			if not x or (x == 0 and y == 0) then return end
			local r, g, b = self:Option("shadowTrapColor")
			Telegraph({ x, y }, 5, 0.5, r, g, b, SN[73539] .. "：" .. target, 10)
		end,
		SPELL_CAST_START = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
			if spellID == 72762 and self:Option("defileEnabled") and GetTime() - self.lastDefile > 3 then
				self.lastDefile = GetTime()
				ScanBossTarget(36597, function(t) self:Defile(t) end, 15)
			elseif spellID == 73539 and self:Option("shadowTrapEnabled") and GetTime() - self.lastTrap > 3 then
				self.lastTrap = GetTime()
				ScanBossTarget(36597, function(t) self:Trap(t) end, 10)
			end
		end,
		-- 壞死瘟疫：施放、以及跳到下一個人（跳的時候會疊層，戰鬥記錄是「層數增加」）
		Plague = function(self, destName)
			if not IsMember(destName) or not self:Option("necroticPlagueEnabled") then return end
			-- 瘟疫只會在一個人身上：先清掉其他人的標記
			for name, list in pairs(self.plagues) do
				FreeTagged(self, list)
				self.plagues[name] = nil
			end
			local r, g, b = self:Option("necroticPlagueColor")
			self.plagues[destName] = Tag(self, Marked(destName, 3, 5, r, g, b, SN[70337]))
		end,
		SPELL_CAST_SUCCESS = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
			if PLAGUE[spellID] then
				self:Plague(destName)
			-- 收割靈魂：被抓進霜之哀傷（6 秒後）
			elseif (spellID == 68980 or spellID == 74325 or spellID == 74326 or spellID == 74327) and self:Option("harvestEnabled") and IsMember(destName) then
				local r, g, b = self:Option("harvestColor")
				Marked(destName, 4, 6, r, g, b, SN[68980])
			-- 狂怒之靈：從這個人身上出現
			elseif spellID == 69200 and self:Option("ragingSpiritEnabled") and IsMember(destName) then
				local r, g, b = self:Option("ragingSpiritColor")
				Marked(destName, 4, 5, r, g, b, SN[69200])
			end
		end,
		SPELL_AURA_APPLIED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
			if PLAGUE[spellID] then self:Plague(destName) end
		end,
		SPELL_AURA_APPLIED_DOSE = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
			if PLAGUE[spellID] then self:Plague(destName) end
		end,
		SPELL_AURA_REMOVED = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
			if PLAGUE[spellID] and self.plagues[destName] then
				FreeTagged(self, self.plagues[destName])
				self.plagues[destName] = nil
			end
		end,
		SPELL_DISPEL = function(self, spellID, sourceName, destName, sourceGUID, destGUID, spellName, spellSchool, dispelSpellId)
			if PLAGUE[dispelSpellId] then
				FreeTagged(self, self.plagues[destName])
				self.plagues[destName] = nil
			end
		end
	}
	-- 巫妖王戰鬥中：每 0.3 秒掃一次冰霜之球的目標
	local sphereFrame, acc = CreateFrame("Frame"), 0
	sphereFrame:SetScript("OnUpdate", function(self, el)
		acc = acc + el
		if acc < 0.3 then return end
		acc = 0
		if lichking.activeUntil and GetTime() < lichking.activeUntil and lichking.Option then
			lichking:ScanSpheres()
		end
	end)
end

------------------------------------------------------------
-- 瓦莉絲瑞雅（拯救綠龍）：法力虛空（地上的紫圈，踩到會被抽魔）
--   法力虛空落在隨機玩家的位置：施放時有目標就標那裡；
--   沒有目標的話，等有人被傷到時，在那個人的位置標出 6 碼（附近已標的不重複），持續 30 秒
------------------------------------------------------------
local valithria = {
	name = SN[71189] and "瓦莉絲瑞雅" or "Valithria",
	startEncounterIDs = { 36789, 36791, 37863, 37868, 37934, 37886, 37907, 37985 },
	options = {
		manaVoid = SN[71179],
	},
	defaults = {
		manaVoidColor = {r = 0.6, g = 0.3, b = 1, a = 0.7},
	},
	zones = {},
	MarkVoid = function(self, name)
		local x, y = HudMap3D:GetUnitPosition(name)
		if not x or (x == 0 and y == 0) then return end
		local now = GetTime()
		for i = #self.zones, 1, -1 do
			local z = self.zones[i]
			if now - z.t > 30 then
				table.remove(self.zones, i)
			elseif (z.x - x) ^ 2 + (z.y - y) ^ 2 < 36 then
				return
			end
		end
		table.insert(self.zones, { x = x, y = y, t = now })
		local r, g, b = self:Option("manaVoidColor")
		GroundZone(x, y, 6, 30, r, g, b, SN[71179])
	end,
	SPELL_CAST_SUCCESS = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if (spellID == 71179 or spellID == 71741) and self:Option("manaVoidEnabled") and IsMember(destName) then
			self:MarkVoid(destName)
		end
	end,
	SPELL_DAMAGE = function(self, spellID, sourceName, destName, sourceGUID, destGUID)
		if (spellID == 71086 or spellID == 71743 or spellID == 72030) and self:Option("manaVoidEnabled") and IsMember(destName) then
			self:MarkVoid(destName)
		end
	end,
	SPELL_MISSED = function(self, ...) return self.SPELL_DAMAGE(self, ...) end,
}

------------------------------------------------------------
-- 砲艇戰：對方迫擊砲士兵（部落打聯盟船）／火箭兵（聯盟打部落船）的「火箭砲」
--   戰鬥記錄不會告訴你火箭打哪裡（DBM 也沒有）
--   做法：施放時看這隻迫擊砲士兵在「瞄準誰」（團員的目標、你的目標／專注／滑鼠指向）
--   → 在那個人腳下畫 6 碼、3 秒填滿的落點預警。建議把迫擊砲士兵設成專注，就一定抓得到
------------------------------------------------------------
local gunship = {
	name = SN[69679] and "砲艇戰" or "Gunship",
	-- 破天者號迫擊砲士兵、寇爾克隆火箭兵、穆拉丁、薩魯法爾
	startEncounterIDs = { 36978, 36982, 36948, 36939 },
	options = {
		rocket = SN[69679],
	},
	defaults = {
		rocketColor = {r = 1, g = 0.45, b = 0.05, a = 0.85},
	},
	lastRocket = {},
	Rocket = function(self, target)
		local x, y = HudMap3D:GetUnitPosition(target)
		if not x or (x == 0 and y == 0) then return end
		if self.lastRocket[target] and GetTime() - self.lastRocket[target] < 1.5 then return end
		self.lastRocket[target] = GetTime()
		local r, g, b = self:Option("rocketColor")
		Telegraph({ x, y }, 6, 3, r, g, b, SN[69679] .. "：" .. target, 0.5)
	end,
	SPELL_CAST_START = function(self, spellID, sourceName, destName, sourceGUID, destGUID, spellName)
		if not self:Option("rocketEnabled") then return end
		if spellID ~= 69679 and spellName ~= SN[69679] then return end
		if IsMember(destName) then return self:Rocket(destName) end
		-- 沒有目標資訊：0～0.6 秒內多看幾次這隻怪在瞄準誰
		for _, d in ipairs({ 0, 0.1, 0.25, 0.4, 0.6 }) do
			encounters:Delay(function()
				local t = TargetOfGUID(sourceGUID)
				if t then self:Rocket(t) end
			end, d)
		end
	end,
}

encounters:RegisterModule(L["Icecrown Citadel"], marrowgar, deathwhisper, gunship, saurfang, festergut, rotface, putricide, princes, bloodqueen, valithria, sindragosa, lichking)
