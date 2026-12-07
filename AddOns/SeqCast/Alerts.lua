-- SeqCast 怪物技能偵測：讀取戰鬥紀錄與目標/專注施法條，顯示警示框
-- 注意：暴雪不允許插件在戰鬥中替你自動施法，所以這裡只做「看得到、聽得到」的提示。
local ADDON, ns = ...
local Print = ns.Print
local band = bit.band
local GetTime = GetTime

local HOSTILE = COMBATLOG_OBJECT_REACTION_HOSTILE or 0x40
local CONTROL_PLAYER = COMBATLOG_OBJECT_CONTROL_PLAYER or 0x100

local A = {}
ns.Alerts = A

local UNITS = { "target", "focus", "mouseover", "boss1", "boss2", "boss3", "boss4" }
local EVENT_LABEL = {
    SPELL_CAST_START = "開始施法",
    SPELL_CAST_SUCCESS = "施放",
    SPELL_AURA_APPLIED = "上光環",
    SPELL_SUMMON = "召喚",
}

local COLOR_RULE = { 1, 0.5, 0 }
local COLOR_INT = { 0.2, 1, 0.2 }
local COLOR_NOINT = { 0.6, 0.6, 0.6 }

------------------------------------------------------------
-- 警示框
------------------------------------------------------------
local f = CreateFrame("Frame", "SeqCastAlertFrame", UIParent)
f:SetWidth(300)
f:SetHeight(54)
f:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
f:SetBackdropColor(0, 0, 0, 0.75)
f:SetFrameStrata("HIGH")
f:SetClampedToScreen(true)
f:SetMovable(true)
f:EnableMouse(false)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    SeqCastDB.pos = { p, rp, x, y }
end)
f:Hide()

local icon = f:CreateTexture(nil, "ARTWORK")
icon:SetWidth(44)
icon:SetHeight(44)
icon:SetPoint("LEFT", 5, 0)
icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

local timeText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
timeText:SetPoint("TOPRIGHT", -8, -7)

local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1)
title:SetPoint("RIGHT", f, "RIGHT", -40, 0)
title:SetJustifyH("LEFT")

local msg = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
msg:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
msg:SetPoint("RIGHT", f, "RIGHT", -8, 0)
msg:SetJustifyH("LEFT")

local bar = CreateFrame("StatusBar", nil, f)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, 0)
bar:SetPoint("RIGHT", f, "RIGHT", -8, 0)
bar:SetHeight(7)
bar:SetMinMaxValues(0, 1)
local barBg = bar:CreateTexture(nil, "BACKGROUND")
barBg:SetAllPoints()
barBg:SetTexture(0, 0, 0, 0.5)

local cur = {}
local unlocked = false

