local modName = "Party & Raid"
local parent = HudMap3D
local L = LibStub("AceLocale-3.0"):GetLocale("HudMap3D")
local mod = HudMap3D:NewModule(modName, "AceEvent-3.0")

--[[ Default upvals 
     This has a slight performance benefit, but upvalling these also makes it easier to spot leaked globals. ]]--
local _G = _G.getfenv(0)
local wipe, type, pairs, tinsert, tremove, tonumber = _G.wipe, _G.type, _G.pairs, _G.tinsert, _G.tremove, _G.tonumber
local math, math_abs, math_pow, math_sqrt, math_sin, math_cos, math_atan2 = _G.math, _G.math.abs, _G.math.pow, _G.math.sqrt, _G.math.sin, _G.math.cos, _G.math.atan2
local error, rawset, rawget, print = _G.error, _G.rawset, _G.rawget, _G.print
local tonumber, tostring = _G.tonumber, _G.tostring
local getmetatable, setmetatable, pairs, ipairs, select, unpack = _G.getmetatable, _G.setmetatable, _G.pairs, _G.ipairs, _G.select, _G.unpack
--[[ -------------- ]]--

local db
local group = parent.group
local currentTarget, highlight

local frame = CreateFrame("Frame")
local partyMembers = {}
local roles = {}       -- [名字] = 戰鬥紀錄看到的技能猜出的職責
local hits = {}        -- [名字] = 減益結束的時間（中首領技能）
local hitSpells = {}   -- [名字] = { [技能] = 結束時間 }
local hitRings = {}    -- [名字] = 腳下閃的紅圈
local markIcons = {}   -- [名字] = 腳下的團隊標記圖示
local highlight
local targetArrow

local free = parent.free

