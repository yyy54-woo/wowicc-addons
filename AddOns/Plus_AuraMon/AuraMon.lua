------------------------------------------------------------
-- BUFF 監控（團隊框架已搬到 RaidFrames.lua）
------------------------------------------------------------
local P = DUIPlus
local T = P.T

------------------------------------------------------------
-- BUFF 監控（兩條可移動的圖示列）
--   觸發列（預設在自己頭像上方）：自己身上的觸發／重要 buff（圖示、層數、剩餘秒數）
--     有內部冷卻的（例如德魯伊日蝕／月蝕）：buff 消失後變灰色，倒數到可以再觸發
--     也會顯示其他「30 秒以內」的自身 buff（飾品、附魔觸發…），可關
--   自己的 debuff 列（觸發列上方）：外框是驅散類型的顏色
--   目標的 debuff 列（預設在目標頭像上方）：我上的在前面、別人上的較暗
--   目標的 buff 列（目標 debuff 列上方）：跟自己的 buff 一樣只顯示觸發／重要的，我上的綠框在前、別人的較暗；
--     敵人身上可偷取／可驅散的魔法效果：藍框加跑馬燈
--   監控清單：設定視窗的「監控清單」分頁可以看、新增、刪除、恢復
--   移動：/dpa（解鎖後拖曳，再打一次鎖定）；/dpa add 技能ID、/dpa del 技能ID、/dpa list、/dpa short
------------------------------------------------------------
do
local AM = P.RegisterModule("auramon", "BUFF 監控",
    "自己頭像上方顯示觸發的 buff（層數、秒數、內部冷卻）和自己身上的 debuff；目標頭像上方顯示目標的 debuff 和 buff。/dpa 解鎖移動", {
        defaults = { short = true, size = 30, debuffs = true, extra = {}, removed = {},
            rightCancel = true, safe = true, myDebuffs = true, tAllDebuffs = true, tBuffs = true },
    })

-- 各職業預設的觸發／重要 buff（技能編號；比對時用名稱，所以不同等級都算）
local PROCS = {
    DRUID = { 48518, 48517, 16870, 16886, 48391, 69369, 50334, 52610 },
    SHAMAN = { 53817, 53390, 16246, 64701, 30823 },
    MAGE = { 48108, 44401, 57761, 44544, 12536, 12472, 12042, 11129 },
    PRIEST = { 33151, 63734, 15258, 59889, 14751, 10060 },
    PALADIN = { 59578, 54149, 31884, 54428, 20216, 31834 },
    WARRIOR = { 52437, 46916, 60503, 50227, 12292, 1719, 46924 },
    HUNTER = { 56453, 53220, 3045, 34471, 70728 },
    ROGUE = { 6774, 13750, 13877, 63848 },
    DEATHKNIGHT = { 51124, 59052, 49222, 51271, 55233 },
    WARLOCK = { 47383, 63167, 34936, 17941, 64371, 47241, 54274 },
}
-- 保命 buff（不分職業，別人給的保護祝福也算）：一定顯示，右鍵可以取消
--   寒冰屏障、影散、聖盾術、保護祝福、聖佑術、威懾、暗影披風、冰錮堅韌、法術反射
local SAFE = { 45438, 47585, 642, 10278, 498, 19263, 31224, 48792, 23920 }
-- 內部冷卻（秒）：觸發後多久才能再觸發
local ICD = { [48518] = 30, [48517] = 30 }

local bars = {}                    -- [key] = 圖示列（自己 buff、自己 debuff、目標 debuff、目標 buff 分開）
local BAR_ORDER = { "proc", "mydebuff", "debuff", "tbuff" }
local BAR_LABEL = { proc = "自己的 buff（觸發／重要）", mydebuff = "自己的 debuff", debuff = "目標的 debuff", tbuff = "目標的 buff" }
local tracked, icdOf = {}, {}      -- [buff 名稱] = 技能編號；[名稱] = 內部冷卻秒數
local lastProc = {}                -- [名稱] = 觸發時間（GetTime）

local function Rebuild()
    wipe(tracked) wipe(icdOf)
    local _, cls = UnitClass("player")
    local function add(id)
        local n = GetSpellInfo(id)
        if n and not AM.db.removed[tostring(id)] then
            tracked[n] = id
            if ICD[id] then icdOf[n] = ICD[id] end
        end
    end
    for _, id in ipairs(PROCS[cls] or {}) do add(id) end
    if AM.db.safe then for _, id in ipairs(SAFE) do add(id) end end
    for id in pairs(AM.db.extra) do add(tonumber(id)) end
end

local function Fmt(s)
    if s >= 60 then return format("%dm", math.floor(s / 60 + 0.5)) end
    if s >= 10 then return format("%d", s) end
    return format("%.1f", s)
end

-- 每一列自己的外觀設定（觸發 buff 列、目標 debuff 列分開調）
local LDEF = {
    dir = "RIGHT", grow = "UP", perRow = 8, rows = 2, size = 30, gap = 3,
    timeSize = 13, countSize = 11, timePos = "CENTER", showTime = true,
    cdAnim = true, border = true, tooltip = true, alpha = 1,
}
local function Layout(key)
    local db = AM.db
    db.layout = db.layout or {}
    local l = db.layout[key]
    if not l then
        l = {}
        -- 舊版只有一組設定：搬到兩列
        for _, k in ipairs({ "dir", "grow", "perRow", "rows", "size", "cdAnim" }) do
            if db[k] ~= nil then l[k] = db[k] end
        end
        db.layout[key] = l
    end
    for k, v in pairs(LDEF) do if l[k] == nil then l[k] = v end end
    return l