local function ShowAlert(info)
    -- 警示橫幅可以關（預設關）；測試、解鎖拖曳時照樣顯示
    if SeqCastDB.showAlertFrame ~= true and not info.force and not unlocked then return end
    -- 高優先（自訂規則）的警示不會被一般施法提示蓋掉
    if f:IsShown() and (cur.priority or 0) > info.priority and GetTime() < (cur.holdUntil or 0) then
        return
    end
    wipe(cur)
    for k, v in pairs(info) do cur[k] = v end
    icon:SetTexture(info.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    title:SetText((info.caster or "?") .. "：|cffffffff" .. (info.name or "?") .. "|r")
    msg:SetText(info.message or "")
    local c = info.color or COLOR_RULE
    msg:SetTextColor(c[1], c[2], c[3])
    bar:SetStatusBarColor(c[1], c[2], c[3])
    if info.startTime and info.endTime and info.endTime > info.startTime then
        bar:Show()
    else
        bar:Hide()
    end
    cur.holdUntil = math.max(info.endTime or 0, GetTime()) + (info.linger or 1.5)
    f:Show()
    if info.sound then
        PlaySoundFile("Sound\\Interface\\RaidWarning.wav")
    end
end

-- 施法結束/被打斷時收起提示
local function EndCast(guid, text)
    if not f:IsShown() or cur.guid ~= guid then return end
    local now = GetTime()
    cur.endTime = nil
    bar:Hide()
    if text then
        msg:SetText(text)
        msg:SetTextColor(1, 1, 1)
        cur.holdUntil = now + 0.8
    elseif cur.priority == 1 then
        cur.holdUntil = now + 0.2
    end
end

f:SetScript("OnUpdate", function(self)
    local now = GetTime()
    if cur.startTime and cur.endTime and cur.endTime > cur.startTime then
        local remain = cur.endTime - now
        if remain > 0 then
            local p = (now - cur.startTime) / (cur.endTime - cur.startTime)
            if cur.channel then p = 1 - p end
            bar:SetValue(p)
            timeText:SetFormattedText("%.1f", remain)
        else
            timeText:SetText("")
        end
    else
        timeText:SetText("")
    end
    if not unlocked and now > (cur.holdUntil or 0) then
        self:Hide()
    end
end)

------------------------------------------------------------
-- 規則與紀錄
------------------------------------------------------------
local function GetRule(spellId, spellName)
    local a = SeqCastDB.alerts
    local r = spellId and a[tostring(spellId)]
    -- 預設觸發規則的序列還沒建立：有用名稱設的舊規則就用舊的
    if r and r.def and r.seq and not SeqCastDB.seqs[r.seq] and spellName and a[spellName] then
        return a[spellName]
    end
    return r or (spellName and a[spellName])
end

-- 規則提示文字：有對應序列且已綁定按鍵 → 「按 R → 炎爆術」
local function RuleText(rule)
    if not rule then return "" end
    local msg = rule.msg or ""
    if rule.seq and rule.seq ~= "" then
        local key = ns.SeqKeyText(rule.seq)
        if key then return "按 " .. key .. " → " .. msg end
        return msg .. "  |cff888888(" .. rule.seq .. " 未綁定按鍵)|r"
    end
    return msg
end

------------------------------------------------------------
-- 觸發大圖示（類似 WeakAuras）：畫面中央顯示觸發技能＋該按的按鍵＋剩餘時間
------------------------------------------------------------
local procFrame = CreateFrame("Frame", "SeqCastProcFrame", UIParent)
procFrame:SetWidth(320)
procFrame:SetHeight(100)
procFrame:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
procFrame:SetFrameStrata("HIGH")
procFrame:SetClampedToScreen(true)
procFrame:SetMovable(true)
procFrame:EnableMouse(false)
procFrame:RegisterForDrag("LeftButton")
procFrame:SetScript("OnDragStart", procFrame.StartMoving)
procFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    SeqCastDB.procPos = { p, rp, x, y }
end)
procFrame:Hide()
local procBg = procFrame:CreateTexture(nil, "BACKGROUND")
procBg:SetAllPoints()
procBg:SetTexture(0, 0, 0, 0.4)
procBg:Hide()

local procs = {}
local slots = {}

local function GetSlot(i)
    if slots[i] then return slots[i] end
    local s = CreateFrame("Frame", nil, procFrame)
    s:SetWidth(64)
    s:SetHeight(64)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints()
    s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.cd:SetAllPoints()
    s.cd:SetReverse(true)
    s.glow = s:CreateTexture(nil, "OVERLAY")
    s.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    s.glow:SetBlendMode("ADD")
    s.glow:SetWidth(118)
    s.glow:SetHeight(118)
    s.glow:SetPoint("CENTER")
    s.glow:SetVertexColor(1, 0.8, 0.2)
    local top = CreateFrame("Frame", nil, s)
    top:SetAllPoints()
    top:SetFrameLevel(s.cd:GetFrameLevel() + 2)
    s.key = top:CreateFontString(nil, "OVERLAY")
    s.key:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 22, "THICKOUTLINE")
    s.key:SetPoint("BOTTOMRIGHT", -2, 3)
    s.key:SetTextColor(1, 1, 1)
    s.label = top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    s.label:SetPoint("TOP", s, "BOTTOM", 0, -4)
    slots[i] = s
    return s
end

local procUnlocked = false

-- 觸發對應的技能現在放得出來嗎？（冷卻中、不能用、沒目標 → 先不提示）
local function ProcCastable(p)
    if p.test or not p.rule.seq then return true end
    -- 預設觸發規則：這隻角色沒有那個序列（沒匯入那個技能／別的天賦）就不提示
    if p.rule.def and not SeqCastDB.seqs[p.rule.seq] then return false end
    local K = ns.Keys
    if not (K and K.SeqCanCast) or not SeqCastDB.seqs[p.rule.seq] then return true end
    return K.SeqCanCast(p.rule.seq)
end