local options = {
	type = "group",
	name = L["Party & Raid"],
	args = {
		filter = {
			type = "group",
			name = "顯示哪些隊友",
			order = 1,
			get = function(info) return db.show[info[#info]] end,
			set = function(info, v) db.show[info[#info]] = v mod:UpdateParty(true) end,
			args = {
				desc = {
					type = "description",
					order = 0,
					name = "勾選要畫在地板上的隊友（可以多選）。\n"
						.. "坦克／治療：看天賦判斷（會自動觀察隊友，需要在觀察距離內）。\n"
						.. "  坦克＝防護戰士、防護騎士、血魄 DK、冰霜領域的 DK、熊形態德魯伊\n"
						.. "  治療＝恢復薩滿、神聖騎士、戒律／神聖牧師、恢復德魯伊\n"
						.. "標記：有團隊標記（星星、骷髏…）的隊友，腳下畫出那個標記。\n",
				},
				all = { type = "toggle", order = 1, name = "全隊", desc = "所有隊友都顯示（勾這個就不管下面三個）" },
				tank = { type = "toggle", order = 2, name = "坦克" },
				healer = { type = "toggle", order = 3, name = "治療" },
				marked = { type = "toggle", order = 4, name = "團隊標記", desc = "有團隊標記的隊友：腳下顯示標記圖示（不管上面有沒有勾）" },
				hitHeader = { type = "header", order = 10, name = "中首領技能" },
				hitNames = {
					type = "toggle", order = 11, width = "full",
					name = "隊友中首領技能時顯示名字",
					desc = "隊友被首領的技能上了減益（點名、炸彈、瘟疫…）時，就算上面沒勾，也會畫出那個隊友、腳下閃紅圈並寫出名字，減益結束就消失。",
					get = function() return db.hitNames end,
					set = function(info, v) db.hitNames = v mod:ResetHits() mod:UpdateParty(true) end,
				},
				hitBossOnly = {
					type = "toggle", order = 12, width = "full",
					name = "只在首領戰（有首領頭像）時偵測",
					desc = "取消勾選：任何敵方怪物上的減益都算（小怪也會跳名字）。",
					get = function() return db.hitBossOnly end,
					set = function(info, v) db.hitBossOnly = v end,
					disabled = function() return not db.hitNames end,
				},
			},
		},
		general = {
			type = "group",
			name = L["General"],
			args = {
				showSpellTargets = {
					type = "toggle",
					name = L["Show Spell Targets"],
					order = 111,
					get = function()
						return db.showSpellTargets
					end,
					set = function(info, v)
						db.showSpellTargets = v
					end
				},
				dotSize = {
					type = "range",
					name = L["Dot Size"],
					order = 120,
					min = 4,
					max = 50,
					step = 1,
					bigStep = 1,
					get = function()
						return db.iconSize
					end,
					set = function(info, v)
						db.iconSize = v
						for k, dot in pairs(partyMembers) do
							dot:SetSize(v .. "px")
						end
						if highlight then
							highlight:SetSize((v+5) .. "px")
						end
					end
				},	
			}
		},
		target = {
			name = L["Target"],
			type = "group",
			args = {
				targetLabel = {
					type = "toggle",
					name = L["Target Name"],
					order = 125,
					get = function() return db.targetLabel end,
					set = function(info, v)
						db.targetLabel = v
						mod:PLAYER_TARGET_CHANGED()
					end
				},
				highlightTarget = {
					type = "toggle",
					name = L["Highlight Target"],
					order = 127,
					get = function() return db.highlightTarget end,
					set = function(info, v)
						db.highlightTarget = v
						mod:PLAYER_TARGET_CHANGED()
					end		
				},
				highlightMouseover = {
					type = "toggle",
					name = L["Highlight Mouseover"],
					order = 128,
					get = function() return db.highlightMouseover end,
					set = function(info, v)
						db.highlightMouseover = v
						mod:CURSOR_UPDATE()
					end		
				},
				arrowToTarget = {
					type = "toggle",
					name = L["Arrow To Target"],
					order = 109,
					get = function()
						return db.arrowToTarget
					end,
					set = function(info, v)
						db.arrowToTarget = v
					end
				},
				targetArrowColor = {
					type = "color",
					name = L["Target Arrow Color"],
					order = 109,
					hasAlpha = true,
					get = function()
						return unpack(db.targetArrowColor)
					end,
					set = function(info, r, g, b, a)						
						db.targetArrowColor[1] = r
						db.targetArrowColor[2] = g
						db.targetArrowColor[3] = b
						db.targetArrowColor[4] = a			
						if targetArrow and targetArrow:Owned(mod, "targetArrow") then
							targetArrow:SetColor(r, g, b, a)
						end
					end
				},
			}
		},
		healthBars = {
			type = "group",
			name = L["Health Bars"],
			get = function(info)
				return db.healthBars[info[#info]]
			end,
			set = function(info, v)
				db.healthBars[info[#info]] = v
				mod:UpdateHealthBars()
			end,
			args = {
				show = {
					type = "toggle",
					name = L["Show Health Bars"],					
					order = 1,
				},
				hideWhenFull = {
					type = "toggle",
					name = L["Hide When Full"],
					order = 2,
				},
				hideWhenEmpty = {
					type = "toggle",
					name = L["Hide When Empty"],
					order = 3,
				},
				width = {
					type = "range",
					name = L["Width"],
					min = 10,
					max = 50,
					step = 1,
					bigStep = 1,
					order = 10,
				},
				height = {
					type = "range",
					name = L["Height"],
					min = 3,
					max = 25,
					step = 1,
					bigStep = 1,
					order = 11,
				},
				edgeSize = {
					type = "range",
					name = L["Edge Size"],
					min = 0,
					max = 20,
					step = 1,
					bigStep = 1,
					order = 12
				},
				inset = {
					type = "range",
					name = L["Inset"],
					min = 0,
					max = 5,
					step = 0.1,
					bigStep = 0.1,
					order = 13
				},
				xoff = {
					type = "range",
					name = L["X Offset"],
					min = -50,
					max = 50,
					step = 1,
					bigStep = 1,
					order = 14
				},
				yoff = {
					type = "range",
					name = L["Y Offset"],
					min = -50,
					max = 50,
					step = 1,
					bigStep = 1,
					order = 15
				},
				bgAlpha = {
					type = "range",
					name = L["Background Opacity"],
					min = 0,
					max = 1,
					step = 0.01,
					bigStep = 0.05
				}
			}
		}		
	}
}

local defaults = {
	profile = {
		show = { all = true, tank = false, healer = false, marked = true },
		hitNames = true,
		hitBossOnly = true,
		showSpellTargets = false,
		arrowToTarget = false,
		iconSize = 24,
		targetLabel = false,
		highlightTarget = true,
		highlightMouseover = false,
		targetArrowColor = {
			1,
			1,
			1,
			0.4
		},
		healthBars = {
			show = false,
			edgeSize = 7,
			width = 20,
			height = 7,
			hideWhenFull = true,
			hideWhenEmpty = true,
			inset = 1.8,
			xoff = 0,
			yoff = 0,
			bgAlpha = 0.7
		}
	}
}

local classLookup = setmetatable({}, {__index = function(t, k)
	local _, c = UnitClass(k)
	if c then
		rawset(t, k, c)
		return c
	end
	return nil
end})

local SN = parent.SN

local spellMap = {
	-- Paladin
	[48825] = "healer",		-- Holy Shock
	[53562] = "healer",		-- Beacon of Light
	[48952] = "tank",			-- Holy Shield
	[35395] = "dps",			-- Crusader Strike
	
	-- Priest
	[53077] = "healer",		-- Penance
	[48089] = "healer",		-- Circle of Healing
	[15473] = "dps",			-- Shadowform
	[65490] = "dps",			-- Vampiric Touch
	
	-- Druid
	[53251] = "healer",		-- Wild Growth
	[33891] = "healer",		-- Tree of Life
	[48441] = "healer",		-- Rejuv
	[6807]  = "tank",			-- Maul
	[9634]  = "tank",			-- Bear Form
	[48562] = "tank",			-- Swipe
	[48572] = "dps",			-- Shred
	[48468] = "dps",			-- Insect Swarm
	[24858] = "dps",			-- Moonkin Form
	[768]   = "dps", 			-- Cat Form
	[48465] = "dps",			-- Starfire
	
	-- Death Knight
	[48263] = "tank",			-- Frost presence
	[48266] = "dps",			-- Blood presence
	[48265] = "dps",			-- Unholy presence
	
	-- Warrior
	[71]    = "tank",			-- Defensive Stance
	[57823] = "tank",			-- Revenge
	[47486] = "dps",			-- Mortal Strike
	[23881] = "dps",			-- Bloodthirst
	
	-- Shaman
	[61301] = "healer",   -- Riptide
	[49284] = "healer",   -- Earth Shield
	[57722] = "dps",   		-- Totem of Wrath
	[17364] = "dps",   		-- Stormstrike
	[59159] = "dps"
}

local healthBarPool = {}
local backdrop = {
	bgFile = [[Interface\BUTTONS\WHITE8X8]],
	edgeFile = [[Interface\AddOns\3DHudMap\assets\SimpleSquare]],
	edgeSize = 7
}

local function setHealth(self, unit)
	local uh = UnitHealth(unit)
	local uhm = UnitHealthMax(unit)
	local pct = uh / uhm
	if (db.healthBars.hideWhenFull and pct == 1) or (db.healthBars.hideWhenEmpty and uh <= 1) or not db.healthBars.show then
		self:StopAnimating()
		self.fadeOutGroup:Play()
	else
		self.health:SetTexCoord(0.5 - 0.5 * pct, 1 - 0.5 * pct, 0, 1)
		if not self:IsVisible() then
			self:Show()
			self:StopAnimating()
			self:SetAlpha(1)
			self.fadeInGroup:Play()
		end
	end
end

local function updateBar(self)
	local width, height, inset = db.healthBars.width, db.healthBars.height, db.healthBars.inset
	local edgeSize, bgAlpha = db.healthBars.edgeSize, db.healthBars.bgAlpha
	local xoff, yoff = db.healthBars.xoff, db.healthBars.yoff
	if width ~= self.lastWidth or height ~= self.lastHeight then
		self.lastWidth, self.lastHeight = width, height
		self:SetSize(width, height)
	end
	if edgeSize ~= self.lastEdgeSize or bgAlpha ~= self.lastBgAlpha then
		self.lastEdgeSize = edgeSize
		self.lastBgAlpha = bgAlpha
		backdrop.edgeSize = edgeSize
		self:SetBackdrop(backdrop)
		self:SetBackdropBorderColor(0, 0, 0, 1)
		self:SetBackdropColor(0, 0, 0, bgAlpha)
	end
	if inset ~= self.lastInset then
		self.lastInset = inset
		self.health:ClearAllPoints()
		self.health:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -inset)
		self.health:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -inset, inset)
	end
	if xoff ~= self.lastxoff or yoff ~= self.lastyoff then
		self.lastxoff = xoff
		self.lastyoff = yoff
		self:ClearAllPoints()
		self:SetPoint("TOP", self:GetParent(), "BOTTOM", xoff, yoff)
	end
end

local fadeOutFinished = function(self) self:GetRegionParent():Hide() end
local fadeInFinished = function(self) self:GetRegionParent():SetAlpha(1) end
local function acquireHealthBar(parent)
	local bar = tremove(healthBarPool)
	if not bar then
		bar = CreateFrame("Frame")
		bar.health = bar:CreateTexture()
		bar.health:SetTexture([[Interface\AddOns\3DHudMap\assets\healthbar]])
		bar.fadeInGroup = bar:CreateAnimationGroup()
		
		local alphaOut = bar.fadeInGroup:CreateAnimation("alpha")
		alphaOut:SetDuration(0)
		alphaOut:SetChange(-1)
		alphaOut:SetOrder(1)
		
		local fadeIn = bar.fadeInGroup:CreateAnimation("alpha")
		fadeIn:SetDuration(0.2)
		fadeIn:SetChange(1)
		fadeIn:SetOrder(2)
		fadeIn:SetScript("OnFinished", fadeInFinished)
		fadeIn:SetScript("OnStop", fadeInFinished)
		
		bar.fadeOutGroup = bar:CreateAnimationGroup()
		local fadeOut = bar.fadeOutGroup:CreateAnimation("alpha")
		fadeOut:SetChange(-1)
		fadeOut:SetDuration(0.15)
		fadeOut:SetScript("OnFinished", fadeOutFinished)
		fadeOut:SetScript("OnStop", fadeOutFinished)
	end
	bar.lastWidth, bar.lastHeight, bar.lastEdgeSize, bar.lastInset = nil, nil, nil, nil
	bar.lastxoff, bar.lastxoff = nil, nil
	bar:SetParent(parent.frame)
	bar:Show()
	bar.SetHealth = setHealth
	bar.UpdateBar = updateBar
	local _, c = UnitClass(parent.follow)
	local ct = RAID_CLASS_COLORS[c]
	bar.health:SetVertexColor(ct.r, ct.g, ct.b, ct.a)
	bar:SetBackdropBorderColor(ct.r * 0, ct.g * 0, ct.b * 0, ct.a)
	bar:UpdateBar()
	bar:SetHealth(parent.follow)
	return bar
end

local function freeHealthBar(bar)
	if bar then
		tinsert(healthBarPool, bar)
		bar:Hide()
		bar:SetParent(UIParent)
	end
	return nil
end

local bestGuess = {
	DEATHKNIGHT = function(unit)
		if UnitAura(unit, SN[48263]) then return "tank" end
		if UnitAura(unit, SN[48266]) then return "dps" end
		if UnitAura(unit, SN[48265]) then return "dps" end
	end,
	DRUID = function(unit)
		if UnitAura(unit, SN[9634])  then return "tank" end
		if UnitAura(unit, SN[768])   then return "dps" end
		if UnitAura(unit, SN[24858]) then return "dps" end
		if UnitAura(unit, SN[33891]) then return "healer" end
		return "dps"
	end,
	MAGE = "dps",
	HUNTER = "dps",	
	PALADIN = function(unit)
		if UnitLevel(unit) == 80 and UnitManaMax(unit) > 15000 then return "healer" end
		if UnitAura(unit, SN[25780]) then return "tank" end
		return "dps"
	end,
	PRIEST = function(unit)
		if UnitAura(unit, SN[15473]) then return "dps" end
		return "healer"
	end,
	ROGUE = "dps",
	SHAMAN = "dps",
	WARLOCK = "dps",
	WARRIOR = function(unit)
		if UnitLevel(unit) == 80 and UnitHealthMax(unit) > 40000 then return "tank" end
		return "dps"
	end
}

local spellNameMap = {}
for k, v in pairs(spellMap) do
	spellNameMap[SN[k]] = v
end

local UnitIsMappable = HudMap3D.UnitIsMappable

------------------------------------------------------------
-- 職責：天賦（觀察隊友）＞ 形態／領域 ＞ 戰鬥紀錄看到的技能 ＞ 猜
------------------------------------------------------------
-- 每個職業三系天賦的職責；DRUID 第 2 系（野性）看是不是熊形態
local TREE_ROLE = {
	PALADIN = { "healer", "tank", "dps" },
	PRIEST = { "healer", "healer", "dps" },
	SHAMAN = { "dps", "dps", "healer" },
	DRUID = { "dps", "feral", "healer" },
	DEATHKNIGHT = { "tank", "dps", "dps" },
	WARRIOR = { "dps", "dps", "tank" },
}
local talentRole, talentTime = {}, {}   -- [名字] = 職責、觀察到的時間

local function TreeRole(cls, inspect)
	local best, bestPts = nil, -1
	for i = 1, 3 do
		local _, _, pts = GetTalentTabInfo(i, inspect)
		if pts and pts > bestPts then best, bestPts = i, pts end
	end
	if not best or bestPts <= 0 then return nil end
	local t = TREE_ROLE[cls]
	return t and t[best] or "dps"
end

local function RoleOf(unit)
	local n = UnitName(unit)
	local _, cls = UnitClass(unit)
	if not cls then return nil end
	if cls == "DEATHKNIGHT" and UnitAura(unit, SN[48263]) then return "tank" end   -- 冰霜領域
	if cls == "DRUID" and (UnitAura(unit, SN[9634]) or UnitAura(unit, SN[5487])) then return "tank" end   -- 熊形態
	local t = talentRole[n]
	if t == "feral" then return "dps" end
	if t then return t end
	if roles[n] then return roles[n] end
	local guess = bestGuess[cls]
	if type(guess) == "function" then guess = guess(unit) end
	return guess
end

-- 觀察隊友的天賦：一次一個、每 1.5 秒；觀察視窗開著時不動（不打擾玩家自己觀察）
local inspecting, inspectUnit, inspectAt = nil, nil, 0
local function NeedRoles()
	return db and (db.show.tank or db.show.healer) and not db.show.all
end
local function InspectTick()
	if not NeedRoles() then return end
	-- 自己：直接讀
	local me = UnitName("player")
	if not talentTime[me] or GetTime() - talentTime[me] > 60 then
		local _, cls = UnitClass("player")
		talentRole[me] = TreeRole(cls, false)
		talentTime[me] = GetTime()
	end
	if InspectFrame and InspectFrame:IsShown() then return end
	if inspecting and GetTime() - inspectAt < 3 then return end
	inspecting = nil
	for _, unit in group() do
		local n = UnitName(unit)
		if n and n ~= me and UnitIsConnected(unit) and CanInspect(unit) and CheckInteractDistance(unit, 1)
			and (not talentTime[n] or GetTime() - talentTime[n] > 300) then
			inspecting, inspectUnit, inspectAt = n, unit, GetTime()
			NotifyInspect(unit)
			return
		end
	end
end

function mod:INSPECT_TALENT_READY()
	if not inspecting or GetTime() - inspectAt > 3 or UnitName(inspectUnit) ~= inspecting then return end
	local n = inspecting
	inspecting = nil
	local _, cls = UnitClass(inspectUnit)
	local r = TreeRole(cls, true)
	if r then
		talentRole[n] = r
		talentTime[n] = GetTime()
		self:UpdateParty(true)
	end
end

------------------------------------------------------------
-- 要不要畫這個隊友
------------------------------------------------------------
local function Wanted(unit, n)
	if hits[n] then return true end
	local s = db.show
	if s.all then return true end
	if s.tank or s.healer then
		local r = RoleOf(unit)
		if (r == "tank" and s.tank) or (r == "healer" and s.healer) then return true end
	end
	if s.marked and GetRaidTargetIndex(unit) then return true end
	return false
end

-- 名字標籤：中首領技能（紅字）＞ 目標名字（有勾「目標名字」）＞ 不顯示
function mod:RefreshLabel(n)
	local dot = n and partyMembers[n]
	if not dot or dot.freed then return end
	if hits[n] then
		dot:SetLabel(n, "BOTTOM", "TOP", 1, 0.3, 0.3, 1, 0, 5)
	elseif db.targetLabel and UnitName("target") == n then
		local cl = RAID_CLASS_COLORS[classLookup[n]]
		dot:SetLabel(n, "BOTTOM", "TOP", cl and cl.r or 1, cl and cl.g or 1, cl and cl.b or 1, 1, 0, 5)
	else
		dot:SetLabel("")
	end
end

-- 腳下的團隊標記、中技能的紅圈
local function UpdateExtras(self, unit, n, mappable)
	local idx = mappable and db.show.marked and GetRaidTargetIndex(unit)
	local m = markIcons[n]
	if m and (m.freed or not m:Owned(self, "mark" .. n)) then markIcons[n] = nil m = nil end   -- 已經被回收
	if m and m.markIdx ~= idx then markIcons[n] = free(m, self, "mark" .. n) m = nil end
	if idx and not m then
		m = parent:PlaceRangeMarkerOnPartyMember([[Interface\TargetingFrame\UI-RaidTargetingIcon_]] .. idx, n, (db.iconSize + 8) .. "px", nil, 1, 1, 1, 1, "BLEND"):Identify(self, "mark" .. n)
		m.markIdx = idx
		markIcons[n] = m
	end
	local ring = hitRings[n]
	if ring and (ring.freed or not ring:Owned(self, "hit" .. n)) then hitRings[n] = nil ring = nil end
	if mappable and hits[n] and not ring then
		hitRings[n] = parent:PlaceRangeMarkerOnPartyMember([[Interface\BUTTONS\IconBorder-GlowRing.blp]], n, (db.iconSize + 10) .. "px", nil, 1, 0.15, 0.15, 1, "ADD"):Pulse(1.4, 0.35):Appear():Identify(self, "hit" .. n)
	elseif ring and not (mappable and hits[n]) then
		hitRings[n] = free(ring, self, "hit" .. n)
	end
end

function mod:UpdatePartyUnit(unit)
	local n = UnitName(unit)
	if not n then return end
	local mappable = UnitIsMappable(unit)
	local want = mappable and Wanted(unit, n)
	local dot = partyMembers[n]
	if dot and not want then
		partyMembers[n] = free(dot, self, n)
	elseif want and (not dot or dot.freed) then
		local cl = RAID_CLASS_COLORS[classLookup[n]]
		if cl then
			local r, g , b, a = cl.r, cl.g, cl.b, 1
			r = r + ((1-r) / 5)
			g = g + ((1-g) / 5)
			b = b + ((1-b) / 5)
			local role = RoleOf(unit)
			local c = parent:PlaceRangeMarkerOnPartyMember(role or "party", n, db.iconSize .. "px", nil, r, g, b, a, "BLEND"):Identify(self, n)
			c.role = role
			c.healthBar = acquireHealthBar(c)
			c.RegisterCallback(self, "Free", "FreeDot")
			partyMembers[n] = c
			mod:UNIT_HEALTH(nil, unit)
		end
	elseif dot then
		local role = RoleOf(unit)
		if role ~= dot.role then
			dot.role = role
			dot:SetTexture(role or "party", "BLEND")
		end
	end
	UpdateExtras(self, unit, n, mappable)
	self:RefreshLabel(n)
end

function mod:FreeDot(cbk, dot)
	if dot.follow then
		partyMembers[dot.follow] = nil
	end
	dot.healthBar = freeHealthBar(dot.healthBar)
end

function mod:UpdateParty()
	if not db then return end
	local inGroup = {}
	for index, unit in group() do
		local n = UnitName(unit)
		if n then inGroup[n] = true end
		self:UpdatePartyUnit(unit)
	end
	for name, dot in pairs(partyMembers) do
		if not inGroup[name] or not UnitIsMappable(name) or dot.freed then
			partyMembers[name] = free(dot, self, name)
		end
	end
	-- 離開隊伍的人：標記、紅圈、中技能紀錄一起清掉
	for name, m in pairs(markIcons) do if not inGroup[name] then free(m, self, "mark" .. name) markIcons[name] = nil end end
	for name, r in pairs(hitRings) do if not inGroup[name] then free(r, self, "hit" .. name) hitRings[name] = nil end end
	for name in pairs(hits) do if not inGroup[name] then hits[name] = nil hitSpells[name] = nil end end
end

------------------------------------------------------------
-- 中首領技能：首領（或任何敵方怪物）把減益上到隊友身上 → 顯示那個隊友＋名字，減益結束就消失
------------------------------------------------------------
local HOSTILE_NPC = bit.bor(COMBATLOG_OBJECT_REACTION_HOSTILE, COMBATLOG_OBJECT_TYPE_NPC)
local function BossFight()
	for i = 1, 4 do if UnitExists("boss" .. i) then return true end end
	return false
end
local function UnitForName(name)
	for _, unit in group() do if UnitName(unit) == name then return unit end end
end
function mod:ResetHits() wipe(hits) wipe(hitSpells) end
local function HitExpire(name)
	local m
	for _, exp in pairs(hitSpells[name] or {}) do if not m or exp > m then m = exp end end
	return m
end
function mod:MarkHit(name, spellName)
	local unit = UnitForName(name)
	if not unit or UnitIsUnit(unit, "player") then return end
	local _, _, _, _, _, dur, exp = UnitDebuff(unit, spellName)
	local left = (exp and exp > 0) and (exp - GetTime()) or 8
	left = math.max(3, math.min(left, 30))
	hitSpells[name] = hitSpells[name] or {}
	hitSpells[name][spellName or "?"] = GetTime() + left
	local was = hits[name]
	hits[name] = HitExpire(name)
	if not was then self:UpdatePartyUnit(unit) end
end
-- spellName＝那個減益消失了；沒給＝時間到，全部清掉
function mod:ClearHit(name, spellName)
	if not hits[name] then return end
	if spellName then
		if hitSpells[name] then hitSpells[name][spellName] = nil end
		local m = HitExpire(name)
		if m then hits[name] = m return end   -- 身上還有別的首領減益
	end
	hits[name] = nil
	hitSpells[name] = nil
	local unit = UnitForName(name)
	if unit then self:UpdatePartyUnit(unit) end
end

local throttle = 10
local counter = 0
local hitCheck, inspectTick = 0, 0
local function update(self, t)
	mod:CURSOR_UPDATE()
	counter = counter + t
	if counter > throttle then
		counter = counter - throttle
		mod:UpdateParty()
	end
	-- 中技能時間到
	hitCheck = hitCheck + t
	if hitCheck > 0.25 then
		hitCheck = 0
		local now = GetTime()
		for name, exp in pairs(hits) do
			if now >= exp then mod:ClearHit(name) end
		end
	end
	inspectTick = inspectTick + t
	if inspectTick > 1.5 then
		inspectTick = 0
		InspectTick()
	end
end

function mod:OnInitialize()
	self.db = parent.db:RegisterNamespace(modName, defaults)
	db = self.db.profile
	parent:RegisterModuleOptions(modName, options, modName)
end

function mod:OnEnable()
	db = self.db.profile
	frame:SetScript("OnUpdate", update)
	self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	self:RegisterEvent("PLAYER_TARGET_CHANGED")
	self:RegisterEvent("UNIT_HEALTH")
	self:RegisterEvent("PLAYER_TARGET_CHANGED")
	self:RegisterEvent("RAID_ROSTER_UPDATE", "UpdateParty")
	self:RegisterEvent("PARTY_MEMBERS_CHANGED", "UpdateParty")
	self:RegisterEvent("UPDATE_MOUSEOVER_UNIT", "CURSOR_UPDATE")
	self:RegisterEvent("RAID_TARGET_UPDATE", "UpdateParty")
	self:RegisterEvent("INSPECT_TALENT_READY")
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "UpdateParty")   -- 脫戰：形態／領域可能換了
	self:UpdateParty()
end

function mod:OnDisable()
	frame:SetScript("OnUpdate", nil)
	for k, v in pairs(partyMembers) do
		partyMembers[k] = free(v, self, k)
	end
	for k, v in pairs(markIcons) do free(v, self, "mark" .. k) markIcons[k] = nil end
	for k, v in pairs(hitRings) do free(v, self, "hit" .. k) hitRings[k] = nil end
	self:ResetHits()
end

local playerName
local function validUnit(unit)
	return unit and (partyMembers[unit] or UnitIsUnit(unit, "player")) and UnitIsMappable(unit, true)
end

function mod:COMBAT_LOG_EVENT_UNFILTERED(ev, timestamp, event, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, spellID, spellName, spellSchool, auraType)
	local isPlayer = bit.band(destFlags, COMBATLOG_OBJECT_TYPE_PLAYER) == COMBATLOG_OBJECT_TYPE_PLAYER
	if isPlayer then
		-- 中首領技能（敵方怪物上的減益）
		if db.hitNames and destName and auraType == "DEBUFF" and sourceFlags
			and bit.band(sourceFlags, HOSTILE_NPC) == HOSTILE_NPC then
			if event == "SPELL_AURA_APPLIED" or event == "SPELL_AURA_APPLIED_DOSE" or event == "SPELL_AURA_REFRESH" then
				if not db.hitBossOnly or BossFight() then self:MarkHit(destName, spellName) end
			elseif event == "SPELL_AURA_REMOVED" then
				self:ClearHit(destName, spellName)
			end
		end
		-- 戰鬥紀錄看到的技能猜職責（沒有天賦資料時才用得到）
		if spellNameMap[spellName] and roles[sourceName] ~= spellNameMap[spellName] then
			roles[sourceName] = spellNameMap[spellName]
			if partyMembers[sourceName] then
				local unit = UnitForName(sourceName)
				if unit then self:UpdatePartyUnit(unit) end
			end
		end
		
		if event == "SPELL_CAST_START" or event == "SPELL_CAST_SUCCESS" or event == "SPELL_HEAL" then
			if db.showSpellTargets and sourceName and destName then
				if validUnit(destName) and parent:UnitDistance(sourceName, destName) <= 50 then
					if partyMembers[sourceName] and partyMembers[destName] then
						partyMembers[sourceName]:EdgeFrom(partyMembers[destName], nil, 1, 0.5, 1, 0.5, 0.7)
					end
				end
			end
		end
	end
end

do	
	function mod:PLAYER_TARGET_CHANGED()
		local n = UnitName("target")
		local old = currentTarget
		currentTarget = nil
		if old and old.follow then self:RefreshLabel(old.follow) end
		free(highlight, self, "highlight")
		free(targetArrow, self, "targetArrow")
		if partyMembers[n] then
			currentTarget = partyMembers[n]
			self:RefreshLabel(n)

			if db.highlightTarget then
				highlight = parent:PlaceRangeMarkerOnPartyMember([[Interface\BUTTONS\IconBorder-GlowRing.blp]], n, (db.iconSize + 5).. "px", nil, 1, 0.8, 0, 1, "ADD"):Pulse(1.3, 0.4):Appear():Identify(self, "highlight")
			end
			
			if db.arrowToTarget then
				local r, g, b, a = unpack(db.targetArrowColor)
				targetArrow = partyMembers[n]:EdgeTo("player", nil, nil, r, g, b, a):Identify(self, "targetArrow")
			end
		end
	end
end

do
	local mouseover
	function mod:CURSOR_UPDATE()
		local n = UnitName("mouseover")
		if self.lastMouseover ~= n then
			self.lastMouseover = n
			free(mouseover, self, "mouseover", true)
			if partyMembers[n] and db.highlightMouseover then
				mouseover = parent:PlaceRangeMarkerOnPartyMember([[Interface\BUTTONS\IconBorder-GlowRing.blp]], n, (db.iconSize + 5).. "px", nil, 0, 0.8, 1, 1, "ADD"):Pulse(1.3, 0.4):Identify(self, "mouseover")
			end
		end
	end
end

function mod:UNIT_HEALTH(event, unit)
	local n = UnitName(unit)
	if partyMembers[n] then
		partyMembers[n].healthBar:SetHealth(unit)
	end
end

function mod:UpdateHealthBars()
	for k, v in pairs(partyMembers) do
		local unit = k
		if v.healthBar then
			v.healthBar:UpdateBar()
			v.healthBar:SetHealth(k)
		end
	end
end