end

local function MakeBar(name, key, label, defaultPoint)
    local f = CreateFrame("Frame", name, UIParent)
    f.key = key
    f:SetWidth(200)
    f:SetHeight(Layout(key).size)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f.icons = {}
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetTexture(0.1, 0.5, 1, 0.35)
    f.bg:Hide()
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.label:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
    f.label:SetText(label .. "（拖曳移動，/dpa 鎖定）")
    f.label:Hide()
    f:RegisterForDrag("LeftButton")
    -- 綁定在另一個框上時，拖它等於拖那個框（兩個一起動）
    f:SetScript("OnDragStart", function(s)
        if AM.db.locked then return end
        local m = (s.parentKey and AM.db.attach[s.key] and bars[s.parentKey]) or s
        s.moving = m
        m:StartMoving()
    end)
    f:SetScript("OnDragStop", function(s)
        local m = s.moving or s
        s.moving = nil
        m:StopMovingOrSizing()
        local p, _, rp, x, y = m:GetPoint()
        AM.db["pos_" .. m:GetName()] = { p, rp, x, y }
    end)
    f.defaultPoint = defaultPoint
    return f
end

-- 放到該在的位置：綁定的貼在另一個框上方；不然用記住的位置，沒有就用預設位置
local ATTACH_TO = { mydebuff = "proc", tbuff = "debuff" }
local function Place(f)
    f:ClearAllPoints()
    local pos = AM.db["pos_" .. f:GetName()]
    if f.parentKey and AM.db.attach[f.key] and bars[f.parentKey] then
        f:SetPoint("BOTTOMLEFT", bars[f.parentKey], "TOPLEFT", 0, 16)
    elseif pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f.defaultPoint(f)
    end
end
-- 綁定／取消綁定：取消時停在現在的位置，之後各自拖
local function SetAttach(key, v)
    local f = bars[key]
    if not v and f and f:GetLeft() then
        AM.db["pos_" .. f:GetName()] = { "BOTTOMLEFT", "BOTTOMLEFT", f:GetLeft(), f:GetBottom() }
    end
    AM.db.attach[key] = v and true or nil
    if f then Place(f) end
end

-- 右鍵取消自己身上的 buff（冰箱、影散、聖盾…）；用名稱再確認一次，避免 buff 順序變了取消錯
local function CancelMine(self)
    if not (AM.db.rightCancel and self.unit == "player" and self.filter == "HELPFUL" and self.spell) then return end
    if UnitBuff("player", self.index) == self.spell then
        CancelUnitBuff("player", self.index)
        return
    end
    for i = 1, 40 do
        local n = UnitBuff("player", i)
        if not n then break end
        if n == self.spell then CancelUnitBuff("player", i) return end
    end
end

