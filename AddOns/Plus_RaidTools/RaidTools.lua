------------------------------------------------------------
-- 團隊助手（/rtool）：六個分頁＋團隊冷卻監控框
--   就位／倒數：發起就位確認、看誰沒按、公布結果；開怪倒數（秒數可改，可交給 DBM 倒數）
--   BUFF 檢查：牧師三連、德魯伊爪子、法師智力、聖騎士王者／力量／智慧
--     力量只看物理職業（戰士、盜賊、死騎、獵人、懲戒／防護騎、增強薩、野德），智慧只看法系和補師
--     團裡沒有那個職業（給不了）的 BUFF 預設不檢查
--   主副天賦：觀察每個人兩套天賦，主天賦（MS）＝目前用的那套，副天賦（OS）＝另一套
--     可以手動改、改回偵測結果；新進來的人自動偵測（不會動到已經調好的人）
--     廣播調整過的人（英文／中文），例如「MS changes: A>Tank DK / C>Heal SM / end」
--     鎖定後名單完全不變（不偵測、不能改），再按一次解除
--   拍賣 roll：物品丟上去開 roll（主／副天賦），最後 5 秒倒數，截止公布最高分（只算 /roll 1-100）
--   團隊冷卻監控：團裡每個人的團隊技能（嗜血、戰復、禮頌、誤導…），冷卻中變暗跑進度條
--   冷卻技能：每個職業要監控哪些技能（開關、改秒數、自己加）
--   團隊標記：一鍵標坦克、指定主坦、名單上直接點標記
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("raidtools", "團隊助手",
    "就位確認、開怪倒數、BUFF 檢查、主副天賦、團隊冷卻監控、拍賣 roll。", {
        defaults = { pull = 10, dbmPull = true, lang = "en", onlyProvided = true, locked = false, cdShow = true,
            rollTime = 20, extendSec = 10, autoLoot = true, lootQuality = 4, lootKind = "roll", dkpMax = 100,
            announceTanks = false, setMainTank = true },
    })

-- 職業：廣播用的簡寫、三系名稱、每一系預設角色、是不是物理（吃力量祝福）、手動調整的選項
local CLS = {
    WARRIOR = { en = "War", zh = "戰士", trees = { "武器", "狂怒", "防護" }, role = { "dps", "dps", "tank" }, phys = { true, true, true },
        opts = { { "dps", 1 }, { "dps", 2 }, { "tank", 3 } } },
    PALADIN = { en = "Pal", zh = "聖騎", trees = { "神聖", "防護", "懲戒" }, role = { "heal", "tank", "dps" }, phys = { false, true, true },
        opts = { { "heal", 1 }, { "tank", 2 }, { "dps", 3 } } },
    HUNTER = { en = "Hunt", zh = "獵人", trees = { "野獸控制", "射擊", "生存" }, role = { "dps", "dps", "dps" }, phys = { true, true, true },
        opts = { { "dps", 1 }, { "dps", 2 }, { "dps", 3 } } },
    ROGUE = { en = "Rog", zh = "盜賊", trees = { "刺殺", "戰鬥", "敏銳" }, role = { "dps", "dps", "dps" }, phys = { true, true, true },
        opts = { { "dps", 1 }, { "dps", 2 }, { "dps", 3 } } },
    PRIEST = { en = "Pri", zh = "牧師", trees = { "戒律", "神聖", "暗影" }, role = { "heal", "heal", "dps" }, phys = { false, false, false },
        opts = { { "heal", 1 }, { "heal", 2 }, { "dps", 3 } } },
    DEATHKNIGHT = { en = "DK", zh = "死騎", trees = { "血魄", "冰霜", "穢邪" }, role = { "dps", "dps", "dps" }, phys = { true, true, true },
        opts = { { "tank", 1 }, { "dps", 1 }, { "tank", 2 }, { "dps", 2 }, { "tank", 3 }, { "dps", 3 } } },
    SHAMAN = { en = "SM", zh = "薩滿", trees = { "元素", "增強", "恢復" }, role = { "dps", "dps", "heal" }, phys = { false, true, false },
        opts = { { "dps", 1 }, { "dps", 2 }, { "heal", 3 } } },
    MAGE = { en = "Mage", zh = "法師", trees = { "秘法", "火焰", "冰霜" }, role = { "dps", "dps", "dps" }, phys = { false, false, false },
        opts = { { "dps", 1 }, { "dps", 2 }, { "dps", 3 } } },
    WARLOCK = { en = "Lock", zh = "術士", trees = { "痛苦", "惡魔學識", "毀滅" }, role = { "dps", "dps", "dps" }, phys = { false, false, false },
        opts = { { "dps", 1 }, { "dps", 2 }, { "dps", 3 } } },
    DRUID = { en = "Dru", zh = "德魯伊", trees = { "平衡", "野性戰鬥", "恢復" }, role = { "dps", "dps", "heal" }, phys = { false, true, false },
        opts = { { "dps", 1 }, { "tank", 2 }, { "dps", 2 }, { "heal", 3 } } },
}
local ROLE = { tank = { en = "Tank", zh = "坦克", order = 1 }, heal = { en = "Heal", zh = "治療", order = 2 }, dps = { en = "DPS", zh = "輸出", order = 3 } }
local CLASS_ORDER = { "WARRIOR", "DEATHKNIGHT", "PALADIN", "DRUID", "PRIEST", "SHAMAN", "ROGUE", "HUNTER", "MAGE", "WARLOCK" }

-- BUFF：同類的法術編號（團體版、鼓、互相不疊加的都算有）；need：all＝每個人、mana＝用法力的、phys＝物理、caster＝法系／補師
local BUFFS = {
    { key = "fort", en = "Fort", zh = "耐力", from = "PRIEST", need = "all", ids = { 1243, 21562, 69377 } },
    { key = "spirit", en = "Spirit", zh = "精神", from = "PRIEST", need = "mana", ids = { 14752, 27681, 54424 } },
    { key = "shadow", en = "Shadow", zh = "暗抗", from = "PRIEST", need = "all", ids = { 976, 27683 } },
    { key = "wild", en = "Wild", zh = "爪子", from = "DRUID", need = "all", ids = { 1126, 21849, 69381 } },
    { key = "int", en = "Int", zh = "智力", from = "MAGE", need = "mana", ids = { 1459, 23028, 61024, 61316, 54424 } },
    { key = "kings", en = "Kings", zh = "王者", from = "PALADIN", need = "all", ids = { 20217, 25898, 69378 } },
    { key = "might", en = "Might", zh = "力量", from = "PALADIN", need = "phys", ids = { 19740, 25782, 6673 } },
    { key = "wisdom", en = "Wisdom", zh = "智慧", from = "PALADIN", need = "caster", ids = { 19742, 25894, 5677 } },
}
local FROST_PRESENCE, BEAR_FORM, DIRE_BEAR_FORM = 48263, 5487, 9634

local function L(en, zh) return (M.db.lang == "zh") and zh or en end

local function ClassColor(cls)
    local c = RAID_CLASS_COLORS[cls]
    return c and format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or "|cffffffff"
end

