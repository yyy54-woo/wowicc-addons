-- SeqCast × DBM（可選，預設關閉：/sc dbm on）
-- 1. 把 DBM 的（特別）警告轉成 SeqCast 警示框，並依類型給出動作提示（打斷/移動/減傷...）
-- 2. 預警：DBM 計時條快結束時，若該技能有 SeqCast 警示規則，提前 N 秒提示
local ADDON, ns = ...
local Print = ns.Print
local A = ns.Alerts

local D = {}
ns.DBM = D

-- DBM 警告類型 → 動作提示
local HINT = {
    interrupt = "打斷！", interruptcount = "打斷！",
    dispel = "驅散！",
    defensive = "開減傷！",
    taunt = "嘲諷！",
    move = "移動！", keepmove = "持續移動！", stopmove = "停止移動！",
    gtfo = "離開地板！", dodge = "閃避！", dodgecount = "閃避！", dodgeloc = "閃避！",
    run = "快跑！", moveaway = "離開人群！", moveawaycount = "離開人群！", moveto = "移動到位置！",
    jump = "跳！", lookaway = "轉身！", reflect = "停止攻擊/反射！",
    soak = "去分攤！", soakcount = "去分攤！", soakpos = "去分攤！",
    switch = "換目標！", switchcount = "換目標！", adds = "小怪出現，換目標！", addscustom = "換目標！",
    targetchange = "換目標！",
    you = "在你身上！", youcount = "在你身上！", youpos = "在你身上！",
    close = "在你附近！",
    stack = "層數過高，換坦！",
}

local function IconTexture(icon, spellId)
    local id = tonumber(icon)
    if id then
        local _, _, tex = GetSpellInfo(id)
        return tex
    end
    if type(icon) == "string" and icon ~= "" then return icon end
    id = tonumber(spellId)
    if id then
        local _, _, tex = GetSpellInfo(id)
        return tex
    end
end

local function RuleFor(spellId, name)
    local id = tonumber(spellId)
    local rule = A.GetRule(id, name)
    if not rule and id then rule = A.GetRule(nil, (GetSpellInfo(id))) end
    return rule
end

------------------------------------------------------------
-- 警告
------------------------------------------------------------
local function OnAnnounce(event, text, icon, wtype, spellId, modId, special)
    local db = SeqCastDB
    if not db.dbm then return end
    if db.dbmSpecialOnly and not special then return end
    local rule = RuleFor(spellId)
    local hint = (rule and A.RuleText(rule)) or HINT[wtype or ""] or ""
    A.Show({
        name = text, texture = IconTexture(icon, spellId), caster = special and "|cffff2020DBM|r" or "DBM",
        message = hint, color = A.COLOR_RULE, priority = special and 2 or 1, linger = 3,
        sound = db.dbmSound,
    })
end

------------------------------------------------------------
-- 計時條預警
------------------------------------------------------------
local timers = {}

local function OnTimerStart(event, id, msg, timer, icon, ttype, spellId, colorId, modId, keep, fade, name)
    if not id or not timer then return end
    local rule = RuleFor(spellId, name)
    if not rule then
        timers[id] = nil
        return
    end
    timers[id] = {
        expire = GetTime() + timer, total = timer, msg = msg, spellId = spellId,
        texture = IconTexture(icon, spellId), hint = A.RuleText(rule), sound = rule.sound ~= false, warned = false,
    }
end

local function OnTimerStop(event, id)
    if id then timers[id] = nil end
end

local function OnTimerUpdate(event, id, elapsed, total)
    local t = id and timers[id]
    if t and elapsed and total then
        t.expire = GetTime() + (total - elapsed)
        t.total = total
        t.warned = false
    end
end

local function OnEncounterEnd()
    wipe(timers)
end

local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(self, elapsed)
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0
    local db = SeqCastDB
    local pre = db and db.dbm and db.dbmPrewarn or 0
    if pre <= 0 then return end
    local now = GetTime()
    for id, t in pairs(timers) do
        local remain = t.expire - now
        if remain < -1 then
            timers[id] = nil
        elseif not t.warned and remain <= pre then
            t.warned = true
            A.Show({
                name = t.msg, texture = t.texture, caster = format("DBM %.0f 秒後", math.max(remain, 0)),
                message = t.hint, color = A.COLOR_RULE, priority = 2, linger = 1,
                startTime = t.expire - pre, endTime = t.expire, sound = t.sound,
            })
        end
    end
end)

------------------------------------------------------------
-- 掛上 DBM
------------------------------------------------------------
local hooked = false
function D.Hook()
    if hooked then return true end
    if not (DBM and DBM.RegisterCallback) then return false end
    DBM:RegisterCallback("DBM_Announce", OnAnnounce)
    DBM:RegisterCallback("DBM_TimerStart", OnTimerStart)
    DBM:RegisterCallback("DBM_TimerStop", OnTimerStop)
    DBM:RegisterCallback("DBM_TimerUpdate", OnTimerUpdate)
    DBM:RegisterCallback("DBM_Kill", OnEncounterEnd)
    DBM:RegisterCallback("DBM_Wipe", OnEncounterEnd)
    hooked = true
    return true
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_LOGIN" or arg1 == "DBM-Core" then
        if D.Hook() then self:UnregisterAllEvents() end
    end
end)

local function OnOff(v, cur)
    v = (v or ""):lower()
    if v == "on" then return true elseif v == "off" then return false end
    return not cur
end

local function State(b) return b and "|cff00ff00開|r" or "|cffff0000關|r" end

function D.Command(s)
    local db = SeqCastDB
    local sub, rest = (s or ""):match("^(%S*)%s*(.-)$")
    sub = sub:lower()
    if sub == "on" or sub == "off" or sub == "" then
        db.dbm = OnOff(sub, db.dbm)
        if db.dbm and not D.Hook() then
            Print("找不到 DBM（或版本太舊沒有 RegisterCallback），DBM 聯動無法使用。")
        end
        Print("DBM 聯動：" .. State(db.dbm))
    elseif sub == "all" then
        db.dbmSpecialOnly = not OnOff(rest, not db.dbmSpecialOnly)
        Print("轉發一般 DBM 警告（關＝只轉發特別警告）：" .. State(not db.dbmSpecialOnly))
    elseif sub == "sound" then
        db.dbmSound = OnOff(rest, db.dbmSound)
        Print("DBM 警告時 SeqCast 也播放音效：" .. State(db.dbmSound))
    elseif sub == "prewarn" then
        local n = tonumber(rest)
        if n and n >= 0 and n <= 30 then
            db.dbmPrewarn = n
            Print(n > 0 and format("DBM 計時條預警：結束前 %d 秒（只限有 /sc alert 規則的技能）", n) or "DBM 計時條預警：關")
        else
            Print("用法：/sc dbm prewarn 3   （0 = 關閉）")
        end
    else
        Print("DBM 聯動：" .. State(db.dbm) .. "  一般警告：" .. State(not db.dbmSpecialOnly) ..
            "  音效：" .. State(db.dbmSound) .. "  預警：" .. (db.dbmPrewarn or 0) .. " 秒")
        Print("用法：/sc dbm on|off | all on|off | sound on|off | prewarn <秒>")
    end
end