local shineN = 0
local function Icon(bar, i)
    local b = bar.icons[i]
    if b then return b end
    b = CreateFrame("Frame", nil, bar)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -1, 1)
    b.border:SetPoint("BOTTOMRIGHT", 1, -1)
    b.border:SetTexture(0, 0, 0, 1)
    -- 冷卻動畫（buff 用反向：剩越少陰影越多；內部冷卻用一般方向）
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.tex)
    -- 文字放在動畫上面一層
    b.over = CreateFrame("Frame", nil, b)
    b.over:SetAllPoints()
    b.over:SetFrameLevel(b.cd:GetFrameLevel() + 2)
    b.time = b.over:CreateFontString(nil, "OVERLAY")
    b.count = b.over:CreateFontString(nil, "OVERLAY")
    -- 跑馬燈框（寵物自動施法那種沿著外框繞的光點）：敵方身上可偷取／可驅散的 buff
    --   這個樣板一定要有名字（3.3.5 的 AutoCastShine_OnLoad 用名字找光點），沒名字會報錯
    shineN = shineN + 1
    b.shine = CreateFrame("Frame", "DUIPlusAuraShine" .. shineN, b, "AutoCastShineTemplate")
    b.shine:SetPoint("TOPLEFT", -2, 2)
    b.shine:SetPoint("BOTTOMRIGHT", 2, -2)
    b.shine:SetFrameLevel(b.over:GetFrameLevel() + 1)
    b:SetScript("OnEnter", function(self)
        if not self.spell or not Layout(bar.key).tooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.unit and self.index then
            if self.filter == "HARMFUL" then GameTooltip:SetUnitDebuff(self.unit, self.index) else GameTooltip:SetUnitBuff(self.unit, self.index) end
        else
            GameTooltip:SetText(self.spell)
            GameTooltip:AddLine("內部冷卻中，倒數到可以再觸發", 0.7, 0.7, 0.7)
        end
        if self.unit == "player" and self.filter == "HELPFUL" and AM.db.rightCancel then
            GameTooltip:AddLine("右鍵：取消這個 buff", 1, 0.82, 0)
        end
        if self.id then GameTooltip:AddLine("技能ID " .. self.id .. "（/dpa del " .. self.id .. " 不再監控）", 0.4, 0.7, 1) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnMouseUp", function(self, btn) if btn == "RightButton" then CancelMine(self) end end)
    bar.icons[i] = b
    return b
end

-- 排列：一行幾個、最多幾行、往右／往左、行往上／往下長、間距
local function Fill(bar, list)
    local l = Layout(bar.key)
    local s, gap = l.size, l.gap
    local per, rows = math.max(1, l.perRow), math.max(1, l.rows)
    local left, down = l.dir == "LEFT", l.grow == "DOWN"
    local point = (down and "TOP" or "BOTTOM") .. (left and "RIGHT" or "LEFT")
    bar:SetWidth(math.max(1, per * (s + gap) - gap))
    bar:SetHeight(math.max(1, rows * (s + gap) - gap))
    bar:SetAlpha(l.alpha)
    local mouse = l.tooltip or (bar.key == "proc" and AM.db.rightCancel)
    local sig = s .. ":" .. l.timeSize .. ":" .. l.countSize .. ":" .. l.timePos
    local n = math.min(#list, per * rows)
    for i = 1, n do
        local e = list[i]
        local b = Icon(bar, i)
        if b.sig ~= sig then
            b.sig = sig
            b:SetWidth(s)
            b:SetHeight(s)
            b.time:SetFont(STANDARD_TEXT_FONT, l.timeSize, "OUTLINE")
            b.count:SetFont(STANDARD_TEXT_FONT, l.countSize, "OUTLINE")
            b.count:SetTextColor(1, 0.9, 0.2)
            b.time:ClearAllPoints()
            b.count:ClearAllPoints()
            if l.timePos == "TOP" then
                b.time:SetPoint("TOP", 0, -1)
                b.count:SetPoint("BOTTOMRIGHT", 1, 1)
            elseif l.timePos == "BOTTOM" then
                b.time:SetPoint("BOTTOM", 0, 1)
                b.count:SetPoint("TOPRIGHT", 1, -1)
            else
                b.time:SetPoint("CENTER", 0, 0)
                b.count:SetPoint("BOTTOMRIGHT", 1, 1)
            end
        end
        -- 外框：debuff 用驅散類型的顏色、目標的 buff 用綠／藍色（有顏色的一定顯示），其他照「黑色外框」設定
        if e.bc then
            b.border:SetTexture(e.bc[1], e.bc[2], e.bc[3], 1)
            b.border:Show()
        elseif l.border then
            b.border:SetTexture(0, 0, 0, 1)
            b.border:Show()
        else
            b.border:Hide()
        end
        if e.dim then b.tex:SetVertexColor(0.55, 0.55, 0.55) else b.tex:SetVertexColor(1, 1, 1) end
        if (e.shine and true or false) ~= (b.shining or false) then
            b.shining = e.shine and true or false
            if b.shining then AutoCastShine_AutoCastStart(b.shine, 0.3, 0.8, 1) else AutoCastShine_AutoCastStop(b.shine) end
        end
        b:EnableMouse(mouse and true or false)
        local col, row = (i - 1) % per, math.floor((i - 1) / per)
        b:ClearAllPoints()
        b:SetPoint(point, bar, point, (left and -1 or 1) * col * (s + gap), (down and -1 or 1) * row * (s + gap))
        b.tex:SetTexture(e.icon)
        b.tex:SetDesaturated(e.icd and true or false)
        b.time:SetText((l.showTime and e.left) and Fmt(e.left) or "")
        if e.icd then b.time:SetTextColor(0.7, 0.7, 0.7)
        elseif e.left and e.left < 5 then b.time:SetTextColor(1, 0.3, 0.3)
        else b.time:SetTextColor(1, 1, 1) end
        b.count:SetText((e.count and e.count > 1) and e.count or "")
        b.spell, b.id, b.unit, b.index, b.filter = e.name, e.id, e.unit, e.index, e.filter
        -- 冷卻動畫：同一個 buff 沒變就不重設（不然動畫會一直從頭開始）
        if l.cdAnim and e.start and e.dur and e.dur > 0 then
            if b.cdStart ~= e.start or b.cdDur ~= e.dur or b.cdIcd ~= (e.icd and true or false) then
                b.cdStart, b.cdDur, b.cdIcd = e.start, e.dur, (e.icd and true or false)
                b.cd:SetReverse(not e.icd)
                b.cd:SetCooldown(e.start, e.dur)
            end
            b.cd:Show()
        else
            b.cdStart, b.cdDur = nil, nil
            b.cd:Hide()
        end
        b:Show()
    end
    for i = n + 1, #bar.icons do
        local b = bar.icons[i]
        if b.shining then b.shining = false AutoCastShine_AutoCastStop(b.shine) end
        b:Hide()
    end
end
local procList, myDebuffList, debuffList, tBuffList = {}, {}, {}, {}
local BUFF_GREEN, BUFF_STEAL = { 0.2, 0.8, 0.2 }, { 0.3, 0.75, 1 }
local DEBUFF_COLORS = {}
local function DebuffColor(dtype)
    local key = dtype or "none"
    if not DEBUFF_COLORS[key] then
        local c = DebuffTypeColor and (DebuffTypeColor[key] or DebuffTypeColor.none)
        DEBUFF_COLORS[key] = c and { c.r, c.g, c.b } or { 0.8, 0, 0 }
    end
    return DEBUFF_COLORS[key]
end
local function Scan()
    local now = GetTime()
    wipe(procList)
    local seen = {}
    for i = 1, 40 do
        local name, _, icon, count, _, dur, expires, caster, _, _, id = UnitBuff("player", i)
        if not name then break end
        local mine = caster == "player" or caster == "pet" or caster == "vehicle"
        local left = (expires and expires > 0) and (expires - now) or nil
        if tracked[name] or (AM.db.short and mine and dur and dur > 0 and dur <= 30) then
            seen[name] = true
            if icdOf[name] and not lastProc[name] then lastProc[name] = now - ((dur or 0) - (left or 0)) end
            procList[#procList + 1] = { name = name, icon = icon, count = count, left = left, id = id or tracked[name],
                unit = "player", index = i, filter = "HELPFUL", tracked = tracked[name] and 1 or 2,
                start = (expires and dur and dur > 0) and (expires - dur) or nil, dur = dur }
        end
    end
    -- 內部冷卻中（buff 已經消失，還不能再觸發）：灰色圖示倒數
    for name, cd in pairs(icdOf) do
        if not seen[name] and lastProc[name] then
            local left = lastProc[name] + cd - now
            if left > 0 then
                local _, _, icon = GetSpellInfo(tracked[name])
                procList[#procList + 1] = { name = name, icon = icon, left = left, icd = true, id = tracked[name], tracked = 3,
                    start = lastProc[name], dur = cd }
            else
                lastProc[name] = nil
            end
        end
    end
    table.sort(procList, function(a, b)
        if a.tracked ~= b.tracked then return a.tracked < b.tracked end
        return (a.left or 999) < (b.left or 999)
    end)
    Fill(bars.proc, procList)

    -- 排序：監控清單裡的技能 → 同一類（grp）→ 剩下時間短的在前
    local function SortAuras(a, b)
        if a.grp ~= b.grp then return a.grp < b.grp end
        return (a.left or 999) < (b.left or 999)
    end
    local function Aura(list, unit, i, filter, name, icon, count, dur, expires, id, grp)
        local e = { name = name, icon = icon, count = count, id = id, unit = unit, index = i, filter = filter,
            left = (expires and expires > 0) and (expires - now) or nil, grp = grp - (tracked[name] and 0.5 or 0),
            start = (expires and dur and dur > 0) and (expires - dur) or nil, dur = dur }
        list[#list + 1] = e
        return e
    end

    -- 自己身上的 debuff：外框是驅散類型的顏色
    wipe(myDebuffList)
    if AM.db.myDebuffs then
        for i = 1, 40 do
            local name, _, icon, count, dtype, dur, expires, _, _, _, id = UnitDebuff("player", i)
            if not name then break end
            Aura(myDebuffList, "player", i, "HARMFUL", name, icon, count, dur, expires, id, 1).bc = DebuffColor(dtype)
        end
        table.sort(myDebuffList, SortAuras)
    end
    Fill(bars.mydebuff, myDebuffList)

    -- 目標的 debuff：我上的在前；別人上的較暗、外框是驅散類型的顏色
    wipe(debuffList)
    if AM.db.debuffs and UnitExists("target") then
        for i = 1, 40 do
            local name, _, icon, count, dtype, dur, expires, caster, _, _, id = UnitDebuff("target", i)
            if not name then break end
            local mine = caster == "player" or caster == "pet" or caster == "vehicle"
            if mine or AM.db.tAllDebuffs then
                local e = Aura(debuffList, "target", i, "HARMFUL", name, icon, count, dur, expires, id, mine and 1 or 2)
                if not mine then e.dim, e.bc = true, DebuffColor(dtype) end
            end
        end
        table.sort(debuffList, SortAuras)
    end
    Fill(bars.debuff, debuffList)

    -- 目標的 buff（目標可能是隊友也可能是敵人）：跟自己的 buff 一樣只顯示觸發／重要的
    --   我上的（綠框）排前面、別人上的較暗；監控清單裡的、30 秒內的觸發 buff 也顯示
    --   敵人身上可偷取／可驅散的魔法效果：一定顯示、藍框加跑馬燈，排最前面
    wipe(tBuffList)
    if AM.db.tBuffs and UnitExists("target") then
        local enemy = UnitCanAttack("player", "target")
        for i = 1, 40 do
            local name, _, icon, count, dtype, dur, expires, caster, stealable, _, id = UnitBuff("target", i)
            if not name then break end
            local mine = caster == "player" or caster == "pet" or caster == "vehicle"
            local steal = enemy and (stealable or dtype == "Magic")
            local short = AM.db.short and dur and dur > 0 and dur <= 30
            if steal or mine or tracked[name] or short then
                local e = Aura(tBuffList, "target", i, "HELPFUL", name, icon, count, dur, expires, id, steal and 0 or (mine and 1 or 2))
                if steal then
                    e.bc, e.shine = BUFF_STEAL, true
                elseif mine then
                    e.bc = BUFF_GREEN
                else
                    e.dim = not tracked[name] -- 監控清單裡的（保命、觸發）就算別人上的也不變暗
                end
            end
        end
        table.sort(tBuffList, SortAuras)
    end
    Fill(bars.tbuff, tBuffList)
end

local function SetLocked(v)
    AM.db.locked = v
    for _, f in pairs(bars) do
        f:EnableMouse(not v)
        if v then f.bg:Hide() f.label:Hide() else f.bg:Show() f.label:Show() end
    end
    P.Print(v and "BUFF 監控已鎖定。" or "BUFF 監控已解鎖：拖曳藍色框移動，再打 /dpa 鎖定。")
end

local function ResetPositions()
    for _, f in pairs(bars) do
        AM.db["pos_" .. f:GetName()] = nil
    end
    for _, key in ipairs(BAR_ORDER) do Place(bars[key]) end
end

local ev = CreateFrame("Frame")
local acc = 0
ev:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc < 0.1 then return end
    acc = 0
    Scan()
end)
ev:SetScript("OnEvent", function(self, event, unit)
    if event == "PLAYER_TALENT_UPDATE" or event == "LEARNED_SPELL_IN_TAB" then Rebuild() end
    Scan()
end)

function AM:Enable()
    if not bars.proc then
        -- 預設位置：自己的 buff 在自己頭像上方、自己的 debuff 再往上；目標的 debuff 在目標頭像上方、目標的 buff 再往上
        bars.proc = MakeBar("DUIPlusProcBar", "proc", BAR_LABEL.proc, function(f)
            if PlayerFrame then f:SetPoint("BOTTOMLEFT", PlayerFrame, "TOPLEFT", 90, 2) else f:SetPoint("CENTER", -200, -100) end
        end)
        -- 預設位置直接對頭像，不掛在另一個框上：buff 和 debuff 框各自拖、各自記位置
        bars.mydebuff = MakeBar("DUIPlusMyDebuffBar", "mydebuff", BAR_LABEL.mydebuff, function(f)
            if PlayerFrame then f:SetPoint("BOTTOMLEFT", PlayerFrame, "TOPLEFT", 90, 84) else f:SetPoint("CENTER", -200, -20) end
        end)
        bars.debuff = MakeBar("DUIPlusDebuffBar", "debuff", BAR_LABEL.debuff, function(f)
            if TargetFrame then f:SetPoint("BOTTOMLEFT", TargetFrame, "TOPLEFT", 10, 2) else f:SetPoint("CENTER", 200, -100) end
        end)
        bars.tbuff = MakeBar("DUIPlusTargetBuffBar", "tbuff", BAR_LABEL.tbuff, function(f)
            if TargetFrame then f:SetPoint("BOTTOMLEFT", TargetFrame, "TOPLEFT", 10, 84) else f:SetPoint("CENTER", 200, -20) end
        end)
        if AM.db.locked == nil then AM.db.locked = true end
        AM.db.attach = AM.db.attach or {}
        for key, parent in pairs(ATTACH_TO) do bars[key].parentKey = parent end
        for _, key in ipairs(BAR_ORDER) do Place(bars[key]) end
        for _, f in pairs(bars) do f:EnableMouse(not AM.db.locked) end
    end
    Rebuild()
    for _, f in pairs(bars) do f:Show() end
    -- 小地圖按鈕：左鍵＝解鎖／鎖定移動；Shift＋左鍵＝開關「其他 30 秒以內的自身 buff」；右鍵＝插件總覽
    if not self.mm then
        self.mm = P.MinimapButton("auramon", "Interface\\Icons\\Spell_Nature_Lightning", "BUFF 監控",
            { "左鍵：設定（排列、一行幾個、幾行、大小、冷卻動畫）", "Shift＋左鍵：解鎖／鎖定移動", "指令：/dpa" }, function()
                if IsShiftKeyDown() then SetLocked(not AM.db.locked) else AM:ShowConfig() end
            end, 255)
    end
    ev:RegisterEvent("PLAYER_TARGET_CHANGED")
    ev:RegisterEvent("PLAYER_TALENT_UPDATE")
    ev:RegisterEvent("LEARNED_SPELL_IN_TAB")
    ev:Show()
end

function AM:Disable()
    ev:UnregisterAllEvents()
    ev:Hide()
    for _, f in pairs(bars) do f:Hide() end
end

-- 設定視窗（/plus 插件總覽 →「BUFF 監控」的「設定」、小地圖按鈕左鍵、/dpa config）
--   分頁：「外觀與顯示」（四個列各自的排列、大小、文字）、「監控清單」（看／新增／刪除監控的技能）
local cfgWin
function AM:ShowConfig()
    if not bars.proc then return end
    if not cfgWin then
        cfgWin = P.Window("DUIPlusAuraConfig", "BUFF 監控設定", 600, 640)
        local root = cfgWin.content
        local function Apply() Scan() end

        -- 分頁按鈕
        local pages, tabs = {}, {}
        local function ShowPage(k)
            for name, pg in pairs(pages) do
                if name == k then pg:Show() else pg:Hide() end
                tabs[name]:SetActive(name == k)
            end
            if pages[k].OnShowPage then pages[k].OnShowPage() end
        end
        local function Page(key, text, x)
            local pg = CreateFrame("Frame", nil, root)
            pg:SetPoint("TOPLEFT", 0, -32)
            pg:SetPoint("BOTTOMRIGHT", 0, 0)
            pages[key] = pg
            local t = P.Button(root, text, 130, 24, function() ShowPage(key) end)
            t:SetPoint("TOPLEFT", x, 0)
            tabs[key] = t
            return pg
        end

        ----------------------------------------------------------------
        -- 分頁一：外觀與顯示
        ----------------------------------------------------------------
        local c = Page("look", "外觀與顯示", 0)
        local sel = "proc"                     -- 目前在調哪一列
        local ctl = {}
        local function Cur() return Layout(sel) end
        local function RefreshAll() for _, w in ipairs(ctl) do if w.Refresh then w:Refresh() end end end
        local col = { 0, 0 }
        local function Add(ci, w, h)
            w:SetPoint("TOPLEFT", (ci - 1) * 296, -col[ci])
            w:SetWidth(276)
            col[ci] = col[ci] + (h or 24)
            ctl[#ctl + 1] = w
            return w
        end
        local function Head(ci, text)
            local t = P.Text(c, 13, 0.09 * 1.6, 0.52 * 1.6, 0.82 * 1.2)
            t:SetPoint("TOPLEFT", (ci - 1) * 296, -col[ci] - 2)
            t:SetText(text)
            col[ci] = col[ci] + 22
        end
        -- 每一列的設定值（讀寫目前選的那一列）
        local function Opt(k) return function() return Cur()[k] end, function(v) Cur()[k] = v Apply() end end

        Head(1, "要調整的列")
        local choices = {}
        for _, key in ipairs(BAR_ORDER) do choices[#choices + 1] = { key, BAR_LABEL[key] } end
        local choice = Add(1, P.Choice(c, "目前調整", choices, function() return sel end, function(v) sel = v RefreshAll() end), 30)
        choice.button:SetWidth(170)
        Head(1, "排列")
        local g, s = Opt("dir")
        Add(1, P.Choice(c, "排列方向", { { "RIGHT", "往右排" }, { "LEFT", "往左排" } }, g, s), 28)
        g, s = Opt("grow")
        Add(1, P.Choice(c, "超過一行時", { { "UP", "往上長" }, { "DOWN", "往下長" } }, g, s), 28)
        g, s = Opt("perRow")
        Add(1, P.Slider(c, "一行幾個", 1, 20, 1, g, s), 42)
        g, s = Opt("rows")
        Add(1, P.Slider(c, "最多幾行", 1, 6, 1, g, s), 42)
        g, s = Opt("size")
        Add(1, P.Slider(c, "圖示大小", 12, 80, 1, g, s), 42)
        g, s = Opt("gap")
        Add(1, P.Slider(c, "圖示間距", 0, 20, 1, g, s), 42)

        Head(2, "文字與外觀")
        g, s = Opt("timePos")
        Add(2, P.Choice(c, "秒數位置", { { "CENTER", "圖示中間" }, { "TOP", "圖示上緣" }, { "BOTTOM", "圖示下緣" } }, g, s), 28)
        g, s = Opt("timeSize")
        Add(2, P.Slider(c, "秒數文字大小", 6, 30, 1, g, s), 42)
        g, s = Opt("countSize")
        Add(2, P.Slider(c, "層數文字大小", 6, 30, 1, g, s), 42)
        g, s = Opt("alpha")
        Add(2, P.Slider(c, "透明度", 0.1, 1, 0.05, g, s, "%.2f"), 42)
        g, s = Opt("showTime")
        Add(2, P.Check(c, "顯示剩餘秒數", g, s))
        g, s = Opt("cdAnim")
        Add(2, P.Check(c, "冷卻動畫（反向：剩越少陰影越多）", g, s))
        g, s = Opt("border")
        Add(2, P.Check(c, "圖示黑色外框", g, s))
        g, s = Opt("tooltip")
        Add(2, P.Check(c, "滑鼠指著顯示說明", g, s))

        -- 下半部：要顯示哪些列、共用選項
        local y = math.max(col[1], col[2]) + 8
        col[1], col[2] = y, y
        Head(1, "顯示")
        col[2] = col[1]
        Add(1, P.Check(c, "自己的 debuff 列", function() return AM.db.myDebuffs end,
            function(v) AM.db.myDebuffs = v Apply() end))
        Add(2, P.Check(c, "也顯示 30 秒內的觸發 buff（自己、目標）", function() return AM.db.short end,
            function(v) AM.db.short = v Apply() end))
        Add(1, P.Check(c, "目標的 debuff 列", function() return AM.db.debuffs end, function(v) AM.db.debuffs = v Apply() end))
        Add(2, P.Check(c, "目標 debuff 也顯示別人上的（較暗）", function() return AM.db.tAllDebuffs end,
            function(v) AM.db.tAllDebuffs = v Apply() end))
        Add(1, P.Check(c, "目標的 buff 列", function() return AM.db.tBuffs end,
            function(v) AM.db.tBuffs = v Apply() end))
        Add(2, P.Check(c, "保命 buff 一定顯示（冰箱、影散、聖盾…）", function() return AM.db.safe end,
            function(v) AM.db.safe = v Rebuild() Apply() end))
        Add(1, P.Check(c, "解鎖（拖曳藍色框移動位置）", function() return not AM.db.locked end, function(v) SetLocked(not v) end))
        Add(2, P.Check(c, "右鍵取消自己身上的 buff", function() return AM.db.rightCancel end,
            function(v) AM.db.rightCancel = v Apply() end))
        Add(1, P.Check(c, "自己的 debuff 框綁在自己的 buff 框上（一起移動）", function() return AM.db.attach.mydebuff end,
            function(v) SetAttach("mydebuff", v) end))
        col[2] = col[1]
        Add(1, P.Check(c, "目標的 buff 框綁在目標的 debuff 框上（一起移動）", function() return AM.db.attach.tbuff end,
            function(v) SetAttach("tbuff", v) end))
        y = math.max(col[1], col[2]) + 8

        local copy = P.Button(c, "把這列的外觀套到其他列", 180, 22, function()
            local src = Layout(sel)
            for _, key in ipairs(BAR_ORDER) do
                if key ~= sel then
                    local dst = Layout(key)
                    for k in pairs(LDEF) do dst[k] = src[k] end
                end
            end
            Apply()
            P.Print("已把「" .. BAR_LABEL[sel] .. "」的外觀套到其他列。")
        end)
        copy:SetPoint("TOPLEFT", 0, -y)
        local def = P.Button(c, "這列恢復預設外觀", 150, 22, function()
            local l = Layout(sel)
            for k, v in pairs(LDEF) do l[k] = v end
            RefreshAll()
            Apply()
        end)
        def:SetPoint("LEFT", copy, "RIGHT", 8, 0)
        local rst = P.Button(c, "位置重設", 100, 22, function()
            ResetPositions()
            P.Print("位置已重設到頭像上方。")
        end)
        rst:SetPoint("LEFT", def, "RIGHT", 8, 0)
        c.OnShowPage = RefreshAll

        ----------------------------------------------------------------
        -- 分頁二：監控清單（職業預設、保命、自訂；可以刪除、恢復、新增）
        ----------------------------------------------------------------
        local L2 = Page("list", "監控清單", 136)
        local head = P.Text(L2, 12, 0.85, 0.85, 0.85)
        head:SetPoint("TOPLEFT", 0, 0)
        head:SetWidth(580)
        head:SetJustifyH("LEFT")
        head:SetText("清單裡的 buff 在自己身上時一定顯示；在 debuff／目標列裡排在同一類的最前面。")

        local idBox = CreateFrame("EditBox", nil, L2)
        idBox:SetAutoFocus(false)
        idBox:SetNumeric(true)
        idBox:SetMaxLetters(7)
        idBox:SetWidth(100)
        idBox:SetHeight(22)
        idBox:SetFontObject(ChatFontNormal)
        idBox:SetTextInsets(6, 6, 0, 0)
        P.Skin(idBox, T.content, T.border)
        idBox:SetPoint("TOPLEFT", 0, -22)
        idBox:SetScript("OnEscapePressed", idBox.ClearFocus)
        local idTip = P.Text(L2, 11, 0.7, 0.7, 0.7)

        local ROWS, RH = 17, 26
        local rows, entries, offset = {}, {}, 0
        local function Build()
            wipe(entries)
            local _, cls = UnitClass("player")
            local seen = {}
            local function add(id, src)
                if seen[id] then return end
                seen[id] = true
                local name, _, icon = GetSpellInfo(id)
                local off = (src ~= "自訂") and AM.db.removed[tostring(id)] or (src == "保命" and not AM.db.safe)
                entries[#entries + 1] = { id = id, name = name or "?", icon = icon, src = src, off = off and true or false }
            end
            local custom = {}
            for sid in pairs(AM.db.extra) do custom[#custom + 1] = tonumber(sid) end
            table.sort(custom)
            for _, id in ipairs(custom) do add(id, "自訂") end
            for _, id in ipairs(PROCS[cls] or {}) do add(id, "職業預設") end
            for _, id in ipairs(SAFE) do add(id, "保命") end
        end
        local Draw
        local function Changed()
            Rebuild()
            Apply()
            Build()
            Draw()
        end
        Draw = function()
            local maxOff = math.max(0, #entries - ROWS)
            if offset > maxOff then offset = maxOff end
            for i = 1, ROWS do
                local r, e = rows[i], entries[i + offset]
                if e then
                    r.e = e
                    r.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                    r.icon:SetDesaturated(e.off)
                    r.name:SetText(e.name)
                    r.name:SetTextColor(e.off and 0.5 or 1, e.off and 0.5 or 1, e.off and 0.5 or 1)
                    r.id:SetText(e.id)
                    r.src:SetText(e.src .. ((e.src == "保命" and not AM.db.safe) and "（已關閉）" or (e.off and "（已刪除）" or "")))
                    if e.src == "保命" and not AM.db.safe then
                        r.btn:Hide()
                    else
                        r.btn.text:SetText(e.off and "恢復" or "刪除")
                        r.btn:Show()
                    end
                    r:Show()
                else
                    r.e = nil
                    r:Hide()
                end
            end
            idTip:SetText(format("共 %d 個（滾輪捲動）　滑鼠指著監控圖示就看得到技能ID", #entries))
        end
        for i = 1, ROWS do
            local r = CreateFrame("Frame", nil, L2)
            r:SetHeight(RH - 2)
            r:SetPoint("TOPLEFT", 0, -52 - (i - 1) * RH)
            r:SetPoint("RIGHT", L2, "RIGHT", 0, 0)
            r:EnableMouse(true)
            r.bg = r:CreateTexture(nil, "BACKGROUND")
            r.bg:SetAllPoints()
            r.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.08)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetWidth(RH - 4)
            r.icon:SetHeight(RH - 4)
            r.icon:SetPoint("LEFT", 2, 0)
            r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            r.name = P.Text(r, 12)
            r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
            r.name:SetWidth(220)
            r.id = P.Text(r, 11, 0.4, 0.7, 1)
            r.id:SetPoint("LEFT", 260, 0)
            r.src = P.Text(r, 11, 0.7, 0.7, 0.7)
            r.src:SetPoint("LEFT", 330, 0)
            r.btn = P.Button(r, "刪除", 60, 20, function(self)
                local e = self:GetParent().e
                if not e then return end
                local sid = tostring(e.id)
                if e.src == "自訂" then
                    AM.db.extra[sid] = nil
                    AM.db.removed[sid] = nil
                    P.Print("不再監控：" .. e.name .. "（" .. e.id .. "）")
                elseif e.off then
                    AM.db.removed[sid] = nil
                    P.Print("恢復監控：" .. e.name .. "（" .. e.id .. "）")
                else
                    AM.db.removed[sid] = true
                    P.Print("不再監控：" .. e.name .. "（" .. e.id .. "）")
                end
                Changed()
            end)
            r.btn:SetPoint("RIGHT", -4, 0)
            r:SetScript("OnEnter", function(self)
                if not self.e then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink("spell:" .. self.e.id)
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            rows[i] = r
        end
        L2:EnableMouseWheel(true)
        L2:SetScript("OnMouseWheel", function(self, d)
            offset = math.max(0, offset - d * 3)
            Draw()
        end)

        local function AddId()
            local id = tonumber(idBox:GetText())
            if not id then return end
            if not GetSpellInfo(id) then P.Print("找不到技能ID " .. id .. "。") return end
            AM.db.extra[tostring(id)] = true
            AM.db.removed[tostring(id)] = nil
            idBox:SetText("")
            idBox:ClearFocus()
            offset = 0
            P.Print("監控：" .. GetSpellInfo(id) .. "（" .. id .. "）")
            Changed()
        end
        idBox:SetScript("OnEnterPressed", AddId)
        local addB = P.Button(L2, "新增", 60, 22, AddId)
        addB:SetPoint("LEFT", idBox, "RIGHT", 6, 0)
        local resetB = P.Button(L2, "預設的全部恢復", 120, 22, function()
            wipe(AM.db.removed)
            P.Print("職業預設和保命 buff 已全部恢復監控。")
            Changed()
        end)
        resetB:SetPoint("LEFT", addB, "RIGHT", 6, 0)
        idTip:SetPoint("LEFT", resetB, "RIGHT", 10, 0)
        L2.OnShowPage = function() Build() Draw() end

        cfgWin.OnShowHook = function() ShowPage(cfgWin.page or "look") end
        cfgWin.ShowPage = function(k) cfgWin.page = k ShowPage(k) end
        for k, t in pairs(tabs) do
            local key = k
            t:SetScript("OnClick", function() cfgWin.page = key ShowPage(key) end)
        end
    end
    if cfgWin:IsShown() then cfgWin:Hide() else cfgWin:Show() end
end

function AM:OpenButton()
    self:ShowConfig()
end

SLASH_DUIPLUSAURA1 = "/dpa"
SlashCmdList.DUIPLUSAURA = function(msg)
    msg = strtrim(msg or "")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if not bars.proc then P.Print("先在 /plus 啟用「BUFF 監控」。") return end
    if cmd == "add" and tonumber(arg) then
        AM.db.extra[tostring(tonumber(arg))] = true
        AM.db.removed[tostring(tonumber(arg))] = nil
        Rebuild()
        P.Print("監控：" .. (GetSpellInfo(tonumber(arg)) or arg))
    elseif cmd == "del" and tonumber(arg) then
        AM.db.extra[tostring(tonumber(arg))] = nil
        AM.db.removed[tostring(tonumber(arg))] = true
        Rebuild()
        P.Print("不再監控：" .. (GetSpellInfo(tonumber(arg)) or arg))
    elseif cmd == "list" then
        local t = {}
        for n, id in pairs(tracked) do t[#t + 1] = n .. "(" .. id .. ")" end
        P.Print("監控中：" .. (#t > 0 and table.concat(t, "、") or "（沒有）"))
    elseif cmd == "short" then
        AM.db.short = not AM.db.short
        P.Print("顯示其他 30 秒以內的自身 buff：" .. (AM.db.short and "開" or "關"))
    elseif cmd == "debuff" then
        AM.db.debuffs = not AM.db.debuffs
        P.Print("目標 debuff 列：" .. (AM.db.debuffs and "開" or "關"))
    elseif cmd == "size" and tonumber(arg) then
        local v = math.max(12, math.min(80, tonumber(arg)))
        for _, key in ipairs(BAR_ORDER) do Layout(key).size = v end
        Scan()
        P.Print("四列的圖示大小都改成 " .. v .. "。")
    elseif cmd == "config" then
        AM:ShowConfig()
    elseif cmd == "reset" then
        ResetPositions()
        P.Print("位置已重設到頭像上方。")
    else
        SetLocked(not AM.db.locked)
        P.Print("指令：/dpa（解鎖／鎖定移動）　/dpa add 技能ID　/dpa del 技能ID　/dpa list　/dpa short　/dpa debuff　/dpa size 30　/dpa reset　/dpa config（設定視窗）")
    end
end
end -- BUFF 監控結束