local visibleN = 0
local function LayoutProcs()
    local shown = {}
    for _, p in ipairs(procs) do
        if ProcCastable(p) then shown[#shown + 1] = p end
    end
    local n = #shown
    visibleN = n
    for i, p in ipairs(shown) do
        local s = GetSlot(i)
        s:ClearAllPoints()
        s:SetPoint("CENTER", procFrame, "CENTER", (i - 1) * 84 - (n - 1) * 42, 10)
        s.icon:SetTexture(p.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local key = p.rule.seq and ns.SeqKeyText(p.rule.seq)
        s.key:SetText(key or "?")
        s.label:SetText(p.rule.msg or p.name)
        if p.duration and p.duration > 0 and p.expire then
            s.cd:SetCooldown(p.expire - p.duration, p.duration)
            s.cd:Show()
        else
            s.cd:Hide()
        end
        s:Show()
    end
    for i = n + 1, #slots do slots[i]:Hide() end
    local hasTest = false
    for _, p in ipairs(shown) do if p.test then hasTest = true end end
    if (n > 0 and SeqCastDB.procCenter == true) or procUnlocked or hasTest then procFrame:Show() else procFrame:Hide() end
    if ns.Keys and ns.Keys.SetActive then
        local active = {}
        for _, p in ipairs(shown) do
            if p.rule.seq then active[p.rule.seq] = true end
        end
        ns.Keys.SetActive(active)
    end
end

-- 冷卻轉好／目標改變時重新判斷觸發要不要顯示（每 0.25 秒）
local procTicker = CreateFrame("Frame")
local procAcc = 0
procTicker:SetScript("OnUpdate", function(self, elapsed)
    procAcc = procAcc + elapsed
    if procAcc < 0.25 then return end
    procAcc = 0
    if #procs > 0 then LayoutProcs() end
end)

local function RemoveProc(name)
    for i = #procs, 1, -1 do
        if procs[i].name == name then table.remove(procs, i) end
    end
    LayoutProcs()
end

local function AddProc(name, spellId, rule, isNew)
    local bname, _, bicon, count, _, duration, expire = UnitBuff("player", name)
    -- 需要疊層的觸發（例如漩渦武器 5 層）：層數不夠先不提示
    if rule.minStacks and (count or 0) < rule.minStacks then
        RemoveProc(name)
        return
    end
    local p
    for _, x in ipairs(procs) do
        if x.name == name then p = x end
    end
    if not p then
        p = { name = name }
        procs[#procs + 1] = p
        isNew = true
    end
    p.rule = rule
    p.icon = bicon or select(3, GetSpellInfo(spellId))
    p.duration = bname and duration or nil
    p.expire = bname and expire or nil
    LayoutProcs()
    if isNew and rule.sound ~= false then
        PlaySoundFile("Sound\\Interface\\RaidWarning.wav")
    end
end

-- 直接讀身上的 buff 對照觸發規則（不只靠戰鬥紀錄的「buff 出現」事件）：
--   戰鬥紀錄卡住、重載前就有的觸發、事件漏掉時，也能補上；buff 不見了就拿掉
local function ScanProcs()
    if not (SeqCastDB and SeqCastDB.alerts and SeqCastDB.seqs) then return end
    local seen = {}
    for i = 1, 40 do
        local name, _, _, _, _, _, _, caster, _, _, id = UnitBuff("player", i)
        if not name then break end
        if not caster or caster == "player" then
            local rule = GetRule(id, name)
            if rule and rule.def and rule.seq and not SeqCastDB.seqs[rule.seq] then rule = nil end
            if rule then
                seen[name] = true
                AddProc(name, id, rule, false)
            end
        end
    end
    local changed = false
    for i = #procs, 1, -1 do
        local p = procs[i]
        if not p.test and not seen[p.name] then
            table.remove(procs, i)
            changed = true
        end
    end
    if changed then LayoutProcs() end
end

local pulse = 0
procFrame:SetScript("OnUpdate", function(self, elapsed)
    pulse = pulse + elapsed
    local a = 0.55 + 0.45 * math.sin(pulse * 6)
    for i = 1, visibleN do slots[i].glow:SetAlpha(a) end
    local now = GetTime()
    local changed = false
    for i = #procs, 1, -1 do
        local p = procs[i]
        if p.expire and p.expire > 0 and now > p.expire + 0.2 then
            table.remove(procs, i)
            changed = true
        end
    end
    if changed then LayoutProcs() end
end)

local function LogSpell(spellId, spellName, caster, event)
    local log = SeqCastDB.log
    local key = tostring(spellId or spellName)
    local e = log[key]
    if not e then
        e = { id = spellId, name = spellName, count = 0 }
        log[key] = e
    end
    e.count = e.count + 1
    e.caster = caster
    e.event = event
    e.last = time()
end

local function PruneLog()
    local list = {}
    for k, e in pairs(SeqCastDB.log) do list[#list + 1] = { k = k, t = e.last or 0 } end
    if #list <= 400 then return end
    table.sort(list, function(a, b) return a.t > b.t end)
    for i = 401, #list do SeqCastDB.log[list[i].k] = nil end
end

local function FindUnit(guid)
    for _, u in ipairs(UNITS) do
        if UnitGUID(u) == guid then return u end
    end
end

------------------------------------------------------------
-- 戰鬥紀錄：所有敵方怪物的技能
------------------------------------------------------------
local recentStart = {}
local playerGUID

local function OnCombatLog(timestamp, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName)
    -- 你施放成功：記下「上次施放的目標」（大地之盾、聖光信標…）
    if event == "SPELL_CAST_SUCCESS" and srcGUID == playerGUID and dstName then
        ns.OnPlayerCast(spellName, dstName)
    end
    if event == "SPELL_INTERRUPT" then
        EndCast(dstGUID, "已打斷！")
        return
    end
    -- 自己身上的觸發（焦炎之痕、冰霜之指...）：有規則才提示，不寫入紀錄
    if srcGUID == playerGUID and dstGUID == playerGUID then
        if event == "SPELL_AURA_APPLIED" or event == "SPELL_AURA_REFRESH" or event == "SPELL_AURA_APPLIED_DOSE" then
            local rule = GetRule(spellId, spellName)
            if rule and rule.def and rule.seq and not SeqCastDB.seqs[rule.seq] then rule = nil end
            if rule then AddProc(spellName, spellId, rule, event == "SPELL_AURA_APPLIED") end
        elseif event == "SPELL_AURA_REMOVED" then
            RemoveProc(spellName)
        end
        return
    end
    if not EVENT_LABEL[event] then return end
    srcFlags = srcFlags or 0
    if band(srcFlags, HOSTILE) == 0 or band(srcFlags, CONTROL_PLAYER) ~= 0 then return end

    LogSpell(spellId, spellName, srcName, event)

    local rule = GetRule(spellId, spellName)
    if not rule then return end

    local now = GetTime()
    local key = (srcGUID or "") .. ":" .. tostring(spellId)
    local _, _, tex, _, _, _, castTime = GetSpellInfo(spellId)
    local info = {
        name = spellName, texture = tex, caster = srcName, guid = srcGUID,
        message = RuleText(rule), color = COLOR_RULE, priority = 2, sound = rule.sound ~= false,
    }

    if event == "SPELL_CAST_START" then
        recentStart[key] = now
        local unit = FindUnit(srcGUID)
        local st, et
        if unit then
            local n, _, _, utex, s, e = UnitCastingInfo(unit)
            if n then st, et, info.texture = s / 1000, e / 1000, utex end
        end
        if not st and castTime and castTime > 0 then
            st, et = now, now + castTime / 1000
        end
        info.startTime, info.endTime = st, et
    elseif event == "SPELL_CAST_SUCCESS" then
        -- 有讀條的技能 START 時已經提示過了
        if recentStart[key] and now - recentStart[key] < 15 then
            recentStart[key] = nil
            return
        end
        local unit = FindUnit(srcGUID)
        if unit then
            local n, _, _, utex, s, e = UnitChannelInfo(unit)
            if n then
                info.startTime, info.endTime, info.texture, info.channel = s / 1000, e / 1000, utex, true
            end
        end
    elseif event == "SPELL_AURA_APPLIED" then
        -- 只在怪物把光環/減益放到「你」身上時提示
        if dstGUID ~= playerGUID then return end
        info.caster = (srcName or "?") .. " → 你"
    else
        return
    end
    ShowAlert(info)
end

------------------------------------------------------------
-- 目標 / 專注 的施法條（判斷可否打斷）
------------------------------------------------------------
local UNIT_LABEL = { target = "[目標] ", focus = "[專注] " }

local function UnitCast(unit, channel)
    if unit == "target" and not SeqCastDB.showTargetCasts then return end
    if unit == "focus" and not SeqCastDB.showFocusCasts then return end
    if unit == "focus" and UnitIsUnit("focus", "target") and SeqCastDB.showTargetCasts then return end
    if not UnitCanAttack("player", unit) then return end

    local name, tex, st, et, notInt, _
    if channel then
        name, _, _, tex, st, et, _, notInt = UnitChannelInfo(unit)
    else
        name, _, _, tex, st, et, _, _, notInt = UnitCastingInfo(unit)
    end
    if not name then return end

    local kickKey = ns.SeqKeyText(ns.GetInterruptSeq())
    ShowAlert({
        name = name, texture = tex, caster = UNIT_LABEL[unit] .. (UnitName(unit) or "?"),
        guid = UnitGUID(unit), startTime = st / 1000, endTime = et / 1000, channel = channel,
        message = notInt and "無法打斷" or ("可以打斷！" .. (kickKey and ("  按 " .. kickKey) or "")),
        color = notInt and COLOR_NOINT or COLOR_INT,
        priority = 1, linger = 0.3,
        sound = (not notInt) and SeqCastDB.interruptSound,
    })
end

local function UnitCastUpdate(unit, channel)
    local guid = UnitGUID(unit)
    if not f:IsShown() or cur.guid ~= guid then return end
    local name, st, et, _
    if channel then
        name, _, _, _, st, et = UnitChannelInfo(unit)
    else
        name, _, _, _, st, et = UnitCastingInfo(unit)
    end
    if name then
        cur.startTime, cur.endTime = st / 1000, et / 1000
        cur.holdUntil = math.max(cur.holdUntil or 0, cur.endTime + (cur.priority == 2 and 1.5 or 0.3))
    end
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
ev:RegisterEvent("UNIT_SPELLCAST_START")
ev:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
ev:RegisterEvent("UNIT_SPELLCAST_DELAYED")
ev:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
ev:RegisterEvent("UNIT_SPELLCAST_STOP")
ev:RegisterEvent("UNIT_SPELLCAST_FAILED")
ev:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
ev:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
ev:RegisterEvent("UNIT_AURA")
ev:SetScript("OnEvent", function(self, event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        OnCombatLog(...)
        return
    elseif event == "UNIT_AURA" then
        if ... == "player" then ScanProcs() end
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        playerGUID = UnitGUID("player")
        wipe(recentStart)
        wipe(procs)
        LayoutProcs()
        ScanProcs()
        return
    end
    local unit = ...
    if unit ~= "target" and unit ~= "focus" then return end
    if event == "UNIT_SPELLCAST_START" then
        UnitCast(unit, false)
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        UnitCast(unit, true)
    elseif event == "UNIT_SPELLCAST_DELAYED" then
        UnitCastUpdate(unit, false)
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        UnitCastUpdate(unit, true)
    else
        EndCast(UnitGUID(unit))
    end
end)

------------------------------------------------------------
-- 對外介面
------------------------------------------------------------
A.Show = ShowAlert
A.GetRule = GetRule
A.RuleText = RuleText
A.COLOR_RULE = COLOR_RULE

function A.ApplyScale()
    f:SetScale(SeqCastDB.scale or 1)
    procFrame:SetScale(SeqCastDB.scale or 1)
end

function A.Init()
    SeqCastDB.locked = true
    local p = SeqCastDB.pos
    if p then
        f:ClearAllPoints()
        f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
    local pp = SeqCastDB.procPos
    if pp then
        procFrame:ClearAllPoints()
        procFrame:SetPoint(pp[1], UIParent, pp[2], pp[3], pp[4])
    end
    A.ApplyScale()
    PruneLog()
end

local TEST_PROC = "SeqCast 測試觸發"

function A.Test()
    local now = GetTime()
    ShowAlert({
        name = "寒冰箭", texture = "Interface\\Icons\\Spell_Frost_FrostBolt02", caster = "測試怪物",
        message = "這是測試警示：打斷它！", color = COLOR_RULE, priority = 3, force = true,
        startTime = now, endTime = now + 2.5, sound = true,
    })
    -- 觸發大圖示測試：用第一條有對應序列的規則，沒有就用假的
    local rule
    for _, r in pairs(SeqCastDB.alerts) do
        if r.seq then rule = r break end
    end
    RemoveProc(TEST_PROC .. "2")
    procs[#procs + 1] = {
        name = TEST_PROC .. "2", rule = rule or { msg = "炎爆術" }, test = true,
        icon = "Interface\\Icons\\Ability_Mage_HotStreak", duration = 4, expire = now + 4,
    }
    LayoutProcs()
end

function A.SetLocked(locked)
    unlocked = not locked
    procUnlocked = unlocked
    SeqCastDB.locked = locked
    f:EnableMouse(unlocked)
    procFrame:EnableMouse(unlocked)
    if unlocked then
        procBg:Show()
        A.Test()
        cur.holdUntil = GetTime() + 3600
        RemoveProc(TEST_PROC)
        procs[#procs + 1] = { name = TEST_PROC, rule = { msg = "拖曳我" }, icon = "Interface\\Icons\\Spell_Fire_Fireball02", test = true }
        LayoutProcs()
        Print("警示框與觸發圖示已解鎖，用滑鼠拖曳，完成後輸入 /sc lock")
    else
        procBg:Hide()
        cur.holdUntil = 0
        RemoveProc(TEST_PROC)
        Print("已鎖定。")
    end
end

local function ParseKeyAndRest(s)
    local key, rest = s:match('^"([^"]+)"%s*(.*)$')
    if not key then key, rest = s:match("^(%S+)%s*(.*)$") end
    return key, rest or ""
end

local function KeyLabel(key)
    local id = tonumber(key)
    if id then
        local name = GetSpellInfo(id)
        return (GetSpellLink(id) or name or "?") .. " (ID " .. id .. ")"
    end
    return key
end

function A.Command(s)
    local sub, rest = (s or ""):match("^(%S*)%s*(.-)$")
    sub = sub:lower()
    local alerts = SeqCastDB.alerts
    if sub == "add" then
        local key, text = ParseKeyAndRest(rest)
        if not key then
            Print("用法：/sc alert add <技能名稱或ID> <提示文字>")
            return
        end
        if text == "" then text = "注意！" end
        alerts[key] = { msg = text, sound = true }
        Print("已新增警示：" .. KeyLabel(key) .. " → " .. text)
    elseif sub == "del" or sub == "remove" then
        local key = ParseKeyAndRest(rest)
        if key and alerts[key] then
            alerts[key] = nil
            Print("已刪除警示：" .. KeyLabel(key))
        else
            Print("找不到警示：" .. tostring(key))
        end
    elseif sub == "mute" then
        local key = ParseKeyAndRest(rest)
        local r = key and alerts[key]
        if r then
            r.sound = (r.sound == false)
            Print(KeyLabel(key) .. " 音效：" .. (r.sound and "開" or "關"))
        else
            Print("找不到警示：" .. tostring(key))
        end
    elseif sub == "list" or sub == "" then
        local any = false
        for key, r in pairs(alerts) do
            any = true
            Print(KeyLabel(key) .. " → " .. (r.msg or "") .. (r.sound == false and "（靜音）" or ""))
        end
        if not any then Print("還沒有警示。範例：/sc alert add 寒冰箭 打斷！") end
    else
        Print("用法：/sc alert add|del|mute|list")
    end
end

function A.PrintLog(filter)
    filter = (filter or ""):lower()
    local list = {}
    for _, e in pairs(SeqCastDB.log) do
        local hay = ((e.name or "") .. " " .. (e.caster or "")):lower()
        if filter == "" or hay:find(filter, 1, true) then
            list[#list + 1] = e
        end
    end
    if #list == 0 then
        Print("沒有紀錄。和怪物戰鬥後再試一次。")
        return
    end
    table.sort(list, function(a, b) return (a.last or 0) > (b.last or 0) end)
    Print(format("最近的怪物技能（共 %d 筆，顯示 20 筆）：", #list))
    for i = 1, math.min(20, #list) do
        local e = list[i]
        local link = e.id and GetSpellLink(e.id) or e.name or "?"
        local mark = GetRule(e.id, e.name) and " |cffff8000[已設警示]|r" or ""
        Print(format("%s  ID:%s  %s  %s x%d%s", link, tostring(e.id or "?"), e.caster or "?",
            EVENT_LABEL[e.event] or "", e.count or 0, mark))
    end
end