------------------------------------------------------------
-- 隊伍成員
------------------------------------------------------------
M.members, M.byName = {}, {}
function M:ScanMembers()
    local out = {}
    local n = GetNumRaidMembers()
    if n > 0 then
        for i = 1, n do
            local name, _, sub, _, _, cls, _, online, dead = GetRaidRosterInfo(i)
            if name and cls then out[#out + 1] = { unit = "raid" .. i, name = name, class = cls, online = online, dead = dead, sub = sub } end
        end
    else
        local _, cls = UnitClass("player")
        out[1] = { unit = "player", name = UnitName("player"), class = cls, online = true }
        for i = 1, GetNumPartyMembers() do
            local u = "party" .. i
            local name = UnitName(u)
            if name then
                local _, c = UnitClass(u)
                out[#out + 1] = { unit = u, name = name, class = c, online = UnitIsConnected(u) }
            end
        end
    end
    local rank = {}
    for i, c in ipairs(CLASS_ORDER) do rank[c] = i end
    table.sort(out, function(a, b)
        if a.class ~= b.class then return (rank[a.class] or 99) < (rank[b.class] or 99) end
        return a.name < b.name
    end)
    self.members = out
    wipe(self.byName)
    for _, m in ipairs(out) do self.byName[m.name] = m end
end

-- 有勾的小隊：key＝"cdGroups"（冷卻監控）或 "buffGroups"（BUFF 檢查），兩個分開設定
--   小隊模式（不是團隊）沒有小隊編號，算第 1 隊
function M:Counted(m, key)
    return self.db[key or "cdGroups"][m.sub or 1] ~= false
end
function M:CheckedMembers(key)
    local out = {}
    for _, m in ipairs(self.members) do if self:Counted(m, key) then out[#out + 1] = m end end
    return out
end

------------------------------------------------------------
-- 廣播
------------------------------------------------------------
local function Channel(warn)
    if GetNumRaidMembers() > 0 then
        if warn and (IsRaidLeader() or IsRaidOfficer()) then return "RAID_WARNING" end
        return "RAID"
    elseif GetNumPartyMembers() > 0 then
        return "PARTY"
    end
end
local function Say(msg, warn)
    local ch = Channel(warn)
    if ch then SendChatMessage(msg, ch) else P.Print(msg) end
end
M.Say = Say
-- 切在 UTF-8 字的邊界
local function Cut(s, n)
    if #s <= n then return s end
    s = s:sub(1, n)
    return (s:gsub("[\192-\255][\128-\191]*$", "")) .. "..."
end
-- 好幾項用「 / 」串成一句；太長（一句最多 255 位元組）就分好幾句送，每句都加上開頭
local MAX_LINE = 240
local function SayList(head, items, tail, warn)
    local line, any = head, false
    for _, it in ipairs(items) do
        it = Cut(it, MAX_LINE - #head - 4)
        local piece = (any and " / " or "") .. it
        if any and #line + #piece > MAX_LINE then
            Say(line, warn)
            line, piece = head, it
        end
        line, any = line .. piece, true
    end
    if tail then
        local piece = (any and " / " or "") .. tail
        if #line + #piece > MAX_LINE then
            Say(line, warn)
            line = head .. tail
        else
            line = line .. piece
        end
    end
    Say(line, warn)
end
M.SayList = SayList

------------------------------------------------------------
-- 就位確認
------------------------------------------------------------
local rc = { active = false, result = {} }
M.rc = rc
function M:ReadyCheck()
    if GetNumRaidMembers() == 0 and GetNumPartyMembers() == 0 then P.Print("不在隊伍裡，不能就位確認。") return end
    local can = (GetNumRaidMembers() > 0) and (IsRaidLeader() or IsRaidOfficer()) or (GetNumRaidMembers() == 0 and IsPartyLeader())
    if not can then P.Print("要隊長或助理才能發起就位確認。") return end
    DoReadyCheck()
end
local function RcStart(initiator)
    rc.active = true
    wipe(rc.result)
    for _, m in ipairs(M.members) do rc.result[m.name] = m.online and "waiting" or "offline" end
    if initiator and rc.result[initiator] then rc.result[initiator] = "ready" end
end
local function RcFinish()
    rc.active = false
    for name, s in pairs(rc.result) do
        if s == "waiting" then rc.result[name] = "afk" end
    end
end
function M:AnnounceReady()
    if not next(rc.result) then P.Print("還沒有就位確認的結果。") return end
    local notReady, afk = {}, {}
    for _, m in ipairs(self.members) do
        local s = rc.result[m.name]
        if s == "notready" then notReady[#notReady + 1] = m.name
        elseif s == "afk" or s == "waiting" or s == "offline" then afk[#afk + 1] = m.name end
    end
    if #notReady == 0 and #afk == 0 then Say(L("Everyone is ready!", "全員就位！")) return end
    local items = {}
    if #notReady > 0 then items[#items + 1] = L("Not ready: ", "未就位: ") .. table.concat(notReady, ", ") end
    if #afk > 0 then items[#items + 1] = L("No response: ", "沒回應: ") .. table.concat(afk, ", ") end
    SayList(L("Ready check - ", "就位確認 - "), items)
end

------------------------------------------------------------
-- 開怪倒數
------------------------------------------------------------
local pull = CreateFrame("Frame")
pull:Hide()
M.pullFrame = pull
local function UseDBM() return M.db.dbmPull and SlashCmdList and SlashCmdList.DEADLYBOSSMODS ~= nil end
function M:Pull(sec)
    sec = math.floor(tonumber(sec) or self.db.pull or 10)
    if sec < 3 then sec = 3 elseif sec > 60 then sec = 60 end
    self.db.pull = sec
    pull.left, pull.last, pull.dbm = sec, sec, UseDBM()
    if pull.dbm then
        -- DBM 自己會在團隊警告倒數，大家畫面上也有計時條
        pcall(SlashCmdList.DEADLYBOSSMODS, "pull " .. sec)
    else
        Say(L("Pull in " .. sec .. " sec", "開怪倒數 " .. sec .. " 秒"), true)
    end
    pull:Show()
    if self.Refresh then self:Refresh() end
end
function M:CancelPull()
    if not pull:IsShown() then return end
    pull:Hide()
    if pull.dbm then pcall(SlashCmdList.DEADLYBOSSMODS, "pull 0") end
    Say(L("Pull canceled", "取消開怪"), true)
    if self.Refresh then self:Refresh() end
end
pull:SetScript("OnUpdate", function(self, el)
    self.left = self.left - el
    local s = math.ceil(self.left)
    if s >= self.last then return end
    self.last = s
    if not self.dbm then
        if s <= 0 then Say(L(">> PULL <<", ">> 開怪 <<"), true)
        elseif s <= 5 or s == 10 then Say(tostring(s), true) end
    end
    if s <= 0 then self:Hide() end
    if M.Refresh then M:Refresh() end
end)

------------------------------------------------------------
-- 主副天賦
------------------------------------------------------------
local function Roster() return M.db.roster end
local function Entry(name, cls)
    local r = Roster()
    r[name] = r[name] or { class = cls }
    r[name].class = cls or r[name].class
    return r[name]
end
M.Entry = Entry

local function HasAura(unit, id)
    local n = GetSpellInfo(id)
    return n and UnitBuff(unit, n) ~= nil
end
-- 點數最多的那一系；一點都沒有回傳 nil
local function TreeOf(inspect, group)
    local best, bestPts, total = nil, -1, 0
    for t = 1, 3 do
        local pts = select(3, GetTalentTabInfo(t, inspect, false, group)) or 0
        total = total + pts
        if pts > bestPts then best, bestPts = t, pts end
    end
    if total == 0 then return nil end
    return best
end
-- 死騎、野德：看身上的姿態（冰霜領域／熊形態）分坦克或輸出；副天賦看不到姿態，回傳 nil
local function GuessRole(cls, tree, unit)
    local c = CLS[cls]
    if not c then return "dps" end
    if cls == "DEATHKNIGHT" or (cls == "DRUID" and tree == 2) then
        if not unit then return nil end
        if cls == "DEATHKNIGHT" then return HasAura(unit, FROST_PRESENCE) and "tank" or "dps" end
        return (HasAura(unit, BEAR_FORM) or HasAura(unit, DIRE_BEAR_FORM)) and "tank" or "dps"
    end
    return c.role[tree] or "dps"
end
M.GuessRole = GuessRole

-- 讀到天賦了：記下偵測結果；沒手動改過的就照偵測結果
function M:StoreTalents(name, cls, unit, inspect)
    local active = GetActiveTalentGroup(inspect) or 1
    local msTree = TreeOf(inspect, active)
    if not msTree then return false end
    local e = Entry(name, cls)
    local msRole = GuessRole(cls, msTree, unit) or "dps"
    e.auto = { ms = { msRole, msTree }, os = false }
    if (GetNumTalentGroups(inspect) or 1) > 1 then
        local osTree = TreeOf(inspect, (active == 1) and 2 or 1)
        if osTree then
            -- 副天賦是死騎／野德：猜跟主天賦相反（坦／輸出雙天賦最常見）
            local r = GuessRole(cls, osTree, nil) or ((msRole == "tank") and "dps" or "tank")
            e.auto.os = { r, osTree }
        end
    end
    if not e.manualMs then e.ms = e.auto.ms end
    if not e.manualOs then e.os = e.auto.os end
    e.detected = true
    return true
end

-- 觀察佇列：一次一個人，要在 28 碼內；太遠的留在佇列，之後再試
local queue, pending = {}, nil
M.queue = queue
local insp = CreateFrame("Frame")
insp:Hide()
M.inspFrame = insp
local INSPECT_GAP, INSPECT_WAIT = 1.5, 4
function M:Queue(name)
    for _, n in ipairs(queue) do if n == name then return end end
    queue[#queue + 1] = name
    insp:Show()
end
function M:InspectNext()
    if self.db.locked then return end
    if InspectFrame and InspectFrame:IsShown() then return end   -- 玩家自己在觀察別人：不要搶
    local i = 1
    while i <= #queue do
        local name = queue[i]
        local m = self.byName[name]
        if not m then
            table.remove(queue, i)
        elseif UnitIsUnit(m.unit, "player") then
            table.remove(queue, i)
            self:StoreTalents(name, m.class, "player", false)
        elseif m.online and UnitIsVisible(m.unit) and CanInspect(m.unit) and CheckInteractDistance(m.unit, 1) then
            table.remove(queue, i)
            pending = { name = name, class = m.class, unit = m.unit, at = GetTime() }
            NotifyInspect(m.unit)
            return
        else
            i = i + 1
        end
    end
end
insp:SetScript("OnUpdate", function(self, el)
    if pending then
        if GetTime() - pending.at > INSPECT_WAIT then
            M:Queue(pending.name)   -- 沒回應：排到後面再試
            pending = nil
        end
        return
    end
    if #queue == 0 then self:Hide() return end
    self.t = (self.t or 0) + el
    if self.t < INSPECT_GAP then return end
    self.t = 0
    M:InspectNext()
    if M.Refresh then M:Refresh() end
end)
function M:OnInspectReady()
    if not pending then return end
    local p = pending
    pending = nil
    if UnitName(p.unit) ~= p.name then M:Queue(p.name) return end
    if not self:StoreTalents(p.name, p.class, p.unit, true) then M:Queue(p.name) end
    if ClearInspectPlayer and not (InspectFrame and InspectFrame:IsShown()) then ClearInspectPlayer() end
    if self.Refresh then self:Refresh() end
end
function M:Pending() return pending end

-- 偵測新玩家：只排還沒偵測到的人，已經調好的不動
function M:DetectNew()
    if self.db.locked then P.Print("已鎖定：先按「解除鎖定」。") return end
    self:ScanMembers()
    local n = 0
    for _, m in ipairs(self.members) do
        local e = Roster()[m.name]
        if not (e and e.detected) then self:Queue(m.name) n = n + 1 end
    end
    return n
end
-- 全部重設：清掉所有偵測結果和手動調整，重新偵測每一個人
function M:ResetAll()
    if self.db.locked then P.Print("已鎖定：先按「解除鎖定」。") return end
    wipe(Roster())
    wipe(self.db.changed)
    wipe(queue)
    pending = nil
    self:ScanMembers()
    for _, m in ipairs(self.members) do self:Queue(m.name) end
    if self.Refresh then self:Refresh() end
end
-- 手動調整：which＝"ms"／"os"；val＝{ 角色, 第幾系 }、false（沒有副天賦）或 "auto"（改回偵測結果）
function M:SetSpec(name, which, val)
    if self.db.locked then P.Print("已鎖定：先按「解除鎖定」才能改。") return end
    local m = self.byName[name]
    local e = Entry(name, m and m.class)
    local flag = (which == "ms") and "manualMs" or "manualOs"
    if val == "auto" then
        e[which] = e.auto and e.auto[which]
        e[flag] = nil
    else
        e[which] = val
        e[flag] = true
    end
    local c = self.db.changed[name] or {}
    c[which] = true
    self.db.changed[name] = c
    if M.CD then M.CD:Layout() end   -- 天賦技能（法力之潮…）看主天賦
    if self.Refresh then self:Refresh() end
end
function M:SetLocked(v)
    self.db.locked = v and true or false
    if v then wipe(queue) pending = nil end
    if not v then self:DetectNew() end
    if self.Refresh then self:Refresh() end
end

-- 「Tank DK」／「坦克 死騎」
local function SpecText(spec, cls)
    if not spec then return L("none", "無") end
    local r, c = ROLE[spec[1]], CLS[cls]
    return (r and L(r.en, r.zh) or "?") .. " " .. (c and L(c.en, c.zh) or "?")
end
-- 介面上：「坦克-死騎（血魄）」
local function SpecLabel(spec, cls)
    if spec == false then return "|cff888888沒有|r" end
    if not spec then return "|cff888888未偵測|r" end
    local r, c = ROLE[spec[1]], CLS[cls]
    local col = (spec[1] == "tank") and "|cff66b3ff" or (spec[1] == "heal") and "|cff66ff66" or "|cffff8080"
    return col .. (r and r.zh or "?") .. "|r-" .. (c and c.zh or "?") .. "（" .. (c and c.trees[spec[2]] or "?") .. "）"
end
M.SpecText, M.SpecLabel = SpecText, SpecLabel

function M:BroadcastChanges()
    local items = {}
    for _, m in ipairs(self.members) do
        local c = self.db.changed[m.name]
        local e = Roster()[m.name]
        if c and e then
            local s = m.name .. ">" .. SpecText(e.ms, m.class)
            if c.os then s = s .. " (OS " .. SpecText(e.os, m.class) .. ")" end
            items[#items + 1] = s
        end
    end
    if #items == 0 then P.Print("沒有調整過的玩家可以廣播。") return end
    SayList(L("MS changes: ", "主天賦改動: "), items, L("end", "結束"))
    wipe(self.db.changed)
    if self.Refresh then self:Refresh() end
end
function M:BroadcastAll()
    local list = {}
    for _, m in ipairs(self.members) do
        local e = Roster()[m.name]
        if e and e.ms then list[#list + 1] = { m = m, e = e } end
    end
    if #list == 0 then P.Print("還沒有偵測到任何人的天賦。") return end
    table.sort(list, function(a, b)
        local ra, rb = ROLE[a.e.ms[1]].order, ROLE[b.e.ms[1]].order
        if ra ~= rb then return ra < rb end
        return a.m.name < b.m.name
    end)
    local items = {}
    for _, x in ipairs(list) do items[#items + 1] = x.m.name .. ">" .. SpecText(x.e.ms, x.m.class) end
    SayList(L("MS list: ", "主天賦名單: "), items, L("end", "結束"))
end

------------------------------------------------------------
-- BUFF 檢查
------------------------------------------------------------
local function BuffNames(b)
    if not b.names then
        local seen, names = {}, {}
        for _, id in ipairs(b.ids) do
            local n = GetSpellInfo(id)
            if n and not seen[n] then seen[n] = true names[#names + 1] = n end
        end
        b.names = names
        b.icon = select(3, GetSpellInfo(b.ids[2] or b.ids[1]))
    end
    return b.names
end
-- 物理／法系：看主天賦；還沒偵測到的混合職業（騎、薩、德）回傳 nil
local function Kind(m)
    local e = Roster()[m.name]
    local c = CLS[m.class]
    if not c then return nil end
    local tree = e and e.ms and e.ms[2]
    if tree then return c.phys[tree] and "phys" or "caster" end
    if c.phys[1] and c.phys[2] and c.phys[3] then return "phys" end
    if not (c.phys[1] or c.phys[2] or c.phys[3]) then return "caster" end
    return nil
end
M.Kind = Kind
-- 回傳 true＝要有、false＝不需要、nil＝不知道（天賦還沒偵測到）
local function Needs(m, b)
    if b.need == "all" then return true end
    if b.need == "mana" then return UnitPowerType(m.unit) == 0 end
    local k = Kind(m)
    if not k then return nil end
    return k == b.need
end
function M:Providers()
    local has = {}
    for _, m in ipairs(self:CheckedMembers("buffGroups")) do if m.online then has[m.class] = true end end
    return has
end
-- 這次要檢查的 BUFF 欄
function M:BuffColumns()
    local has, cols = self:Providers(), {}
    for _, b in ipairs(BUFFS) do
        BuffNames(b)
        if not self.db.onlyProvided or has[b.from] then cols[#cols + 1] = b end
    end
    return cols
end
-- 每個人每個 BUFF：ok／miss／no（不需要）／unknown／far（太遠看不到）／off（離線）／dead
function M:BuffState(m, b)
    if not m.online then return "off" end
    if UnitIsDeadOrGhost(m.unit) then return "dead" end
    if not UnitIsVisible(m.unit) then return "far" end
    local need = Needs(m, b)
    if need == false then return "no" end
    for _, n in ipairs(BuffNames(b)) do
        if UnitBuff(m.unit, n) then return "ok" end
    end
    if need == nil then return "unknown" end
    return "miss"
end
function M:AnnounceMissing()
    local items = {}
    for _, b in ipairs(self:BuffColumns()) do
        local who = {}
        for _, m in ipairs(self:CheckedMembers("buffGroups")) do
            if self:BuffState(m, b) == "miss" then who[#who + 1] = m.name end
        end
        if #who > 0 then items[#items + 1] = L(b.en, b.zh) .. ": " .. table.concat(who, ", ") end
    end
    if #items == 0 then Say(L("Buffs: all good!", "BUFF 都齊了！")) return end
    SayList(L("Missing buffs - ", "缺少 BUFF - "), items)
end

------------------------------------------------------------
-- 視窗
------------------------------------------------------------
local win, pages, tabs = nil, {}, {}
M.pages = pages
local ICON_OK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local ICON_NO = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local ICON_WAIT = "Interface\\RaidFrame\\ReadyCheck-Waiting"

local listN = 0
local function List(parent, rowH, makeRow)
    listN = listN + 1
    local sf = CreateFrame("ScrollFrame", "DUIPlusRTList" .. listN, parent, "UIPanelScrollFrameTemplate")
    local child = CreateFrame("Frame", nil, sf)
    child:SetWidth(10)
    child:SetHeight(10)
    sf:SetScrollChild(child)
    local obj = { sf = sf, child = child, rows = {} }
    function obj:Set(n, fill)
        child:SetWidth(sf:GetWidth() or 10)
        for i = 1, n do
            local r = self.rows[i]
            if not r then
                r = makeRow(child)
                r:SetHeight(rowH)
                r:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
                r:SetPoint("RIGHT", child, "RIGHT")
                if i % 2 == 0 then
                    local bg = r:CreateTexture(nil, "BACKGROUND")
                    bg:SetTexture(P.FLAT)
                    bg:SetVertexColor(1, 1, 1)
                    bg:SetAlpha(0.04)
                    bg:SetAllPoints()
                end
                self.rows[i] = r
            end
            r:Show()
            fill(r, i)
        end
        for i = n + 1, #self.rows do self.rows[i]:Hide() end
        child:SetHeight(math.max(n * rowH, 1))
    end
    return obj
end

local menuFrame
local function SpecMenu(name, which)
    local m = M.byName[name]
    if not m then return end
    if M.db.locked then P.Print("已鎖定：先按「解除鎖定」才能改。") return end
    menuFrame = menuFrame or CreateFrame("Frame", "DUIPlusRTMenu", UIParent, "UIDropDownMenuTemplate")
    local c = CLS[m.class]
    local list = { { text = name .. "：" .. ((which == "ms") and "主天賦（MS）" or "副天賦（OS）"), isTitle = true, notCheckable = true } }
    for _, o in ipairs(c and c.opts or {}) do
        local val = { o[1], o[2] }
        list[#list + 1] = { text = SpecLabel(val, m.class), notCheckable = true, func = function() M:SetSpec(name, which, val) end }
    end
    if which == "os" then
        list[#list + 1] = { text = "沒有副天賦", notCheckable = true, func = function() M:SetSpec(name, "os", false) end }
    end
    list[#list + 1] = { text = "|cffffd100改回偵測結果|r", notCheckable = true, func = function() M:SetSpec(name, which, "auto") end }
    list[#list + 1] = { text = CANCEL or "取消", notCheckable = true }
    EasyMenu(list, menuFrame, "cursor", 0, 0, "MENU")
end

StaticPopupDialogs["DUIPLUS_RT_RESET"] = {
    text = "全部重設會清掉所有人的偵測結果和手動調整，重新偵測每一個人。確定？",
    button1 = YES or "是",
    button2 = NO or "否",
    OnAccept = function() M:ResetAll() end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

local function BuildReady(pg)
    local b1 = P.Button(pg, "就位確認", 100, 24, function() M:ReadyCheck() end)
    b1:SetPoint("TOPLEFT", 0, -4)
    b1.tip = "發起就位確認（要隊長或助理），每個人會跳出確認視窗"
    local b2 = P.Button(pg, "公布結果", 90, 24, function() M:AnnounceReady() end)
    b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
    b2.tip = "把沒就位、沒回應的人發到團隊頻道"
    pg.rcText = P.Text(pg, 12)
    pg.rcText:SetPoint("LEFT", b2, "RIGHT", 10, 0)
    -- 名單：5 欄 × 8 列
    pg.cells = {}
    for i = 1, 40 do
        local cell = CreateFrame("Frame", nil, pg)
        cell:SetWidth(116)
        cell:SetHeight(18)
        cell:SetPoint("TOPLEFT", ((i - 1) % 5) * 118, -36 - math.floor((i - 1) / 5) * 19)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetWidth(14)
        cell.icon:SetHeight(14)
        cell.icon:SetPoint("LEFT", 2, 0)
        cell.text = P.Text(cell, 11)
        cell.text:SetPoint("LEFT", cell.icon, "RIGHT", 3, 0)
        cell.text:SetWidth(96)
        cell:Hide()
        pg.cells[i] = cell
    end
    -- 開怪倒數
    local line = pg:CreateTexture(nil, "ARTWORK")
    line:SetTexture(P.FLAT)
    line:SetVertexColor(unpack(T.border))
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, -196)
    line:SetPoint("TOPRIGHT", 0, -196)
    local lbl = P.Text(pg, 13, 1, 0.82, 0)
    lbl:SetPoint("TOPLEFT", 0, -208)
    lbl:SetText("開怪倒數")
    local sl = P.Text(pg, 12)
    sl:SetPoint("TOPLEFT", 0, -236)
    sl:SetText("秒數")
    local eb = CreateFrame("EditBox", "DUIPlusRTPullSec", pg, "InputBoxTemplate")
    eb:SetWidth(40)
    eb:SetHeight(20)
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(2)
    eb:SetPoint("LEFT", sl, "RIGHT", 10, 0)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() M:Pull(self:GetText()) end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() self:SetText(tostring(M.db.pull)) end)
    pg.pullBox = eb
    local go = P.Button(pg, "開始倒數", 90, 24, function() eb:ClearFocus() M:Pull(eb:GetText()) end)
    go:SetPoint("LEFT", eb, "RIGHT", 10, 0)
    go.tip = "照左邊的秒數倒數開怪（3～60 秒）"
    local stop = P.Button(pg, "取消", 60, 24, function() M:CancelPull() end)
    stop:SetPoint("LEFT", go, "RIGHT", 6, 0)
    pg.pullText = P.Text(pg, 20, 1, 0.82, 0)
    pg.pullText:SetPoint("LEFT", stop, "RIGHT", 16, 0)
    local dbm = P.Check(pg, "用 DBM 倒數（大家畫面上有計時條，由 DBM 在團隊警告倒數）",
        function() return M.db.dbmPull end, function(v) M.db.dbmPull = v end)
    dbm:SetPoint("TOPLEFT", 0, -264)
    pg.dbmCheck = dbm
    local note = P.Text(pg, 11, 0.6, 0.6, 0.6)
    note:SetPoint("TOPLEFT", 0, -290)
    note:SetWidth(580)
    note:SetText("沒裝 DBM 或不勾：自己在團隊警告倒數（開始、10、5～1、開怪），用下面選的廣播語言。")
end

local RC_ICON = { ready = ICON_OK, notready = ICON_NO, waiting = ICON_WAIT, afk = ICON_NO, offline = ICON_NO }
local RC_WORD = { ready = "", notready = " |cffff5555未就位|r", afk = " |cffff9900沒回應|r", offline = " |cff888888離線|r", waiting = "" }
local function RefreshReady(pg)
    local ready, total = 0, 0
    for i, cell in ipairs(pg.cells) do
        local m = M.members[i]
        if m then
            local s = rc.result[m.name]
            if rc.active then
                local live = GetReadyCheckStatus(m.unit)
                if live then s = live rc.result[m.name] = live end
            end
            cell.icon:SetTexture(s and RC_ICON[s] or nil)
            cell.text:SetText(ClassColor(m.class) .. m.name .. "|r" .. (s and RC_WORD[s] or ""))
            cell:Show()
            total = total + 1
            if s == "ready" then ready = ready + 1 end
        else
            cell:Hide()
        end
    end
    if next(rc.result) then
        pg.rcText:SetText((rc.active and "就位確認中：" or "上次就位確認：") .. ready .. "／" .. total .. " 已就位")
    else
        pg.rcText:SetText("|cff888888還沒有就位確認|r")
    end
    if pull:IsShown() then
        pg.pullText:SetText(format("%d", math.max(0, math.ceil(pull.left))))
    else
        pg.pullText:SetText("")
    end
    if not pg.pullBox:HasFocus() then pg.pullBox:SetText(tostring(M.db.pull)) end
    pg.dbmCheck:Refresh()
end

local COLW = 50
-- 「偵測小隊 1～8」一排勾勾＋全選／全不選；key＝"buffGroups"（BUFF 分頁）或 "cdGroups"（冷卻技能分頁），各自獨立
local function GroupChecks(pg, y, key)
    local gl = P.Text(pg, 12)
    gl:SetPoint("TOPLEFT", 0, y - 3)
    gl:SetText("偵測小隊：")
    pg.groups = {}
    local function Changed()
        if key == "cdGroups" and M.CD then M.CD:Layout() end
        M:Refresh()
    end
    for g = 1, 8 do
        local cb = P.Check(pg, tostring(g), function() return M.db[key][g] ~= false end, function(v)
            if v then M.db[key][g] = nil else M.db[key][g] = false end
            Changed()
        end)
        cb:SetPoint("TOPLEFT", 70 + (g - 1) * 46, y)
        pg.groups[g] = cb
    end
    pg.groupAll = P.Button(pg, "全選", 48, 20, function() wipe(M.db[key]) Changed() end)
    pg.groupAll:SetPoint("TOPLEFT", 70 + 8 * 46, y)
    pg.groupNone = P.Button(pg, "全不選", 60, 20, function()
        for g = 1, 8 do M.db[key][g] = false end
        Changed()
    end)
    pg.groupNone:SetPoint("LEFT", pg.groupAll, "RIGHT", 4, 0)
end
local function BuildBuffs(pg)
    local b1 = P.Button(pg, "公布缺少的 BUFF", 130, 24, function() M:AnnounceMissing() end)
    b1:SetPoint("TOPLEFT", 0, -4)
    b1.tip = "把缺 BUFF 的人依 BUFF 分類發到團隊頻道"
    pg.only = P.Check(pg, "只檢查團裡有人能給的", function() return M.db.onlyProvided end, function(v) M.db.onlyProvided = v M:Refresh() end)
    pg.only:SetPoint("LEFT", b1, "RIGHT", 10, 0)
    GroupChecks(pg, -32, "buffGroups")
    local legend = P.Text(pg, 11, 0.6, 0.6, 0.6)
    legend:SetPoint("TOPLEFT", 0, -56)
    legend:SetWidth(580)
    legend:SetText("力量只看物理（戰士、盜賊、死騎、獵人、懲戒／防護騎、增強薩、野德），智慧只看法系和補師；精神、智力只看用法力的。「?」＝天賦還沒偵測到。沒勾的小隊不檢查（跟冷卻監控分開設定；不是團隊時算第 1 隊）。")
    pg.head = CreateFrame("Frame", nil, pg)
    pg.head:SetPoint("TOPLEFT", 0, -86)
    pg.head:SetPoint("RIGHT", -24, 0)
    pg.head:SetHeight(20)
    pg.headCols = {}
    pg.list = List(pg, 18, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r.name = P.Text(r, 12)
        r.name:SetPoint("LEFT", 4, 0)
        r.name:SetWidth(130)
        r.cols = {}
        for i = 1, #BUFFS do
            local ic = r:CreateTexture(nil, "ARTWORK")
            ic:SetWidth(14)
            ic:SetHeight(14)
            ic:SetPoint("LEFT", 140 + (i - 1) * COLW + (COLW - 14) / 2, 0)
            local tx = P.Text(r, 11, 0.6, 0.6, 0.6)
            tx:SetPoint("CENTER", ic, "CENTER")
            tx:SetJustifyH("CENTER")
            r.cols[i] = { icon = ic, text = tx }
        end
        return r
    end)
    pg.list.sf:SetPoint("TOPLEFT", 0, -108)
    pg.list.sf:SetPoint("BOTTOMRIGHT", -24, 0)
end

local STATE_TEXT = { no = "", far = "遠", off = "離線", dead = "死", unknown = "?" }
local function RefreshBuffs(pg)
    pg.only:Refresh()
    for _, cb in ipairs(pg.groups) do cb:Refresh() end
    local cols = M:BuffColumns()
    local members = M:CheckedMembers("buffGroups")
    for i = 1, #BUFFS do
        local h = pg.headCols[i]
        if not h then
            h = CreateFrame("Frame", nil, pg.head)
            h:SetWidth(COLW)
            h:SetHeight(20)
            h:SetPoint("LEFT", 140 + (i - 1) * COLW, 0)
            h.icon = h:CreateTexture(nil, "ARTWORK")
            h.icon:SetWidth(16)
            h.icon:SetHeight(16)
            h.icon:SetPoint("LEFT", 2, 0)
            h.text = P.Text(h, 11, 1, 0.82, 0)
            h.text:SetPoint("LEFT", h.icon, "RIGHT", 2, 0)
            pg.headCols[i] = h
        end
        local b = cols[i]
        if b then
            h.icon:SetTexture(b.icon)
            h.text:SetText(b.zh)
            h:Show()
        else
            h:Hide()
        end
    end
    pg.list:Set(#members, function(r, i)
        local m = members[i]
        local miss = 0
        for c = 1, #BUFFS do
            local cell, b = r.cols[c], cols[c]
            if b then
                local s = M:BuffState(m, b)
                if s == "ok" then cell.icon:SetTexture(ICON_OK) cell.text:SetText("")
                elseif s == "miss" then cell.icon:SetTexture(ICON_NO) cell.text:SetText("") miss = miss + 1
                else cell.icon:SetTexture(nil) cell.text:SetText(STATE_TEXT[s] or "") end
            else
                cell.icon:SetTexture(nil)
                cell.text:SetText("")
            end
        end
        r.name:SetText(ClassColor(m.class) .. m.name .. "|r" .. ((miss > 0) and (" |cffff5555(" .. miss .. ")|r") or ""))
    end)
end

local function BuildSpecs(pg)
    local bNew = P.Button(pg, "偵測新玩家", 100, 24, function()
        local n = M:DetectNew()
        if n then P.Print((n > 0) and ("開始偵測 " .. n .. " 個還沒偵測到的人（已經調好的不會動）。") or "每個人都偵測過了。") end
        M:Refresh()
    end)
    bNew:SetPoint("TOPLEFT", 0, -4)
    bNew.tip = "只偵測還沒偵測到的人（新進來的、剛才太遠的），已經調好的人不會動"
    local bAll = P.Button(pg, "全部重設", 90, 24, function()
        if M.db.locked then P.Print("已鎖定：先按「解除鎖定」。") return end
        StaticPopup_Show("DUIPLUS_RT_RESET")
    end)
    bAll:SetPoint("LEFT", bNew, "RIGHT", 6, 0)
    bAll.tip = "清掉所有偵測結果和手動調整，每個人重新偵測（不小心改亂時用）"
    local bCast = P.Button(pg, "廣播改動", 90, 24, function() M:BroadcastChanges() end)
    bCast:SetPoint("LEFT", bAll, "RIGHT", 6, 0)
    bCast.tip = "把手動調整過的人發到團隊頻道，例如：MS changes: A>Tank DK / C>Heal SM / end"
    local bList = P.Button(pg, "廣播全部", 90, 24, function() M:BroadcastAll() end)
    bList:SetPoint("LEFT", bCast, "RIGHT", 6, 0)
    bList.tip = "把全團的主天賦（坦、補、輸出排好）發到團隊頻道"
    pg.lock = P.Button(pg, "鎖定", 90, 24, function() M:SetLocked(not M.db.locked) end)
    pg.lock:SetPoint("LEFT", bList, "RIGHT", 6, 0)
    pg.lock.tip = "鎖定後名單完全不變：不偵測、不能改。再按一次解除"
    pg.status = P.Text(pg, 11, 0.7, 0.7, 0.7)
    pg.status:SetPoint("TOPLEFT", 0, -36)
    pg.status:SetWidth(580)
    local head = P.Text(pg, 11, 1, 0.82, 0)
    head:SetPoint("TOPLEFT", 4, -58)
    head:SetText("玩家")
    local h2 = P.Text(pg, 11, 1, 0.82, 0)
    h2:SetPoint("TOPLEFT", 140, -58)
    h2:SetText("主天賦 MS（點一下改）")
    local h3 = P.Text(pg, 11, 1, 0.82, 0)
    h3:SetPoint("TOPLEFT", 320, -58)
    h3:SetText("副天賦 OS（點一下改）")
    local h4 = P.Text(pg, 11, 1, 0.82, 0)
    h4:SetPoint("TOPLEFT", 500, -58)
    h4:SetText("狀態")
    pg.list = List(pg, 20, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r.name = P.Text(r, 12)
        r.name:SetPoint("LEFT", 4, 0)
        r.name:SetWidth(132)
        r.ms = P.Button(r, "", 174, 18, function(self) SpecMenu(self:GetParent().who, "ms") end)
        r.ms:SetPoint("LEFT", 136, 0)
        r.os = P.Button(r, "", 174, 18, function(self) SpecMenu(self:GetParent().who, "os") end)
        r.os:SetPoint("LEFT", 316, 0)
        r.state = P.Text(r, 11, 0.7, 0.7, 0.7)
        r.state:SetPoint("LEFT", 498, 0)
        return r
    end)
    pg.list.sf:SetPoint("TOPLEFT", 0, -76)
    pg.list.sf:SetPoint("BOTTOMRIGHT", -24, 0)
end

local function RefreshSpecs(pg)
    local locked = M.db.locked
    pg.lock.text:SetText(locked and "解除鎖定" or "鎖定")
    pg.lock:SetActive(locked)
    local p = M:Pending()
    local waiting = #queue + (p and 1 or 0)
    local nChanged = 0
    for _ in pairs(M.db.changed) do nChanged = nChanged + 1 end
    local s
    if locked then
        s = "|cffff5555已鎖定|r：名單不會變動（不偵測、不能改）。"
    elseif waiting > 0 then
        s = "偵測中：還有 " .. waiting .. " 人（要在 28 碼內才看得到天賦，太遠的會一直重試）。"
    else
        s = "|cff66ff66偵測完成|r。新進來的人會自動偵測，不會動到已經調好的人。"
    end
    if nChanged > 0 then s = s .. "　|cffffd100" .. nChanged .. " 人調整過還沒廣播|r" end
    pg.status:SetText(s)
    local inQueue = {}
    for _, n in ipairs(queue) do inQueue[n] = true end
    pg.list:Set(#M.members, function(r, i)
        local m = M.members[i]
        local e = M.db.roster[m.name]
        r.who = m.name
        r.name:SetText(ClassColor(m.class) .. m.name .. "|r")
        r.ms.text:SetText(SpecLabel(e and e.ms, m.class))
        r.os.text:SetText(SpecLabel(e and e.os, m.class))
        local st
        if e and (e.manualMs or e.manualOs) then st = "|cffffd100手動|r"
        elseif p and p.name == m.name then st = "觀察中…"
        elseif inQueue[m.name] then st = "等待偵測"
        elseif e and e.detected then st = "已偵測"
        else st = "|cff888888未偵測|r" end
        if M.db.changed[m.name] then st = st .. " |cffffd100*|r" end
        r.state:SetText(st)
    end)
end

------------------------------------------------------------
-- 拍賣 roll：物品清單（拾取視窗的史詩自動加、Shift＋點連結、從背包拖進來）
--   按「主天賦」／「副天賦」開始：廣播開始 → 最後 5 秒每秒倒數 → 截止公布最高分
--   只算 /roll 1-100；每人只算第一次；平手的人自動再 roll 一輪（只算他們）
------------------------------------------------------------
local LR = { active = false, rolls = {}, order = {} }
M.LR = LR
-- 「%s擲出%d（%d-%d）」→ 抓出 名字、點數、最小、最大
local rollPat
local function RollPattern()
    if not rollPat then
        local s = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
        s = s:gsub("%%%d%$", "%%")
        s = s:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
        s = s:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
        rollPat = "^" .. s .. "$"
    end
    return rollPat
end
M.RollPattern = RollPattern

local function LootList() return M.db.loot end
function M:AddLoot(link)
    if type(link) ~= "string" or not link:find("|Hitem:") then return false end
    local list = LootList()
    list[#list + 1] = { link = link }
    if self.Refresh then self:Refresh() end
    return true
end
-- 拾取視窗：品質夠的物品自動加（同一個屍體重開不會重複加）
local lootSeen = {}
function M:OnLootOpened()
    if not self.db.autoLoot then return end
    local counts = {}
    for i = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local _, _, _, quality = GetLootSlotInfo(i)
        local link = GetLootSlotLink(i)
        if link and quality and quality >= (self.db.lootQuality or 4) then
            counts[link] = (counts[link] or 0) + 1
        end
    end
    local key = (UnitGUID and UnitGUID("target")) or "?"
    lootSeen[key] = lootSeen[key] or {}
    for link, n in pairs(counts) do
        local had = lootSeen[key][link] or 0
        for _ = had + 1, n do self:AddLoot(link) end
        lootSeen[key][link] = math.max(had, n)
    end
end

local rollF = CreateFrame("Frame")
rollF:Hide()
M.rollFrame = rollF
-- 拍法：roll＝只 roll；dkp＝出分，最高分得標（同分轉 roll）；dkpcap＝出分有上限，兩人以上喊到上限轉 roll
--   轉 roll 時只算同分（喊到上限）的人；沒喊到的人 roll 了也不算
local KIND = { roll = true, dkp = true, dkpcap = true }
M.KIND_LABEL = { roll = "roll", dkp = "DKP 出分", dkpcap = "DKP＋上限轉 roll" }
local function Top(vals, order)
    local best, who = -1, {}
    for _, name in ipairs(order) do
        local v = vals[name]
        if v > best then best, who = v, { name } elseif v == best then who[#who + 1] = name end
    end
    return best, who
end
-- 開一輪（出分或 roll）
local function StartRound(stage, sec)
    LR.stage = stage
    LR.left, LR.last = sec, sec
    wipe(LR.rolls)
    wipe(LR.order)
    if stage == "bid" then LR.bids, LR.bidOrder = {}, {} end
    rollF:Show()
end
function M:StartRoll(index, mode)
    if LR.active then P.Print("還有一件在拍，先等它結束或按「取消」。") return end
    local it = LootList()[index]
    if not it then return end
    local sec = math.floor(tonumber(self.db.rollTime) or 20)
    if sec < 5 then sec = 5 elseif sec > 120 then sec = 120 end
    self.db.rollTime = sec
    local kind = KIND[self.db.lootKind] and self.db.lootKind or "roll"
    local cap = math.floor(tonumber(self.db.dkpMax) or 0)
    if kind == "dkpcap" and cap < 1 then P.Print("「DKP＋上限轉 roll」要先填上限。") return end
    LR.active, LR.index, LR.item, LR.mode, LR.only, LR.sec = true, index, it, mode, nil, sec
    LR.kind, LR.cap, LR.bidAmount = kind, cap, nil
    local ms = (mode == "os") and L("OS", "副天賦") or L("MS", "主天賦")
    if kind == "roll" then
        Say(L(it.link .. " " .. ms .. " roll! /roll 1-100 (" .. sec .. " sec)",
            it.link .. " " .. ms .. " 開始roll（/roll 1-100，" .. sec .. "秒）"), true)
        StartRound("roll", sec)
    else
        local capEn = (kind == "dkpcap") and (", max " .. cap .. " (2+ at " .. cap .. " = roll)") or ""
        local capZh = (kind == "dkpcap") and ("，上限" .. cap .. "，兩人以上喊" .. cap .. "轉roll") or ""
        local ext = math.floor(tonumber(self.db.extendSec) or 0)
        if ext > 0 then
            capEn = capEn .. ", higher bid resets timer to " .. ext .. "s"
            capZh = capZh .. "，最後" .. ext .. "秒內有人加價會重新倒數"
        end
        Say(L(it.link .. " " .. ms .. " DKP bid! Type your bid in raid chat (" .. sec .. " sec" .. capEn .. ")",
            it.link .. " " .. ms .. " 開始出分（團隊頻道打數字，" .. sec .. "秒" .. capZh .. "）"), true)
        StartRound("bid", sec)
    end
    if self.Refresh then self:Refresh() end
end
function M:CancelRoll()
    if not LR.active then return end
    LR.active = false
    rollF:Hide()
    Say(L("Canceled: ", "取消拍賣：") .. LR.item.link)
    if self.Refresh then self:Refresh() end
end
local function Done() LR.active = false rollF:Hide() end
local function Win(name, score)
    local it = LR.item
    Done()
    it.winner, it.mode, it.score, it.dkp = name, LR.mode, score, LR.bidAmount
    if LR.bidAmount then
        if score then
            Say(L("Closed. Congrats " .. name .. ", won " .. it.link .. " for " .. LR.bidAmount .. " DKP (roll " .. score .. ")",
                "截止，恭喜 " .. name .. " 以 " .. LR.bidAmount .. " DKP 獲得 " .. it.link .. "（roll " .. score .. " 分）"), true)
        else
            Say(L("Closed. Congrats " .. name .. ", won " .. it.link .. " for " .. LR.bidAmount .. " DKP",
                "截止，恭喜 " .. name .. " 以 " .. LR.bidAmount .. " DKP 獲得 " .. it.link), true)
        end
    else
        Say(L("Closed. Congrats " .. name .. ", won " .. it.link .. " with " .. score,
            "截止，恭喜 " .. name .. " 以 " .. score .. " 分獲得 " .. it.link), true)
    end
end
local function Finish()
    local it = LR.item
    if LR.stage == "bid" then
        local best, who = Top(LR.bids, LR.bidOrder)
        if #who == 0 then
            Done()
            Say(L("Closed. No bids for " .. it.link, "截止，沒有人出分 " .. it.link), true)
        elseif #who == 1 then
            LR.bidAmount = best
            Win(who[1], nil)
        else
            -- 同分（或都喊到上限）：轉 roll，只算這幾個人
            LR.bidAmount = best
            LR.only = {}
            for _, n in ipairs(who) do LR.only[n] = true end
            Say(L(table.concat(who, ", ") .. " bid " .. best .. " - roll now! /roll 1-100 (" .. LR.sec .. " sec)",
                table.concat(who, ", ") .. " 都出 " .. best .. "，轉roll（/roll 1-100，" .. LR.sec .. "秒）"), true)
            StartRound("roll", LR.sec)
        end
    else
        local best, who = Top(LR.rolls, LR.order)
        if #who == 0 then
            Done()
            if LR.only then
                Say(L("Closed. Nobody rolled - " .. it.link .. " not awarded", "截止，沒有人 roll，" .. it.link .. " 流拍"), true)
            else
                Say(L("Closed. No rolls for " .. it.link, "截止，沒有人 roll " .. it.link), true)
            end
        elseif #who > 1 then
            -- roll 平手：只讓這幾個人再 roll 一輪
            LR.only = {}
            for _, n in ipairs(who) do LR.only[n] = true end
            Say(L("Tie at " .. best .. ": " .. table.concat(who, ", ") .. " - reroll now (" .. LR.sec .. " sec)",
                "平手 " .. best .. " 分：" .. table.concat(who, ", ") .. "，請重新 roll（" .. LR.sec .. "秒）"), true)
            StartRound("roll", LR.sec)
        else
            Win(who[1], best)
        end
    end
    if M.Refresh then M:Refresh() end
end
rollF:SetScript("OnUpdate", function(self, el)
    LR.left = LR.left - el
    local s = math.ceil(LR.left)
    if s >= LR.last then return end
    LR.last = s
    if s <= 0 then Finish() return end
    if s <= 5 then Say(L(s .. " sec", "倒數" .. s .. "秒")) end
    if M.Refresh then M:Refresh() end
end)
local function InGroupCheck(self, name)
    return not ((GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0) and not self.byName[name])
end
-- 系統訊息：擲骰結果（只算 1-100、每人第一次、隊伍裡的人；轉 roll／平手重 roll 時只算那幾個人）
function M:OnSystem(msg)
    if not LR.active or LR.stage ~= "roll" or type(msg) ~= "string" then return end
    local name, v, lo, hi = msg:match(RollPattern())
    if not name then return end
    v, lo, hi = tonumber(v), tonumber(lo), tonumber(hi)
    if lo ~= 1 or hi ~= 100 then return end
    if not InGroupCheck(self, name) then return end
    if LR.only and not LR.only[name] then return end
    if LR.rolls[name] then return end
    LR.rolls[name] = v
    LR.order[#LR.order + 1] = name
    if self.Refresh then self:Refresh() end
end
-- 出分：團隊／隊伍頻道只打數字（85、85dkp、85分、出85）；可以加價，算最高的那次
local function ParseBid(msg)
    msg = strtrim(msg or "")
    local n = msg:match("^(%d+)$") or msg:match("^(%d+)%s*[dD][kK][pP]$") or msg:match("^(%d+)%s*分$")
        or msg:match("^出%s*(%d+)$") or msg:match("^出%s*(%d+)%s*分$")
    return tonumber(n)
end
M.ParseBid = ParseBid
function M:OnBid(msg, sender)
    if not LR.active or LR.stage ~= "bid" or not sender then return end
    local v = ParseBid(msg)
    if not v or v < 1 then return end
    sender = sender:match("^([^%-]+)") or sender
    if not InGroupCheck(self, sender) then return end
    if LR.kind == "dkpcap" and v > LR.cap then
        P.Print(sender .. " 出 " .. v .. " 超過上限 " .. LR.cap .. "，不算。")
        return
    end
    local old = LR.bids[sender]
    if old and v <= old then return end
    -- 比目前最高的還高：剩下的秒數少於「競標延長」就重新倒數（直到這段時間內沒人再加價才結算）
    local top = -1
    for _, b in pairs(LR.bids) do if b > top then top = b end end
    if not old then LR.bidOrder[#LR.bidOrder + 1] = sender end
    LR.bids[sender] = v
    local ext = math.floor(tonumber(self.db.extendSec) or 0)
    if v > top and ext > 0 and LR.left < ext then
        LR.left = ext
        LR.last = ext + 1
        Say(L("Highest bid: " .. sender .. " " .. v .. " - " .. ext .. " sec left",
            "目前最高：" .. sender .. " " .. v .. "，重新倒數 " .. ext .. " 秒"))
    end
    if self.Refresh then self:Refresh() end
end
-- 編輯框有焦點時 Shift＋點物品：插入連結
local lootBox
hooksecurefunc("ChatEdit_InsertLink", function(link)
    if lootBox and lootBox:HasFocus() and type(link) == "string" and link:find("|Hitem:") then
        lootBox:SetText(link)
    end
end)

local function BuildLoot(pg)
    local lbl = P.Text(pg, 12)
    lbl:SetPoint("TOPLEFT", 0, -8)
    lbl:SetText("物品")
    local eb = CreateFrame("EditBox", "DUIPlusRTLootBox", pg, "InputBoxTemplate")
    eb:SetWidth(240)
    eb:SetHeight(20)
    eb:SetAutoFocus(false)
    eb:SetPoint("LEFT", lbl, "RIGHT", 10, 0)
    local function Add()
        local t = eb:GetText() or ""
        if M:AddLoot(t:match("|c%x+|Hitem:.-|h|r") or t) then eb:SetText("") eb:ClearFocus()
        else P.Print("點一下輸入框，再 Shift＋點物品（背包、聊天的連結都可以），或直接把物品拖進框裡。") end
    end
    eb:SetScript("OnEnterPressed", Add)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- 從背包拖物品進來
    local function Drop(self)
        local kind, _, link = GetCursorInfo()
        if kind == "item" and link then ClearCursor() M:AddLoot(link) end
    end
    eb:SetScript("OnReceiveDrag", Drop)
    eb:SetScript("OnMouseDown", function(self) if GetCursorInfo() then Drop(self) end end)
    lootBox = eb
    local add = P.Button(pg, "加入", 60, 22, Add)
    add:SetPoint("LEFT", eb, "RIGHT", 8, 0)
    local tl = P.Text(pg, 12)
    tl:SetPoint("LEFT", add, "RIGHT", 16, 0)
    tl:SetText("時間")
    local tb = CreateFrame("EditBox", "DUIPlusRTRollSec", pg, "InputBoxTemplate")
    tb:SetWidth(34)
    tb:SetHeight(20)
    tb:SetAutoFocus(false)
    tb:SetNumeric(true)
    tb:SetMaxLetters(3)
    tb:SetPoint("LEFT", tl, "RIGHT", 8, 0)
    local function SaveSec(self) self:ClearFocus() M.db.rollTime = tonumber(self:GetText()) or 20 M:Refresh() end
    tb:SetScript("OnEnterPressed", SaveSec)
    tb:SetScript("OnEditFocusLost", function(self) M.db.rollTime = tonumber(self:GetText()) or M.db.rollTime end)
    tb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pg.secBox = tb
    local sl = P.Text(pg, 12)
    sl:SetPoint("LEFT", tb, "RIGHT", 4, 0)
    sl:SetText("秒")
    -- 競標延長：DKP 出分時，有人喊更高、剩下的秒數又少於這個，就重新倒數這麼多秒（0＝不延長）
    local el = P.Text(pg, 12)
    el:SetPoint("LEFT", sl, "RIGHT", 14, 0)
    el:SetText("加價延長")
    local eb2 = CreateFrame("EditBox", "DUIPlusRTExtendSec", pg, "InputBoxTemplate")
    eb2:SetWidth(30)
    eb2:SetHeight(20)
    eb2:SetAutoFocus(false)
    eb2:SetNumeric(true)
    eb2:SetMaxLetters(2)
    eb2:SetPoint("LEFT", el, "RIGHT", 8, 0)
    eb2:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb2:SetScript("OnEditFocusLost", function(self) M.db.extendSec = tonumber(self:GetText()) or 0 end)
    eb2:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb2:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("加價延長（DKP 出分）")
        GameTooltip:AddLine("有人出得比目前最高還高、剩下的秒數又少於這個，就重新倒數這麼多秒；這段時間內沒人再加價才結算。0＝不延長。", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    eb2:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pg.extBox = eb2
    local sl2 = P.Text(pg, 12)
    sl2:SetPoint("LEFT", eb2, "RIGHT", 4, 0)
    sl2:SetText("秒")
    pg.auto = P.Check(pg, "拾取視窗的史詩物品自動加入", function() return M.db.autoLoot end, function(v) M.db.autoLoot = v end)
    pg.auto:SetPoint("TOPLEFT", 0, -34)
    local clr = P.Button(pg, "清掉已拍完的", 110, 22, function()
        local keep = {}
        for _, it in ipairs(LootList()) do if not it.winner then keep[#keep + 1] = it end end
        wipe(LootList())
        for _, it in ipairs(keep) do LootList()[#LootList() + 1] = it end
        M:Refresh()
    end)
    pg.kind = P.Choice(pg, "拍法", { { "roll", "roll" }, { "dkp", "DKP 出分" }, { "dkpcap", "DKP＋上限轉 roll" } },
        function() return M.db.lootKind end, function(v) M.db.lootKind = v M:Refresh() end)
    pg.kind:SetPoint("TOPLEFT", 220, -34)
    pg.kind.button:SetWidth(140)
    pg.kind:SetWidth(180)
    pg.kind.button.tip = "roll：只 roll\nDKP 出分：團隊頻道打數字，最高分得標（同分轉 roll）\nDKP＋上限轉 roll：出分有上限，兩人以上喊到上限就轉 roll，只有喊到上限的人能 roll"
    local cl = P.Text(pg, 12)
    cl:SetPoint("TOPLEFT", 420, -38)
    cl:SetText("上限")
    local cb = CreateFrame("EditBox", "DUIPlusRTDkpMax", pg, "InputBoxTemplate")
    cb:SetWidth(44)
    cb:SetHeight(20)
    cb:SetAutoFocus(false)
    cb:SetNumeric(true)
    cb:SetMaxLetters(5)
    cb:SetPoint("LEFT", cl, "RIGHT", 8, 0)
    cb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    cb:SetScript("OnEditFocusLost", function(self) M.db.dkpMax = tonumber(self:GetText()) or M.db.dkpMax M:Refresh() end)
    cb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pg.capBox, pg.capLabel = cb, cl
    pg.list = List(pg, 22, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r.link = CreateFrame("Button", nil, r)
        r.link:SetPoint("LEFT", 4, 0)
        r.link:SetWidth(230)
        r.link:SetHeight(20)
        r.link.text = P.Text(r.link, 12)
        r.link.text:SetPoint("LEFT")
        r.link.text:SetWidth(230)
        r.link:SetScript("OnEnter", function(self)
            local it = LootList()[self:GetParent().index]
            if not it then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(it.link:match("|H(item:[^|]+)|h") or it.link)
            GameTooltip:Show()
        end)
        r.link:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.state = P.Text(r, 11, 0.8, 0.8, 0.8)
        r.state:SetPoint("LEFT", 240, 0)
        r.state:SetWidth(150)
        r.ms = P.Button(r, "主天賦", 56, 20, function(self) M:StartRoll(self:GetParent().index, "ms") end)
        r.ms:SetPoint("LEFT", 396, 0)
        r.os = P.Button(r, "副天賦", 56, 20, function(self) M:StartRoll(self:GetParent().index, "os") end)
        r.os:SetPoint("LEFT", r.ms, "RIGHT", 4, 0)
        r.del = P.Button(r, "X", 22, 20, function(self)
            local i = self:GetParent().index
            if LR.active and LR.index == i then P.Print("這件正在 roll，先按「取消」。") return end
            table.remove(LootList(), i)
            if LR.active and LR.index > i then LR.index = LR.index - 1 end
            M:Refresh()
        end)
        r.del:SetPoint("LEFT", r.os, "RIGHT", 4, 0)
        return r
    end)
    pg.list.sf:SetPoint("TOPLEFT", 0, -60)
    pg.list.sf:SetPoint("BOTTOMRIGHT", -24, 110)
    -- 目前 roll 的狀況
    local line = pg:CreateTexture(nil, "ARTWORK")
    line:SetTexture(P.FLAT)
    line:SetVertexColor(unpack(T.border))
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 0, 104)
    line:SetPoint("BOTTOMRIGHT", 0, 104)
    pg.cur = P.Text(pg, 13, 1, 0.82, 0)
    pg.cur:SetPoint("BOTTOMLEFT", 0, 84)
    pg.cur:SetWidth(470)
    pg.rolls = P.Text(pg, 12)
    pg.rolls:SetPoint("TOPLEFT", pg.cur, "BOTTOMLEFT", 0, -6)
    pg.rolls:SetWidth(580)
    pg.rolls:SetJustifyV("TOP")
    local cancel = P.Button(pg, "取消", 60, 22, function() M:CancelRoll() end)
    cancel:SetPoint("BOTTOMRIGHT", 0, 82)
    clr:SetPoint("RIGHT", cancel, "LEFT", -6, 0)
end

local function RefreshLoot(pg)
    pg.auto:Refresh()
    if not pg.secBox:HasFocus() then pg.secBox:SetText(tostring(M.db.rollTime)) end
    if pg.extBox and not pg.extBox:HasFocus() then pg.extBox:SetText(tostring(M.db.extendSec or 0)) end
    local list = LootList()
    pg.list:Set(#list, function(r, i)
        local it = list[i]
        r.index = i
        r.link.text:SetText(it.link)
        if LR.active and LR.index == i then
            r.state:SetText("|cff66ff66roll 中…|r")
        elseif it.winner then
            local how = it.dkp and (it.dkp .. " DKP") or (it.score .. " 分")
            r.state:SetText("|cffffd100" .. it.winner .. "|r " .. how .. "（" .. ((it.mode == "os") and "副" or "主") .. "）")
        else
            r.state:SetText("|cff888888待拍|r")
        end
    end)
    pg.kind:Refresh()
    if not pg.capBox:HasFocus() then pg.capBox:SetText(tostring(M.db.dkpMax or "")) end
    if M.db.lootKind == "dkpcap" then pg.capBox:Show() pg.capLabel:Show() else pg.capBox:Hide() pg.capLabel:Hide() end
    if LR.active then
        local bid = (LR.stage == "bid")
        local what = bid and "出分" or (LR.bidAmount and ("轉 roll（都出 " .. LR.bidAmount .. "）") or (LR.only and "平手重 roll" or "roll"))
        pg.cur:SetText(((LR.mode == "os") and "副天賦 " or "主天賦 ") .. what .. "：" .. LR.item.link .. "　剩 " .. math.max(0, math.ceil(LR.left)) .. " 秒")
        local vals, order = (bid and LR.bids or LR.rolls), (bid and LR.bidOrder or LR.order)
        local sorted = {}
        for _, n in ipairs(order) do sorted[#sorted + 1] = n end
        table.sort(sorted, function(a, b) return vals[a] > vals[b] end)
        local parts = {}
        for k, n in ipairs(sorted) do
            if k > 15 then break end
            local m = M.byName[n]
            parts[#parts + 1] = (m and ClassColor(m.class) or "") .. n .. "|r " .. vals[n]
        end
        pg.rolls:SetText(#parts > 0 and table.concat(parts, "　") or ("|cff888888還沒有人" .. (bid and "出分" or " roll") .. "|r"))
    else
        pg.cur:SetText("|cff888888沒有在拍|r")
        pg.rolls:SetText("選好拍法，按物品右邊的「主天賦」或「副天賦」開始。roll 只算 /roll 1-100、每人第一次；出分是在團隊頻道打數字。")
    end
end

------------------------------------------------------------
-- 團隊標記：一鍵標坦克（主坦、副坦…各用設定的標記）、名單上直接點標記、清除全部
--   坦克＝主副天賦偵測／手動成坦克的人，或團隊介面設成主坦克的人；主坦可以自己指定
------------------------------------------------------------
local MARK_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local MARK_ZH = { "星星", "圓圈", "菱形", "三角", "月亮", "方塊", "叉叉", "骷髏" }
local function MarkCoord(tex, i)
    local c, r = (i - 1) % 4, math.floor((i - 1) / 4)
    tex:SetTexture(MARK_TEX)
    tex:SetTexCoord(c * 0.25, (c + 1) * 0.25, r * 0.25, (r + 1) * 0.25)
end
local function CanMark()
    if GetNumRaidMembers() > 0 then return IsRaidLeader() or IsRaidOfficer() end
    return true   -- 小隊誰都可以標
end
function M:SetMark(unit, i)
    if not CanMark() then P.Print("團隊裡要隊長或助理才能標記。") return false end
    if i ~= 0 and GetRaidTargetIndex(unit) == i then i = 0 end   -- 再點一次同一個＝拿掉
    SetRaidTarget(unit, i)
    return true
end
function M:ClearMarks()
    if not CanMark() then P.Print("團隊裡要隊長或助理才能標記。") return end
    for _, m in ipairs(self.members) do
        if GetRaidTargetIndex(m.unit) then SetRaidTarget(m.unit, 0) end
    end
end
-- 坦克名單：照 tankOrder（第一個＝主坦），其他坦克照名單順序
function M:Tanks()
    local list, seen, isTank = {}, {}, {}
    local function add(m) if m and not seen[m.name] then seen[m.name] = true list[#list + 1] = m end end
    for _, m in ipairs(self.members) do
        local e = Roster()[m.name]
        if e and e.ms and e.ms[1] == "tank" then isTank[m.name] = true end
    end
    for i = 1, GetNumRaidMembers() do
        local name, _, _, _, _, _, _, _, _, role = GetRaidRosterInfo(i)
        if name and role == "MAINTANK" then isTank[name] = true end
    end
    for _, n in ipairs(self.db.tankOrder) do
        if self.byName[n] and isTank[n] then add(self.byName[n]) end
    end
    for _, m in ipairs(self.members) do if isTank[m.name] then add(m) end end
    return list
end
-- 指定主坦：排到第一個；不是坦克的話順便把主天賦改成坦克
function M:SetMainTank(name)
    local m = self.byName[name]
    if not m then return end
    local e = Roster()[name]
    if not (e and e.ms and e.ms[1] == "tank") then
        if self.db.locked then P.Print("主副天賦已鎖定，先解除才能把 " .. name .. " 改成坦克。") return end
        local tree
        for _, o in ipairs(CLS[m.class] and CLS[m.class].opts or {}) do if o[1] == "tank" then tree = tree or o[2] end end
        if not tree then P.Print(name .. " 的職業不能當坦克。") return end
        -- 死騎每一系都能坦：保留原本的系
        if m.class == "DEATHKNIGHT" and e and e.ms then tree = e.ms[2] end
        self:SetSpec(name, "ms", { "tank", tree })
    end
    local order = { name }
    for _, n in ipairs(self.db.tankOrder) do if n ~= name then order[#order + 1] = n end end
    self.db.tankOrder = order
    if self.Refresh then self:Refresh() end
end
function M:MarkTanks()
    if not CanMark() then P.Print("團隊裡要隊長或助理才能標記。") return end
    local tanks = self:Tanks()
    if #tanks == 0 then P.Print("找不到坦克：先到「主副天賦」偵測，或在名單上按「主坦」指定。") return end
    local parts = {}
    for i, m in ipairs(tanks) do
        local icon = self.db.tankIcons[i]
        if icon and icon > 0 then
            SetRaidTarget(m.unit, icon)
            local label = (i == 1) and L("MT", "主坦") or (L("OT", "副坦") .. ((i > 2) and (i - 1) or ""))
            parts[#parts + 1] = label .. ": {rt" .. icon .. "}" .. m.name
        end
        if i == 1 and self.db.setMainTank and SetPartyAssignment and GetNumRaidMembers() > 0 then
            pcall(SetPartyAssignment, "MAINTANK", m.unit)
        end
    end
    if self.db.announceTanks and #parts > 0 then SayList(L("Tanks - ", "坦克 - "), parts) end
end

local function BuildMarks(pg)
    local b1 = P.Button(pg, "一鍵標坦克", 100, 24, function() M:MarkTanks() M:Refresh() end)
    b1:SetPoint("TOPLEFT", 0, -4)
    b1.tip = "照下面設定的標記標主坦、副坦"
    local b2 = P.Button(pg, "清除全部標記", 100, 24, function() M:ClearMarks() M:Refresh() end)
    b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
    pg.ann = P.Check(pg, "標完廣播坦克", function() return M.db.announceTanks end, function(v) M.db.announceTanks = v end)
    pg.ann:SetPoint("LEFT", b2, "RIGHT", 12, 0)
    pg.mt = P.Check(pg, "主坦同時設成團隊主坦克", function() return M.db.setMainTank end, function(v) M.db.setMainTank = v end)
    pg.mt:SetPoint("LEFT", pg.ann, "RIGHT", 12, 0)
    -- 每個坦克用的標記（左鍵換下一個、右鍵不標）
    local tl = P.Text(pg, 12)
    tl:SetPoint("TOPLEFT", 0, -38)
    tl:SetText("坦克標記：")
    pg.tankIcons = {}
    for i = 1, 4 do
        local lb = P.Text(pg, 11, 0.8, 0.8, 0.8)
        lb:SetPoint("TOPLEFT", 70 + (i - 1) * 110, -38)
        lb:SetText((i == 1) and "主坦" or ("副坦" .. ((i > 2) and (i - 1) or "")))
        local b = CreateFrame("Button", nil, pg)
        b:SetWidth(20)
        b:SetHeight(20)
        b:SetPoint("LEFT", lb, "RIGHT", 6, 0)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.none = P.Text(b, 11, 0.6, 0.6, 0.6)
        b.none:SetPoint("CENTER")
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, btn)
            local v = M.db.tankIcons[i] or 0
            if btn == "RightButton" then v = 0 else v = v % 8 + 1 end
            M.db.tankIcons[i] = v
            M:Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("左鍵：換下一個標記　右鍵：不標")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pg.tankIcons[i] = b
    end
    local h = P.Text(pg, 11, 0.6, 0.6, 0.6)
    h:SetPoint("TOPLEFT", 0, -62)
    h:SetWidth(590)
    h:SetText("名單上直接點標記就會標那個人（再點一次拿掉）；「主坦」指定誰是主坦。團隊裡要隊長或助理才能標。")
    pg.list = List(pg, 22, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r.cur = r:CreateTexture(nil, "ARTWORK")
        r.cur:SetWidth(16)
        r.cur:SetHeight(16)
        r.cur:SetPoint("LEFT", 2, 0)
        r.name = P.Text(r, 12)
        r.name:SetPoint("LEFT", 22, 0)
        r.name:SetWidth(120)
        r.role = P.Text(r, 11, 0.7, 0.7, 0.7)
        r.role:SetPoint("LEFT", 146, 0)
        r.role:SetWidth(60)
        r.marks = {}
        for i = 1, 8 do
            local b = CreateFrame("Button", nil, r)
            b:SetWidth(18)
            b:SetHeight(18)
            b:SetPoint("LEFT", 210 + (i - 1) * 21, 0)
            b.tex = b:CreateTexture(nil, "ARTWORK")
            b.tex:SetAllPoints()
            MarkCoord(b.tex, i)
            b:SetScript("OnClick", function()
                local m = M.byName[r.who]
                if m and M:SetMark(m.unit, i) then M:Refresh() end
            end)
            b:SetScript("OnEnter", function(self)
                self:SetAlpha(1)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText("標成" .. MARK_ZH[i] .. "（再點一次拿掉）")
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() M:Refresh() end)
            r.marks[i] = b
        end
        r.clear = P.Button(r, "X", 22, 18, function()
            local m = M.byName[r.who]
            if m and M:SetMark(m.unit, 0) then M:Refresh() end
        end)
        r.clear:SetPoint("LEFT", 210 + 8 * 21 + 4, 0)
        r.clear.tip = "拿掉標記"
        r.mt = P.Button(r, "主坦", 50, 18, function() M:SetMainTank(r.who) end)
        r.mt:SetPoint("LEFT", r.clear, "RIGHT", 8, 0)
        r.mt.tip = "指定成主坦（不是坦克的話主天賦會改成坦克）"
        return r
    end)
    pg.list.sf:SetPoint("TOPLEFT", 0, -82)
    pg.list.sf:SetPoint("BOTTOMRIGHT", -24, 0)
end

local function RefreshMarks(pg)
    pg.ann:Refresh()
    pg.mt:Refresh()
    for i, b in ipairs(pg.tankIcons) do
        local v = M.db.tankIcons[i] or 0
        if v > 0 then MarkCoord(b.tex, v) b.tex:Show() b.none:SetText("") else b.tex:Hide() b.none:SetText("不標") end
    end
    local tankRank = {}
    for i, m in ipairs(M:Tanks()) do tankRank[m.name] = i end
    pg.list:Set(#M.members, function(r, i)
        local m = M.members[i]
        r.who = m.name
        r.name:SetText(ClassColor(m.class) .. m.name .. "|r")
        local cur = GetRaidTargetIndex(m.unit)
        if cur then MarkCoord(r.cur, cur) r.cur:Show() else r.cur:Hide() end
        for k, b in ipairs(r.marks) do b:SetAlpha((cur == k) and 1 or 0.35) end
        local rank = tankRank[m.name]
        r.role:SetText((rank == 1) and "|cff66b3ff主坦|r" or (rank and "|cff66b3ff坦克|r") or "")
        r.mt:SetActive(rank == 1)
    end)
end

local PAGES = {
    { key = "ready", label = "就位／倒數", build = BuildReady, refresh = RefreshReady },
    { key = "buffs", label = "BUFF 檢查", build = BuildBuffs, refresh = RefreshBuffs },
    { key = "specs", label = "主副天賦", build = BuildSpecs, refresh = RefreshSpecs },
    { key = "loot", label = "拍賣 roll", build = BuildLoot, refresh = RefreshLoot },
    { key = "marks", label = "團隊標記", build = BuildMarks, refresh = RefreshMarks },
    -- 函式寫在後面（冷卻監控那一段），所以這裡包一層
    { key = "cds", label = "冷卻技能", build = function(pg) M.BuildCDPage(pg) end, refresh = function(pg) M.RefreshCDPage(pg) end },
}

function M:ShowPage(key)
    self.db.page = key
    for _, d in ipairs(PAGES) do
        local on = (d.key == key)
        tabs[d.key]:SetActive(on)
        if on then pages[d.key]:Show() else pages[d.key]:Hide() end
    end
    self:Refresh()
end

local function Build()
    win = P.Window("DUIPlusRaidTools", "團隊助手", 620, 520)
    local c = win.content
    for i, d in ipairs(PAGES) do
        local b = P.Button(c, d.label, 94, 24, function() M:ShowPage(d.key) end)
        b:SetPoint("TOPLEFT", (i - 1) * 98, 0)
        tabs[d.key] = b
        local pg = CreateFrame("Frame", nil, c)
        pg:SetPoint("TOPLEFT", 0, -32)
        pg:SetPoint("BOTTOMRIGHT", 0, 32)
        pg:Hide()
        d.build(pg)
        pages[d.key] = pg
    end
    local lang = P.Button(c, "", 160, 22, function()
        M.db.lang = (M.db.lang == "zh") and "en" or "zh"
        M:Refresh()
    end)
    lang:SetPoint("BOTTOMLEFT", 0, 0)
    lang.tip = "所有廣播（就位結果、倒數、缺 BUFF、主副天賦）用英文或中文"
    win.lang = lang
    win.cdCheck = P.Check(c, "顯示團隊冷卻監控", function() return M.db.cdShow end, function(v) M:SetCDShown(v) end)
    win.cdCheck:SetPoint("LEFT", lang, "RIGHT", 10, 0)
    local hint = P.Text(c, 11, 0.6, 0.6, 0.6)
    hint:SetPoint("LEFT", win.cdCheck, "RIGHT", 10, 0)
    hint:SetText("/rtool　/rtool cd＝冷卻監控開關")
    -- 開著時每秒更新（BUFF、就位狀態會變）
    local acc = 0
    win:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 1 then return end
        acc = 0
        M:Refresh()
    end)
    win.OnShowHook = function() M:ScanMembers() M:ShowPage(M.db.page or "ready") end
end

function M:Refresh()
    if not (win and win:IsShown()) then return end
    win.lang.text:SetText("廣播語言：" .. ((self.db.lang == "zh") and "中文" or "English"))
    win.cdCheck:Refresh()
    for _, d in ipairs(PAGES) do
        if pages[d.key]:IsShown() then d.refresh(pages[d.key]) end
    end
end

function M:Toggle()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show() end
end
M.OpenButton = M.Toggle

------------------------------------------------------------
-- 團隊冷卻監控：團裡有那個職業就列出那個職業的團隊技能，每個人一條
--   別人的冷卻：從戰鬥紀錄看到他放了那個技能，照基本冷卻時間倒數（天賦／雕紋縮短的看不到）
--   自己的冷卻：直接問遊戲（準確）
--   冷卻中：變暗、進度條慢慢長滿、顯示剩下時間；好了就亮起來
--   天賦技能（法力之潮、痛苦鎮壓…）：主天賦偵測到不是那一系的人不列
------------------------------------------------------------
local RCD = {
    SHAMAN = {
        { key = "bl", ids = { 32182, 2825 }, cd = 300 },          -- 英勇／嗜血
        { key = "reinc", ids = { 20608 }, cd = 3600 },            -- 復生（天賦可縮短）
        { key = "tide", ids = { 16190 }, cd = 300, tree = 3 },    -- 法力之潮圖騰
    },
    PRIEST = {
        { key = "hymn", ids = { 64843 }, cd = 480 },              -- 神聖禮頌
        { key = "hope", ids = { 64901 }, cd = 360 },              -- 希望禮頌
        { key = "fearward", ids = { 6346 }, cd = 180 },           -- 防護恐懼結界
        { key = "ps", ids = { 33206 }, cd = 180, tree = 1 },      -- 痛苦鎮壓
        { key = "pi", ids = { 10060 }, cd = 120, tree = 1 },      -- 能量灌注
        { key = "gs", ids = { 47788 }, cd = 180, tree = 2 },      -- 守護聖靈
    },
    DRUID = {
        { key = "innervate", ids = { 29166 }, cd = 180 },         -- 啟動（回魔）
        { key = "rebirth", ids = { 20484 }, cd = 600 },           -- 復生（戰復）
        { key = "tranq", ids = { 740 }, cd = 480 },               -- 寧靜
    },
    PALADIN = {
        { key = "ds", ids = { 64205 }, cd = 120, tree = 2 },      -- 神聖犧牲
        { key = "am", ids = { 31821 }, cd = 120, tree = 1 },      -- 光環精通
        { key = "hosac", ids = { 6940 }, cd = 120 },              -- 犧牲聖禦
        { key = "hop", ids = { 1022 }, cd = 300 },                -- 保護聖禦
        { key = "loh", ids = { 633 }, cd = 1200 },                -- 聖療術
    },
    WARRIOR = {
        { key = "shatter", ids = { 64382 }, cd = 300 },           -- 碎甲投擲
    },
    DEATHKNIGHT = {
        { key = "army", ids = { 42650 }, cd = 600 },              -- 亡者大軍
        { key = "raise", ids = { 61999 }, cd = 600 },             -- 復活盟友
    },
    WARLOCK = {
        { key = "ss", ids = { 20707 }, cd = 900 },                -- 靈魂石復活
        { key = "souls", ids = { 29893 }, cd = 300 },             -- 靈魂儀式
    },
    HUNTER = {
        { key = "md", ids = { 34477 }, cd = 30 },                 -- 誤導
    },
    ROGUE = {
        { key = "tricks", ids = { 57934 }, cd = 30 },             -- 嫁禍訣竅
    },
}
M.RCD = RCD
local CD = {}
M.CD = CD
-- 玩家自訂（「冷卻技能」分頁）：M.db.cdCustom[職業] = { off = { [key] = true }, cd = { [key] = 秒 }, add = { { key, spell, cd }, ... } }
--   內建的可以關掉、改冷卻秒數；自己加的用技能編號或名稱
local function Custom(cls)
    local c = M.db.cdCustom
    c[cls] = c[cls] or { off = {}, cd = {}, add = {} }
    return c[cls]
end
-- 名稱、圖示：編號直接查；名稱只有自己會的技能查得到圖示
local function SpellNameIcon(spell)
    local n, _, icon = GetSpellInfo(spell)
    if n then return n, icon end
    if type(spell) == "string" then return spell, "Interface\\Icons\\INV_Misc_QuestionMark" end
end
-- 這個職業目前要監控的技能（內建＋自己加的，扣掉關掉的；冷卻照自訂秒數）
local activeCache = {}
local function AllDefs(cls)
    local out, cu = {}, Custom(cls)
    for _, d in ipairs(RCD[cls] or {}) do
        local n, icon
        for _, id in ipairs(d.ids) do
            local a, b = SpellNameIcon(id)
            if a then n, icon = n or a, icon or b end
        end
        out[#out + 1] = { key = d.key, ids = d.ids, tree = d.tree, baseCd = d.cd, cd = cu.cd[d.key] or d.cd,
            name = n, icon = icon, off = cu.off[d.key] or nil }
    end
    for _, a in ipairs(cu.add) do
        local n, icon = SpellNameIcon(a.spell)
        out[#out + 1] = { key = a.key, spell = a.spell, cd = a.cd, baseCd = a.cd, name = n, icon = icon, custom = true }
    end
    return out
end
M.AllDefs = AllDefs
local function ActiveDefs(cls)
    if not activeCache[cls] then
        local out = {}
        for _, d in ipairs(AllDefs(cls)) do if not d.off and d.name then out[#out + 1] = d end end
        activeCache[cls] = out
    end
    return activeCache[cls]
end
-- 技能名稱 → 定義（每個職業一張表；同名不同職業不會搞混，例如德魯伊和薩滿的「復生」）
local cdByName = {}
local function CDDefs(cls)
    if not cdByName[cls] then
        local t = {}
        for _, d in ipairs(ActiveDefs(cls)) do
            for _, id in ipairs(d.ids or {}) do
                local n = GetSpellInfo(id)
                if n then t[n] = d end
            end
            if d.name then t[d.name] = d end
        end
        cdByName[cls] = t
    end
    return cdByName[cls]
end
M.CDDefs = CDDefs
-- 改了設定：重算
function CD:Changed()
    wipe(activeCache)
    wipe(cdByName)
    self:Layout()
    if M.Refresh then M:Refresh() end
end

local function CDState() return M.db.cdState end
-- 某人放了某技能：開始倒數
--   施放成功（cast）：一定重算（基本冷卻比他實際的長時，他提早放了）；5 秒內重複的紀錄不算
--   其他紀錄（上 BUFF、復活、召喚）：冷卻中就不理（同一次施法的後續紀錄）
function CD:Start(name, d, cast)
    local now = GetTime()
    local s = CDState()
    s[name] = s[name] or {}
    local cur = s[name][d.key]
    if cur and now - cur < 5 then return end
    if cur and not cast and now - cur < d.cd then return end
    s[name][d.key] = now
    self:Update()
end
-- 回傳 剩下秒數（0＝好了）、總長
function CD:Remain(m, d)
    local now = GetTime()
    if UnitIsUnit(m.unit, "player") and d.name then
        local start, dur = GetSpellCooldown(d.name)
        if start and dur and dur > 1.5 and start > 0 then return math.max(0, start + dur - now), dur end
        if start then return 0, d.cd end   -- 自己會這個技能：照遊戲的
    end
    local s = CDState()[m.name]
    local t = s and s[d.key]
    if not t then return 0, d.cd end
    local left = t + d.cd - now
    if left <= 0 or left > d.cd then
        s[d.key] = nil   -- 好了（或重開遊戲後時間對不上）就清掉
        return 0, d.cd
    end
    return left, d.cd
end

-- 戰鬥紀錄：隊友放了團隊技能
local CLEU_OK = { SPELL_CAST_SUCCESS = true, SPELL_RESURRECT = true, SPELL_SUMMON = true, SPELL_AURA_APPLIED = true }
function CD:OnCombatLog(event, srcName, spellName)
    if not CLEU_OK[event] or not srcName then return end
    local m = M.byName[srcName]
    if not m then return end
    local t = CDDefs(m.class)
    local d = t and t[spellName]
    if d then self:Start(m.name, d, event == "SPELL_CAST_SUCCESS") end
end

local function Clock(sec)
    sec = math.ceil(sec)
    if sec >= 60 then return format("%d:%02d", math.floor(sec / 60), sec % 60) end
    return tostring(sec)
end

local cdf
local CELL_W, CELL_H, ICON = 84, 16, 18
local function PerRow() return math.max(1, math.min(10, math.floor(tonumber(M.db.cdPerRow) or 5))) end
-- 玩家名字大小（8～18）；格子高度跟著字變高
local function NameSize() return math.max(8, math.min(18, math.floor(tonumber(M.db.cdFont) or 10))) end
local function CellH() return math.max(CELL_H, NameSize() + 6) end
function M:SetCDFont(n)
    self.db.cdFont = math.max(8, math.min(18, math.floor(tonumber(n) or 10)))
    CD:Layout()
end
function M:SetCDScale(v)
    v = math.max(0.5, math.min(2, math.floor((tonumber(v) or 1) * 100 + 0.5) / 100))
    self.db.cdScale = v
    if cdf then cdf:SetScale(v) end
end
function M:SetCDPerRow(n)
    self.db.cdPerRow = math.max(1, math.min(10, math.floor(tonumber(n) or 5)))
    CD:Layout()
end
local function BuildCD()
    cdf = CreateFrame("Frame", "DUIPlusRaidCD", UIParent)
    cdf:SetHeight(40)
    cdf:SetScale(M.db.cdScale or 1)
    -- Ctrl＋滾輪：縮放
    cdf:EnableMouseWheel(true)
    cdf:SetScript("OnMouseWheel", function(_, d)
        if not IsControlKeyDown() then return end
        M:SetCDScale((M.db.cdScale or 1) + d * 0.05)
        if M.Refresh then M:Refresh() end
    end)
    cdf:SetPoint("LEFT", UIParent, "LEFT", 20, 120)
    cdf:SetMovable(true)
    cdf:SetClampedToScreen(true)
    cdf:EnableMouse(true)
    cdf:RegisterForDrag("LeftButton")
    cdf:SetScript("OnDragStart", function(s) s:StartMoving() end)
    cdf:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local p, _, rp, x, y = s:GetPoint()
        M.db.cdPos = { p, rp, x, y }
    end)
    P.Skin(cdf, { 0.06, 0.06, 0.08, 0.7 })
    cdf.title = P.Text(cdf, 11, 0.09 * 1.6, 0.52 * 1.6, 0.82 * 1.2)
    cdf.title:SetPoint("TOPLEFT", 6, -4)
    cdf.title:SetText("團隊冷卻（拖曳移動、Ctrl＋滾輪縮放）")
    if M.db.cdPos then
        cdf:ClearAllPoints()
        cdf:SetPoint(M.db.cdPos[1], UIParent, M.db.cdPos[2], M.db.cdPos[3], M.db.cdPos[4])
    end
    cdf.heads, cdf.rows, cdf.cells = {}, {}, {}
    local acc = 0
    cdf:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.2 then return end
        acc = 0
        CD:Update()
    end)
end

local function Head(i)
    local h = cdf.heads[i]
    if not h then
        h = P.Text(cdf, 11)
        cdf.heads[i] = h
    end
    return h
end
local function Row(i)
    local r = cdf.rows[i]
    if not r then
        r = CreateFrame("Frame", nil, cdf)
        r:SetWidth(ICON)
        r:SetHeight(ICON)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetAllPoints()
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self)
            if not self.def then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.def.name or "?")
            GameTooltip:AddLine("基本冷卻 " .. Clock(self.def.cd) .. "（別人的天賦／雕紋縮短看不到，自己的準確）", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cdf.rows[i] = r
    end
    return r
end
local function Cell(i)
    local c = cdf.cells[i]
    if not c then
        c = CreateFrame("StatusBar", nil, cdf)
        c:SetWidth(CELL_W)
        c:SetHeight(CELL_H)
        c:SetStatusBarTexture(P.FLAT)
        c:SetMinMaxValues(0, 1)
        local bg = c:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture(P.FLAT)
        bg:SetVertexColor(0, 0, 0)
        bg:SetAlpha(0.6)
        bg:SetAllPoints()
        c.name = P.Text(c, 10)
        c.name:SetPoint("LEFT", 3, 0)
        c.name:SetWidth(CELL_W - 30)
        c.time = P.Text(c, 10)
        c.time:SetPoint("RIGHT", -2, 0)
        c.time:SetJustifyH("RIGHT")
        cdf.cells[i] = c
    end
    return c
end

-- 主天賦偵測到、而且不是那一系 → 不列（還沒偵測到的照列）
local function Eligible(m, d)
    if not d.tree then return true end
    local e = M.db.roster[m.name]
    local tree = e and e.ms and e.ms[2]
    return not tree or tree == d.tree
end

-- 依目前的隊伍重排（誰有哪些技能）
function CD:Layout()
    if not cdf then return end
    local PER_ROW = PerRow()
    cdf:SetWidth(math.max(ICON + 8 + PER_ROW * (CELL_W + 2), 220))
    self.items, self.groups = {}, {}
    local nh, nr, nc = 0, 0, 0
    local y = -18
    for _, cls in ipairs(CLASS_ORDER) do
        local defs = ActiveDefs(cls)
        local who = {}
        if defs then
            CDDefs(cls)
            for _, m in ipairs(M.members) do
                -- 沒勾的小隊不列（不是團隊時算第 1 隊）
                if m.class == cls and M:Counted(m, "cdGroups") then who[#who + 1] = m end
            end
        end
        if #who > 0 then
            local rowsOfClass = {}
            for _, d in ipairs(defs) do
                local list = {}
                for _, m in ipairs(who) do if Eligible(m, d) then list[#list + 1] = m end end
                if #list > 0 then rowsOfClass[#rowsOfClass + 1] = { d = d, list = list } end
            end
            if #rowsOfClass > 0 then
                nh = nh + 1
                local h = Head(nh)
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 6, y)
                h:SetText(ClassColor(cls) .. (CLS[cls] and CLS[cls].zh or cls) .. "|r")
                h:Show()
                y = y - 14
                for _, rd in ipairs(rowsOfClass) do
                    nr = nr + 1
                    local r = Row(nr)
                    r.def = rd.d
                    r.icon:SetTexture(rd.d.icon)
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", 6, y)
                    r:Show()
                    local lines = math.ceil(#rd.list / PER_ROW)
                    local g = { y = y, cells = {}, order = "" }
                    local fs, ch = NameSize(), CellH()
                    self.groups[#self.groups + 1] = g
                    for k, m in ipairs(rd.list) do
                        nc = nc + 1
                        local c = Cell(nc)
                        local cc = RAID_CLASS_COLORS[cls] or { r = 1, g = 1, b = 1 }
                        c:SetStatusBarColor(cc.r, cc.g, cc.b)
                        c:SetHeight(ch)
                        c.name:SetFont(STANDARD_TEXT_FONT, fs, "")
                        c.time:SetFont(STANDARD_TEXT_FONT, fs, "")
                        c.name:SetText(m.name)
                        c.m, c.d, c.k = m, rd.d, k
                        c:Show()
                        g.cells[k] = c
                        self.items[#self.items + 1] = c
                    end
                    y = y - math.max(ICON, lines * (ch + 2)) - 3
                end
            end
        end
    end
    for i = nh + 1, #cdf.heads do cdf.heads[i]:Hide() end
    for i = nr + 1, #cdf.rows do cdf.rows[i]:Hide() end
    for i = nc + 1, #cdf.cells do cdf.cells[i]:Hide() end
    cdf:SetHeight(-y + 4)
    self.empty = (nr == 0)
    self:Update()
end

function CD:Update()
    if not cdf then return end
    local show = M.db.cdShow and not self.empty and P.IsEnabled("raidtools")
    if not show then cdf:Hide() return end
    cdf:Show()
    for _, c in ipairs(self.items or {}) do
        local m, d = c.m, c.d
        local left, dur = self:Remain(m, d)
        c.left = left
        if not m.online then
            c.rank = 2
            c:SetValue(0)
            c:SetAlpha(0.35)
            c.time:SetText("離線")
        elseif left > 0 then
            c.rank = 1
            c:SetValue(1 - left / dur)   -- 冷卻中：慢慢長滿
            c:SetAlpha(0.45)
            c.time:SetText(Clock(left))
        else
            c.rank = 0
            c:SetValue(1)
            c:SetAlpha(1)
            c.time:SetText("")
        end
    end
    -- 每個技能那一行：好的排前面，冷卻中的照剩下時間，離線的最後；順序變了才重新擺
    local PER_ROW, ch = PerRow(), CellH()
    for _, g in ipairs(self.groups or {}) do
        local list = {}
        for _, c in ipairs(g.cells) do list[#list + 1] = c end
        table.sort(list, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            if a.rank == 1 and math.abs(a.left - b.left) > 0.5 then return a.left < b.left end
            return a.k < b.k
        end)
        local keys = {}
        for i, c in ipairs(list) do keys[i] = c.k end
        local order = table.concat(keys, ",")
        if order ~= g.order then
            g.order = order
            for i, c in ipairs(list) do
                local col, line = (i - 1) % PER_ROW, math.floor((i - 1) / PER_ROW)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", 6 + ICON + 4 + col * (CELL_W + 2), g.y - 1 - line * (ch + 2))
            end
        end
        g.list = list
    end
end

function M:SetCDShown(v)
    self.db.cdShow = v and true or false
    if v and not cdf then BuildCD() end
    CD:Layout()
end

-- 「冷卻技能」分頁：選職業 → 列出要監控的技能，可以關掉、改秒數、加自己的、恢復預設
function M:SetCDOff(cls, key, off)
    Custom(cls).off[key] = off and true or nil
    CD:Changed()
end
function M:SetCDTime(cls, key, sec)
    sec = tonumber(sec)
    if not sec or sec < 1 then return false end
    local cu = Custom(cls)
    for _, a in ipairs(cu.add) do
        if a.key == key then a.cd = sec CD:Changed() return true end
    end
    for _, d in ipairs(RCD[cls] or {}) do
        if d.key == key then cu.cd[key] = (sec ~= d.cd) and sec or nil end
    end
    CD:Changed()
    return true
end
-- spell：技能編號或名稱
function M:AddCDSpell(cls, spell, sec)
    spell = strtrim(tostring(spell or ""))
    sec = tonumber(sec)
    if spell == "" then P.Print("請填技能名稱或編號。") return false end
    if not sec or sec < 1 then P.Print("請填冷卻秒數。") return false end
    spell = tonumber(spell) or spell
    if type(spell) == "number" and not GetSpellInfo(spell) then P.Print("找不到技能編號 " .. spell .. "。") return false end
    local name = SpellNameIcon(spell)
    for _, d in ipairs(AllDefs(cls)) do
        if d.name == name then P.Print("「" .. name .. "」已經在清單裡了。") return false end
    end
    local cu = Custom(cls)
    cu.add[#cu.add + 1] = { key = "c:" .. tostring(spell), spell = spell, cd = sec }
    CD:Changed()
    return true
end
function M:RemoveCDSpell(cls, key)
    local cu = Custom(cls)
    for i, a in ipairs(cu.add) do
        if a.key == key then table.remove(cu.add, i) break end
    end
    CD:Changed()
end
function M:ResetCDClass(cls)
    M.db.cdCustom[cls] = nil
    CD:Changed()
end

local cdRowN = 0
function M.BuildCDPage(pg)
    pg.cls = M.db.cdPageClass or "SHAMAN"
    pg.clsBtns = {}
    for i, cls in ipairs(CLASS_ORDER) do
        local c = RAID_CLASS_COLORS[cls] or { r = 1, g = 1, b = 1 }
        local b = P.Button(pg, CLS[cls].zh, 56, 22, function()
            pg.cls = cls
            M.db.cdPageClass = cls
            M:Refresh()
        end)
        b.text:SetTextColor(c.r, c.g, c.b)
        b:SetPoint("TOPLEFT", (i - 1) * 59, -4)
        pg.clsBtns[cls] = b
    end
    pg.scale = P.Slider(pg, "冷卻監控框大小", 50, 200, 5, function() return math.floor((M.db.cdScale or 1) * 100 + 0.5) end,
        function(v) M:SetCDScale(v / 100) end, "%d%%")
    pg.scale:SetPoint("TOPLEFT", 0, -32)
    pg.scale:SetWidth(200)
    pg.perRow = P.Slider(pg, "每行幾格", 1, 10, 1, function() return PerRow() end, function(v) M:SetCDPerRow(v) end)
    pg.perRow:SetPoint("TOPLEFT", 220, -32)
    pg.perRow:SetWidth(150)
    pg.font = P.Slider(pg, "玩家名字大小", 8, 18, 1, function() return NameSize() end, function(v) M:SetCDFont(v) end)
    pg.font:SetPoint("TOPLEFT", 400, -32)
    pg.font:SetWidth(160)
    GroupChecks(pg, -73, "cdGroups")
    local note = P.Text(pg, 11, 0.6, 0.6, 0.6)
    note:SetPoint("TOPLEFT", 0, -98)
    note:SetWidth(590)
    note:SetText("勾著的小隊裡有這個職業，就會在冷卻監控框列出這裡勾著的技能（小隊勾選跟 BUFF 檢查分開；全不選＝冷卻框收起來）。秒數改完按 Enter。別人的冷卻照這裡的秒數算，自己的照遊戲。框上 Ctrl＋滾輪也能縮放。")
    pg.list = List(pg, 24, function(parent)
        cdRowN = cdRowN + 1
        local r = CreateFrame("Frame", nil, parent)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetWidth(20)
        r.icon:SetHeight(20)
        r.icon:SetPoint("LEFT", 4, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.name = P.Text(r, 12)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetWidth(250)
        r.sec = CreateFrame("EditBox", "DUIPlusRTCdSec" .. cdRowN, r, "InputBoxTemplate")
        r.sec:SetWidth(50)
        r.sec:SetHeight(20)
        r.sec:SetAutoFocus(false)
        r.sec:SetNumeric(true)
        r.sec:SetMaxLetters(5)
        r.sec:SetPoint("LEFT", 296, 0)
        local function Save(self)
            if not r.def then return end
            if not M:SetCDTime(pg.cls, r.def.key, self:GetText()) then self:SetText(tostring(r.def.cd)) end
        end
        r.sec:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        r.sec:SetScript("OnEditFocusLost", Save)
        r.sec:SetScript("OnEscapePressed", function(self) self:SetText(tostring(r.def and r.def.cd or "")) self:ClearFocus() end)
        r.secL = P.Text(r, 11, 0.7, 0.7, 0.7)
        r.secL:SetPoint("LEFT", r.sec, "RIGHT", 4, 0)
        r.btn = P.Button(r, "", 90, 20, function()
            local d = r.def
            if not d then return end
            if d.custom then M:RemoveCDSpell(pg.cls, d.key) else M:SetCDOff(pg.cls, d.key, not d.off) end
        end)
        r.btn:SetPoint("LEFT", 400, 0)
        r.btn.tip = "內建技能：開／關監控　自己加的：刪除"
        return r
    end)
    pg.list.sf:SetPoint("TOPLEFT", 0, -116)
    pg.list.sf:SetPoint("BOTTOMRIGHT", -24, 40)
    -- 新增
    local al = P.Text(pg, 12)
    al:SetPoint("BOTTOMLEFT", 0, 12)
    al:SetText("新增技能")
    local sp = CreateFrame("EditBox", "DUIPlusRTCdAddSpell", pg, "InputBoxTemplate")
    sp:SetWidth(170)
    sp:SetHeight(20)
    sp:SetAutoFocus(false)
    sp:SetPoint("LEFT", al, "RIGHT", 10, 0)
    sp:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local sl = P.Text(pg, 11, 0.7, 0.7, 0.7)
    sl:SetPoint("LEFT", sp, "RIGHT", 6, 0)
    sl:SetText("冷卻")
    local ss = CreateFrame("EditBox", "DUIPlusRTCdAddSec", pg, "InputBoxTemplate")
    ss:SetWidth(46)
    ss:SetHeight(20)
    ss:SetAutoFocus(false)
    ss:SetNumeric(true)
    ss:SetMaxLetters(5)
    ss:SetPoint("LEFT", sl, "RIGHT", 8, 0)
    ss:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local sl2 = P.Text(pg, 11, 0.7, 0.7, 0.7)
    sl2:SetPoint("LEFT", ss, "RIGHT", 4, 0)
    sl2:SetText("秒")
    local function Add()
        if M:AddCDSpell(pg.cls, sp:GetText(), ss:GetText()) then
            sp:SetText("")
            ss:SetText("")
            sp:ClearFocus()
            ss:ClearFocus()
        end
    end
    sp:SetScript("OnEnterPressed", Add)
    ss:SetScript("OnEnterPressed", Add)
    local add = P.Button(pg, "加入", 56, 22, Add)
    add:SetPoint("LEFT", sl2, "RIGHT", 8, 0)
    add.tip = "填技能編號最準（例如 34477）；填名稱的話，別人放了同名技能也會算"
    local reset = P.Button(pg, "恢復預設", 80, 22, function() M:ResetCDClass(pg.cls) end)
    reset:SetPoint("BOTTOMRIGHT", 0, 10)
    reset.tip = "這個職業的技能恢復成內建清單（自己加的會刪掉）"
end

function M.RefreshCDPage(pg)
    for cls, b in pairs(pg.clsBtns) do b:SetActive(cls == pg.cls) end
    pg.scale:Refresh()
    pg.perRow:Refresh()
    pg.font:Refresh()
    for _, cb in ipairs(pg.groups) do cb:Refresh() end
    local defs = AllDefs(pg.cls)
    pg.list:Set(#defs, function(r, i)
        local d = defs[i]
        r.def = d
        r.icon:SetTexture(d.icon)
        r.icon:SetDesaturated(d.off and true or false)
        local extra = ""
        if d.custom then extra = " |cff66b3ff(自訂)|r"
        elseif d.tree then extra = " |cff888888(" .. CLS[pg.cls].trees[d.tree] .. "天賦才列)|r" end
        r.name:SetText((d.off and "|cff777777" or "") .. (d.name or "?") .. (d.off and "|r" or "") .. extra)
        if not r.sec:HasFocus() then r.sec:SetText(tostring(d.cd)) end
        local base = (not d.custom and d.cd ~= d.baseCd) and ("秒（預設 " .. d.baseCd .. "）") or "秒"
        r.secL:SetText(base)
        if d.custom then
            r.btn.text:SetText("刪除")
            r.btn:SetActive(false)
        else
            r.btn.text:SetText(d.off and "已關閉" or "監控中")
            r.btn:SetActive(not d.off)
        end
    end)
end
------------------------------------------------------------
-- 事件
------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "RAID_ROSTER_UPDATE" or event == "PARTY_MEMBERS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        M:ScanMembers()
        -- 新進來的人自動偵測（鎖定時不動）
        if not M.db.locked then
            for _, m in ipairs(M.members) do
                local e = M.db.roster[m.name]
                if not (e and e.detected) then M:Queue(m.name) end
            end
        end
    elseif event == "READY_CHECK" then
        M:ScanMembers()
        RcStart(a1)
    elseif event == "READY_CHECK_CONFIRM" then
        local name = a1 and UnitName(a1)
        if name then rc.result[name] = a2 and "ready" or "notready" end
    elseif event == "READY_CHECK_FINISHED" then
        RcFinish()
    elseif event == "INSPECT_TALENT_READY" then
        M:OnInspectReady()
    elseif event == "CHAT_MSG_SYSTEM" then
        M:OnSystem(a1)
        return
    elseif event == "LOOT_OPENED" then
        M:OnLootOpened()
    elseif event == "CHAT_MSG_RAID" or event == "CHAT_MSG_RAID_LEADER" or event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" then
        M:OnBid(a1, a2)
        return
    end
    if event == "RAID_ROSTER_UPDATE" or event == "PARTY_MEMBERS_CHANGED" or event == "PLAYER_ENTERING_WORLD" or event == "INSPECT_TALENT_READY" then
        CD:Layout()
    end
    M:Refresh()
end)
-- 戰鬥紀錄（3.3.5：參數直接跟在事件後面）
local cleu = CreateFrame("Frame")
cleu:SetScript("OnEvent", function(_, _, _, sub, _, srcName, _, _, _, _, _, spellName)
    CD:OnCombatLog(sub, srcName, spellName)
end)

function M:Init()
    self.db.roster = self.db.roster or {}
    self.db.changed = self.db.changed or {}
    self.db.cdState = self.db.cdState or {}
    self.db.loot = self.db.loot or {}
    self.db.cdCustom = self.db.cdCustom or {}
    self.db.tankOrder = self.db.tankOrder or {}
    self.db.cdGroups = self.db.cdGroups or {}   -- [小隊] = false：冷卻監控不看這一隊
    if not self.db.buffGroups then              -- [小隊] = false：BUFF 檢查不看這一隊（以前兩個共用，第一次照舊的複製）
        self.db.buffGroups = {}
        for g, v in pairs(self.db.cdGroups) do self.db.buffGroups[g] = v end
    end
    self.db.tankIcons = self.db.tankIcons or { 6, 4, 5, 3 }   -- 主坦方塊、副坦三角、月亮、菱形
end

function M:Enable()
    for _, e in ipairs({ "RAID_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "PLAYER_ENTERING_WORLD", "READY_CHECK",
        "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "INSPECT_TALENT_READY", "CHAT_MSG_SYSTEM", "LOOT_OPENED",
        "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "RAID_TARGET_UPDATE" }) do
        ev:RegisterEvent(e)
    end
    cleu:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    if not self.mm then
        self.mm = P.MinimapButton("raidtools", "Interface\\Icons\\Ability_Warrior_RallyingCry", "團隊助手",
            { "左鍵：打開團隊助手", "就位確認、開怪倒數、BUFF 檢查、主副天賦、拍賣 roll" }, function() M:Toggle() end, 250)
    end
    self:ScanMembers()
    if self.db.cdShow then self:SetCDShown(true) end
end

function M:Disable()
    ev:UnregisterAllEvents()
    cleu:UnregisterAllEvents()
    CD:Update()
    insp:Hide()
    if win then win:Hide() end
end

SLASH_DUIPLUSRT1 = "/rtool"
SlashCmdList.DUIPLUSRT = function(msg)
    msg = strtrim(msg or "")
    local n = tonumber(msg:match("^pull%s*(%d*)$") or "")
    if msg:match("^pull") then M:Pull(n or M.db.pull) return end
    if msg == "rc" then M:ReadyCheck() return end
    if msg == "cd" then M:SetCDShown(not M.db.cdShow) return end
    if msg == "tank" then M:MarkTanks() return end
    M:Toggle()
end
