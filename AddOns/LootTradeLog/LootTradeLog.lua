------------------------------------------------------------
-- 拾取交易紀錄（/lt）
--   拾取：隊伍／團隊裡「要擲骰」或「隊長分配」的物品（品質達到拾取門檻的）
--         記下：時間、地點、哪隻怪掉的、誰拿到（擲骰贏／分配／全部放棄）、每個人擲了多少
--         BOSS 掉落和小怪掉落分開：BOSS 分頁每次擊殺一行（王的名字＋自己拿到的紋章數），底下列牠掉的物品
--   交易：每一次完成的交易（對象、給出去的物品和金錢、拿到的物品和金錢）
--   紀錄存在 LootTradeLogDB（全帳號共用），各保留最近 1000 筆
------------------------------------------------------------
local ADDON = ...
local MAX_KEEP = 1000

local DB
local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff[拾取交易紀錄]|r " .. tostring(msg)) end

------------------------------------------------------------
-- 遊戲訊息格式 → 比對樣式（%s＝文字、%d＝數字；支援 %1$s 這種有編號的寫法）
------------------------------------------------------------
local function Pattern(fmt)
    if not fmt then return end
    local p = fmt:gsub("%%%d+%$s", "\001"):gsub("%%%d+%$d", "\002"):gsub("%%s", "\001"):gsub("%%d", "\002")
    p = p:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
    return "^" .. p .. "$"
end
-- 把比對到的東西分成：物品連結、數字、玩家名字
local function Classify(...)
    local item, num, who
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v:find("|Hitem:", 1, true) then item = v
        elseif v:match("^%d+$") then num = tonumber(v)
        else who = v end
    end
    return item, num, who
end

local ME = UnitName("player")
local LOOT_FORMATS = {
    { key = "LOOT_ROLL_ROLLED_NEED", kind = "roll", roll = "需求" },
    { key = "LOOT_ROLL_ROLLED_GREED", kind = "roll", roll = "貪婪" },
    { key = "LOOT_ROLL_ROLLED_DE", kind = "roll", roll = "分解" },
    { key = "LOOT_ROLL_YOU_WON", kind = "won", self = true },
    { key = "LOOT_ROLL_WON", kind = "won" },
    { key = "LOOT_ROLL_ALL_PASSED", kind = "allpass" },
    { key = "LOOT_ROLL_PASSED_SELF", kind = "pass", self = true },
    { key = "LOOT_ROLL_PASSED", kind = "pass" },
    { key = "LOOT_ITEM_SELF_MULTIPLE", kind = "loot", self = true },
    { key = "LOOT_ITEM_SELF", kind = "loot", self = true },
    { key = "LOOT_ITEM_MULTIPLE", kind = "loot" },
    { key = "LOOT_ITEM", kind = "loot" },
}
for _, f in ipairs(LOOT_FORMATS) do f.pat = Pattern(_G[f.key]) end

------------------------------------------------------------
-- 拾取紀錄
------------------------------------------------------------
local pending = {}       -- [物品連結] = 正在擲骰的那一筆
local recentWin = {}     -- [物品連結..得主] = 時間（擲骰贏了之後的「獲得戰利品」不要重複記）
local lastSource, lastSourceT  -- 最近打死的怪／打開的屍體
local function ItemQuality(link)
    local q = select(3, GetItemInfo(link))
    if q then return q end
    local hex = link:match("|c(%x%x%x%x%x%x%x%x)")
    for i = 0, 7 do
        local c = ITEM_QUALITY_COLORS[i]
        if c and c.hex and hex and c.hex:lower():find(hex:lower(), 1, true) then return i end
    end
    return 0
end
local function InGroup() return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0 end
local function Threshold()
    local t = GetLootThreshold and GetLootThreshold() or 2
    return math.max(2, t or 2)
end
local function ClassOf(name)
    if name == ME then return select(2, UnitClass("player")) end
    if GetNumRaidMembers() > 0 then
        for i = 1, GetNumRaidMembers() do
            local n, _, _, _, _, cls = GetRaidRosterInfo(i)
            if n == name then return cls end
        end
    end
    for i = 1, GetNumPartyMembers() do
        if UnitName("party" .. i) == name then return select(2, UnitClass("party" .. i)) end
    end
end
local lastSourceSure     -- lastSource 是自己打開屍體看到的（比較準）
local function Source()
    if lastSource and GetTime() - (lastSourceT or 0) < 300 then return lastSource end
end
local function Push(list, e)
    table.insert(list, e)
    while #list > MAX_KEEP do table.remove(list, 1) end
end
local function ItemID(link) return tonumber(link and link:match("|Hitem:(%d+)")) end
-- 比對同一件物品：只看物品編號＋隨機屬性（屍體上的連結和聊天訊息裡的連結，後面的獨特碼／等級常常不一樣）
local function ItemKey(link)
    if not link then return end
    local id, suffix = link:match("item:(%-?%d+):%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:(%-?%d*)")
    if id then return id .. ":" .. (suffix ~= "" and suffix or "0") end
    return ItemID(link) and tostring(ItemID(link)) .. ":0" or link
end

------------------------------------------------------------
-- BOSS：DBM 擊殺通知、遊戲標成首領的怪（骷髏等級／首領頭像）、拿到紋章時剛死的那隻
--   認得的王記在 DB.bosses；之後牠一死就算一次擊殺
--   紋章（牌子）不列成物品，算在那次擊殺上（自己拿到幾個）
------------------------------------------------------------
local EMBLEMS = { [40752] = true, [40753] = true, [45624] = true, [47241] = true, [49426] = true }
local lastKill            -- 最近一次擊殺（DB.kills 裡的那一筆）
local lastKillT = 0
local killSeq = 0
local function LearnBoss(name)
    if name and name ~= "" then DB.bosses[name] = true end
end
local function RecordKill(name)
    if not name then return end
    LearnBoss(name)
    -- 同一隻王 2 分鐘內重複的通知（DBM＋死亡紀錄）只算一次
    if lastKill and lastKill.name == name and GetTime() - lastKillT < 120 then return lastKill end
    killSeq = killSeq + 1
    lastKill = { id = time() .. "-" .. killSeq, t = time(), name = name, zone = GetRealZoneText() or "", emblems = {} }
    lastKillT = GetTime()
    Push(DB.kills, lastKill)
    if LootTradeLogFrame and LootTradeLogFrame:IsShown() then LootTradeLogFrame.Refresh() end
    return lastKill
end
local function IsBossUnit(u)
    if not UnitExists(u) or UnitIsPlayer(u) or UnitPlayerControlled(u) then return false end
    return UnitClassification(u) == "worldboss"
end
-- 這件物品是不是王掉的：來源是認得的王 → 是；自己打開的屍體不是王 → 不是；
--   剛打完王（10 分鐘內）的史詩 → 算王的（團隊分配常常拖很久）
local function KillFor(link)
    local src = Source()
    if src and DB.bosses[src] then
        if lastKill and lastKill.name == src then return lastKill end
        return RecordKill(src)
    end
    if src and lastSourceSure then return nil end
    if lastKill and GetTime() - lastKillT < 600 and ItemQuality(link) >= 4 then return lastKill end
end
-- 自己拿到紋章：算在最近的擊殺；沒有的話把剛死的那隻當成王
local function AddEmblem(id, n)
    local k = (lastKill and GetTime() - lastKillT < 300) and lastKill or RecordKill(Source())
    if not k then return end
    k.emblems[id] = (k.emblems[id] or 0) + (n or 1)
    if LootTradeLogFrame and LootTradeLogFrame:IsShown() then LootTradeLogFrame.Refresh() end
end

local function Refresh()
    if LootTradeLogFrame and LootTradeLogFrame:IsShown() then LootTradeLogFrame.Refresh() end
end
-- 一看到掉落（打開屍體、開始擲骰）就先記一筆「等待分配」，馬上顯示；分配／擲骰結束再填得主
--   e.open＝還沒分配完
local function NewEntry(link)
    local k = KillFor(link)
    local e = { t = time(), zone = GetRealZoneText() or "", source = k and k.name or Source(), item = link, rolls = {},
        group = GetNumRaidMembers() > 0 and "團隊" or "隊伍", kill = k and k.id, open = true }
    Push(DB.loot, e)
    Refresh()
    return e
end
-- 還在等分配的同一件物品（同時掉兩件一樣的，照順序配）
local function Waiting(link)
    local key = ItemKey(link)
    for i = #DB.loot, math.max(1, #DB.loot - 60), -1 do
        local e = DB.loot[i]
        if e.open and ItemKey(e.item) == key and time() - e.t < 3600 then
            local first = e
            for j = i - 1, math.max(1, #DB.loot - 60), -1 do
                local x = DB.loot[j]
                if x.open and ItemKey(x.item) == key and time() - x.t < 3600 then first = x end
            end
            return first
        end
    end
end
local function Finish(e, winner, method)
    e.winner, e.method, e.open = winner, method, nil
    e.class = winner and ClassOf(winner)
    if winner then recentWin[ItemKey(e.item) .. winner] = GetTime() end
    Refresh()
end

local function OnLoot(msg)
    if not InGroup() then return end
    for _, f in ipairs(LOOT_FORMATS) do
        if f.pat then
            local caps = { msg:match(f.pat) }
            if #caps > 0 then
                local item, num, who = Classify(unpack(caps))
                if f.self then who = ME end
                if not item then return end
                -- 紋章：不列成物品，自己拿到的算在那隻王上
                if EMBLEMS[ItemID(item)] then
                    if f.kind == "loot" and who == ME then AddEmblem(ItemID(item), num) end
                    return
                end
                local ik = ItemKey(item)
                if f.kind == "roll" or f.kind == "pass" then
                    local e = pending[ik] or Waiting(item) or NewEntry(item)
                    pending[ik] = e
                    if f.kind == "roll" then
                        table.insert(e.rolls, { who = who, roll = num, kind = f.roll, class = ClassOf(who) })
                    else
                        table.insert(e.rolls, { who = who, kind = "放棄", class = ClassOf(who) })
                    end
                    Refresh()
                elseif f.kind == "won" then
                    local e = pending[ik] or Waiting(item) or NewEntry(item)
                    pending[ik] = nil
                    Finish(e, who, "擲骰")
                elseif f.kind == "allpass" then
                    local e = pending[ik] or Waiting(item) or NewEntry(item)
                    pending[ik] = nil
                    Finish(e, nil, "全部放棄")
                elseif f.kind == "loot" then
                    -- 擲骰贏了之後也會有一行「獲得戰利品」：已經記過就跳過
                    local k = ik .. (who or "")
                    if recentWin[k] and GetTime() - recentWin[k] < 30 then return end
                    local e = Waiting(item)
                    if not e then
                        if ItemQuality(item) < Threshold() then return end
                        e = NewEntry(item)
                    end
                    Finish(e, who, (GetLootMethod and GetLootMethod() == "master") and "分配" or "拾取")
                end
                return
            end
        end
    end
end

-- 最近 2 分鐘內已經記了幾筆這件物品（開始擲骰比打開屍體先到時，擲骰那邊已經先記了）
local function RecentCount(link)
    local key, n = ItemKey(link), 0
    for i = #DB.loot, math.max(1, #DB.loot - 60), -1 do
        local e = DB.loot[i]
        if time() - e.t < 120 and ItemKey(e.item) == key then n = n + 1 end
    end
    return n
end

-- 自己打開屍體：品質夠的物品先列出來（同一個屍體重開不重複）
--   已經有紀錄的（擲骰先開始、或換了目標再開一次）不再多記：同一件物品只補多出來的件數
local openedCorpse = {}
local function OnLootOpened()
    if not InGroup() then return end
    local key = (UnitGUID and UnitGUID("target")) or (Source() or "?")
    openedCorpse[key] = openedCorpse[key] or {}
    local seen = openedCorpse[key]
    local count = {}
    for i = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local link = GetLootSlotLink(i)
        local q = link and select(4, GetLootSlotInfo(i))
        if link and q and q >= Threshold() and not EMBLEMS[ItemID(link)] then
            count[link] = (count[link] or 0) + 1
            if count[link] > (seen[link] or 0) then
                seen[link] = count[link]
                if count[link] > RecentCount(link) then NewEntry(link) end
            end
        end
    end
end
------------------------------------------------------------
-- 交易紀錄
------------------------------------------------------------
local trade
local function Snapshot()
    if not trade then return end
    trade.give, trade.get = {}, {}
    for i = 1, 7 do
        local link = GetTradePlayerItemLink(i)
        if link then
            local _, _, n = GetTradePlayerItemInfo(i)
            trade.give[#trade.give + 1] = { item = link, n = n or 1 }
        end
        local tl = GetTradeTargetItemLink(i)
        if tl then
            local _, _, n = GetTradeTargetItemInfo(i)
            trade.get[#trade.get + 1] = { item = tl, n = n or 1 }
        end
    end
    trade.giveMoney = GetPlayerTradeMoney() or 0
    trade.getMoney = GetTargetTradeMoney() or 0
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:RegisterEvent("START_LOOT_ROLL")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
ev:RegisterEvent("TRADE_SHOW")
ev:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
ev:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
ev:RegisterEvent("TRADE_MONEY_CHANGED")
ev:RegisterEvent("TRADE_ACCEPT_UPDATE")
ev:RegisterEvent("UI_INFO_MESSAGE")
ev:RegisterEvent("UI_ERROR_MESSAGE")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
ev:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, a1, a2, a3, a4, a5, a6, a7, a8)
    if event == "ADDON_LOADED" then
        if a1 == ADDON then
            LootTradeLogDB = LootTradeLogDB or {}
            DB = LootTradeLogDB
            DB.loot = DB.loot or {}
            DB.trade = DB.trade or {}
            DB.kills = DB.kills or {}
            DB.bosses = DB.bosses or {}
            -- 清掉以前留下的重複：還在「等待分配」、但 2 分鐘內同一件物品已經有分配好的那筆
            for i = #DB.loot, 1, -1 do
                local e = DB.loot[i]
                if e.open then
                    local key = ItemKey(e.item)
                    for j = math.max(1, i - 40), math.min(#DB.loot, i + 40) do
                        local x = DB.loot[j]
                        if j ~= i and not x.open and math.abs((x.t or 0) - (e.t or 0)) < 120 and ItemKey(x.item) == key then
                            table.remove(DB.loot, i)
                            break
                        end
                    end
                end
            end
            ME = UnitName("player")
            -- /reload 後接回最近一次擊殺（還在分裝備）
            local k = DB.kills[#DB.kills]
            if k and time() - k.t < 600 then lastKill, lastKillT = k, GetTime() - (time() - k.t) end
        end
        return
    end
    if not DB then return end
    if event == "PLAYER_LOGIN" then
        -- DBM 打死王的通知（有裝 DBM 才有）
        if DBM and DBM.RegisterCallback then
            DBM:RegisterCallback("kill", function(_, mod)
                local name = mod and ((mod.combatInfo and mod.combatInfo.name) or (mod.localization and mod.localization.general and mod.localization.general.name))
                if name and InGroup() then RecordKill(name) end
            end)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if IsBossUnit("target") then LearnBoss(UnitName("target")) end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        if IsBossUnit("mouseover") then LearnBoss(UnitName("mouseover")) end
    elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        for i = 1, 4 do
            local u = "boss" .. i
            if UnitExists(u) and not UnitIsPlayer(u) then LearnBoss(UnitName(u)) end
        end
    elseif event == "CHAT_MSG_LOOT" then
        OnLoot(a1)
    elseif event == "START_LOOT_ROLL" then
        local link = GetLootRollItemLink and GetLootRollItemLink(a1)
        if link and not EMBLEMS[ItemID(link)] and not pending[ItemKey(link)] then pending[ItemKey(link)] = Waiting(link) or NewEntry(link) end
    elseif event == "LOOT_OPENED" then
        if UnitExists("target") and UnitIsDead("target") and not UnitIsPlayer("target") then
            lastSource, lastSourceT, lastSourceSure = UnitName("target"), GetTime(), true
            if IsBossUnit("target") and InGroup() then RecordKill(lastSource) end
        end
        OnLootOpened()
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        -- 3.3.5：時間, 事件, 來源GUID, 來源名, 來源旗標, 目標GUID, 目標名, 目標旗標
        if a2 == "UNIT_DIED" and a8 and bit.band(a8, 0x400) == 0 and bit.band(a8, 0x40) ~= 0 and InGroup() then
            lastSource, lastSourceT, lastSourceSure = a7, GetTime(), false   -- 敵對的 NPC 死了
            if a7 and DB.bosses[a7] then RecordKill(a7) end
        end
    elseif event == "TRADE_SHOW" then
        trade = { t = time(), who = UnitName("NPC") or "?", zone = GetRealZoneText() or "" }
        trade.class = UnitExists("NPC") and select(2, UnitClass("NPC")) or nil
        Snapshot()
    elseif event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED" or event == "TRADE_MONEY_CHANGED" then
        if TradeFrame and TradeFrame:IsShown() then Snapshot() end
    elseif event == "TRADE_ACCEPT_UPDATE" then
        -- 有人按下「交易」：把這一刻的內容另存（交易完成時交易欄可能已經被清空）
        if trade and TradeFrame and TradeFrame:IsShown() then
            Snapshot()
            trade.locked = { give = trade.give, get = trade.get, giveMoney = trade.giveMoney, getMoney = trade.getMoney }
        end
    elseif event == "UI_INFO_MESSAGE" or event == "UI_ERROR_MESSAGE" then
        if a1 == ERR_TRADE_COMPLETE and trade then
            if trade.locked then
                trade.give, trade.get = trade.locked.give, trade.locked.get
                trade.giveMoney, trade.getMoney = trade.locked.giveMoney, trade.locked.getMoney
                trade.locked = nil
            end
            Push(DB.trade, trade)
            if LootTradeLogFrame and LootTradeLogFrame:IsShown() then LootTradeLogFrame.Refresh() end
            trade = nil
        elseif a1 == ERR_TRADE_CANCELLED then
            trade = nil
        end
    end
end)

------------------------------------------------------------
-- 視窗
------------------------------------------------------------
local ROWS, ROWH = 14, 30
local f, rows, tab, scroll, zoneOnly = nil, {}, "boss", 0, false

local function Money(c)
    c = c or 0
    if c == 0 then return "" end
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = "|cffffd700" .. g .. "金|r" end
    if s > 0 then out[#out + 1] = "|cffc7c7cf" .. s .. "銀|r" end
    if cp > 0 then out[#out + 1] = "|cffeda55f" .. cp .. "銅|r" end
    return table.concat(out, " ")
end
local function ColorName(name, cls)
    if not name then return "|cff888888—|r" end
    local c = cls and RAID_CLASS_COLORS[cls]
    if c then return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) end
    return name
end
-- 滑鼠提示用：需求／貪婪／分解各一組（分數高到低），最後是放棄
local ROLL_KINDS = { "需求", "貪婪", "分解", "放棄" }
local function RollGroups(e)
    local by, out = {}, {}
    for _, x in ipairs(e.rolls or {}) do
        by[x.kind] = by[x.kind] or { kind = x.kind }
        table.insert(by[x.kind], x)
    end
    for _, k in ipairs(ROLL_KINDS) do
        local l = by[k]
        if l then
            table.sort(l, function(a, b) return (a.roll or -1) > (b.roll or -1) end)
            out[#out + 1] = l
        end
    end
    return out
end
local function Items(list)
    local out = {}
    for _, x in ipairs(list or {}) do out[#out + 1] = x.item .. ((x.n or 1) > 1 and ("x" .. x.n) or "") end
    return table.concat(out, " ")
end

-- 紋章：「[圖]x2 [圖]x1」
local function EmblemText(k, size)
    local out = {}
    for id, n in pairs(k.emblems or {}) do
        out[#out + 1] = "|T" .. (GetItemIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark") .. ":" .. (size or 16) .. "|t x" .. n
    end
    table.sort(out)
    return table.concat(out, "  ")
end

-- 目前分頁要列的東西（新的在上面）
--   boss：每次擊殺一行標題（王的名字＋紋章），底下是那隻王掉的物品
--   trash：不是王掉的物品；trade：交易
local function List()
    local out = {}
    local zone = GetRealZoneText()
    local function inZone(x) return not zoneOnly or x.zone == zone end
    if tab == "trade" then
        for i = #DB.trade, 1, -1 do if inZone(DB.trade[i]) then out[#out + 1] = DB.trade[i] end end
        return out
    end
    local byKill, killIds = {}, {}
    for _, k in ipairs(DB.kills) do killIds[k.id] = true end
    for i = #DB.loot, 1, -1 do
        local e = DB.loot[i]
        if not EMBLEMS[ItemID(e.item) or 0] and inZone(e) then
            if e.kill and killIds[e.kill] then
                byKill[e.kill] = byKill[e.kill] or {}
                table.insert(byKill[e.kill], e)
            elseif tab == "trash" then
                out[#out + 1] = e
            end
        end
    end
    if tab == "boss" then
        for i = #DB.kills, 1, -1 do
            local k = DB.kills[i]
            if inZone(k) then
                out[#out + 1] = { head = k, n = #(byKill[k.id] or {}) }
                for _, e in ipairs(byKill[k.id] or {}) do out[#out + 1] = e end
            end
        end
    end
    return out
end

local function Build()
    f = CreateFrame("Frame", "LootTradeLogFrame", UIParent)
    f:SetWidth(720)
    f:SetHeight(ROWS * ROWH + 110)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.06, 0.07, 0.09, 0.95)
    f:SetBackdropBorderColor(0.3, 0.5, 0.8, 1)
    tinsert(UISpecialFrames, "LootTradeLogFrame")
    f:Hide()

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("拾取交易紀錄")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    local function Tab(text, key, x)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetWidth(100)
        b:SetHeight(22)
        b:SetPoint("TOPLEFT", x, -38)
        b:SetText(text)
        b:SetScript("OnClick", function() tab = key scroll = 0 f.Refresh() end)
        return b
    end
    f.tBoss = Tab("BOSS 掉落", "boss", 14)
    f.tTrash = Tab("小怪掉落", "trash", 118)
    f.tTrade = Tab("交易紀錄", "trade", 222)

    local zbox = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    zbox:SetWidth(24)
    zbox:SetHeight(24)
    zbox:SetPoint("TOPLEFT", 334, -37)
    local zl = zbox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    zl:SetPoint("LEFT", zbox, "RIGHT", 2, 0)
    zl:SetText("只看目前地區（這場副本）")
    zbox:SetScript("OnClick", function(self) zoneOnly = self:GetChecked() and true or false scroll = 0 f.Refresh() end)

    local clear = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clear:SetWidth(90)
    clear:SetHeight(22)
    clear:SetPoint("TOPRIGHT", -34, -38)
    clear:SetText("清除紀錄")
    clear:SetScript("OnClick", function()
        StaticPopup_Show("LOOTTRADELOG_CLEAR", (tab == "trade") and "交易紀錄" or "拾取紀錄（BOSS 和小怪）")
    end)

    f.head = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.head:SetPoint("TOPLEFT", 16, -66)

    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(ROWH - 2)
        r:SetPoint("TOPLEFT", 10, -80 - (i - 1) * ROWH)
        r:SetPoint("RIGHT", -12, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetWidth(ROWH - 6)
        r.icon:SetHeight(ROWH - 6)
        r.icon:SetPoint("LEFT", 2, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.left = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.left:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.left:SetWidth(430)
        r.left:SetJustifyH("LEFT")
        r.right = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.right:SetPoint("RIGHT", -4, 0)
        r.right:SetWidth(230)
        r.right:SetJustifyH("RIGHT")
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnEnter", function(self)
            local e = self.e
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if e.head then
                local k = e.head
                GameTooltip:SetText(k.name, 1, 0.82, 0)
                GameTooltip:AddLine(date("%Y/%m/%d %H:%M", k.t) .. "　" .. (k.zone or ""), 0.7, 0.7, 0.7)
                local em = EmblemText(k, 14)
                GameTooltip:AddLine("紋章（自己拿到）：" .. ((em ~= "") and em or "沒有"), 1, 1, 1)
                GameTooltip:AddLine("掉落物品：" .. self.n .. " 件", 1, 1, 1)
                GameTooltip:Show()
                return
            end
            if tab ~= "trade" then
                GameTooltip:SetHyperlink(e.item)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("得主：" .. ColorName(e.winner, e.class) .. "（" .. (e.method or "?") .. "）", 1, 1, 1)
                GameTooltip:AddLine("來源：" .. (e.source or "不明") .. "　" .. (e.zone or ""), 0.8, 0.8, 0.8)
                for _, g in ipairs(RollGroups(e)) do
                    GameTooltip:AddLine(g.kind .. "：", 1, 0.82, 0)
                    for _, x in ipairs(g) do
                        GameTooltip:AddDoubleLine("  " .. ColorName(x.who, x.class), x.roll and tostring(x.roll) or "", 1, 1, 1, 1, 1, 1)
                    end
                end
            else
                GameTooltip:SetText("和 " .. ColorName(e.who, e.class) .. " 的交易")
                GameTooltip:AddLine(date("%Y/%m/%d %H:%M", e.t) .. "　" .. (e.zone or ""), 0.7, 0.7, 0.7)
                GameTooltip:AddLine("我給出去：", 1, 0.5, 0.5)
                for _, x in ipairs(e.give or {}) do GameTooltip:AddLine("  " .. x.item .. ((x.n or 1) > 1 and (" x" .. x.n) or "")) end
                if (e.giveMoney or 0) > 0 then GameTooltip:AddLine("  " .. Money(e.giveMoney)) end
                if #(e.give or {}) == 0 and (e.giveMoney or 0) == 0 then GameTooltip:AddLine("  （沒有）", 0.5, 0.5, 0.5) end
                GameTooltip:AddLine("我拿到：", 0.5, 1, 0.5)
                for _, x in ipairs(e.get or {}) do GameTooltip:AddLine("  " .. x.item .. ((x.n or 1) > 1 and (" x" .. x.n) or "")) end
                if (e.getMoney or 0) > 0 then GameTooltip:AddLine("  " .. Money(e.getMoney)) end
                if #(e.get or {}) == 0 and (e.getMoney or 0) == 0 then GameTooltip:AddLine("  （沒有）", 0.5, 0.5, 0.5) end
            end
            GameTooltip:AddLine("Shift＋左鍵：把物品連結貼到聊天", 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            local e = self.e
            if e and IsShiftKeyDown() then
                local link = e.item or (e.get and e.get[1] and e.get[1].item) or (e.give and e.give[1] and e.give[1].item)
                if link then ChatEdit_InsertLink(link) end
            end
        end)
        rows[i] = r
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, d)
        scroll = math.max(0, scroll - d * 3)
        f.Refresh()
    end)

    function f.Refresh()
        local list = List()
        scroll = math.min(scroll, math.max(0, #list - ROWS))
        f.tBoss:SetButtonState(tab == "boss" and "PUSHED" or "NORMAL", tab == "boss")
        f.tTrash:SetButtonState(tab == "trash" and "PUSHED" or "NORMAL", tab == "trash")
        f.tTrade:SetButtonState(tab == "trade" and "PUSHED" or "NORMAL", tab == "trade")
        local nKill = 0
        for _, x in ipairs(list) do if x.head then nKill = nKill + 1 end end
        if tab == "boss" then
            f.head:SetText(string.format("%d 次擊殺、%d 件物品（滾輪捲動；滑鼠指上去看每個人需求／貪婪／分解擲多少）", nKill, #list - nKill))
        else
            f.head:SetText(string.format("共 %d 筆（滾輪捲動；滑鼠指上去看詳細%s）", #list,
                (tab == "trash") and "：每個人擲多少、哪隻怪掉的" or "：給了什麼、拿到什麼"))
        end
        for i, r in ipairs(rows) do
            local e = list[i + scroll]
            r.e = e
            r.icon:ClearAllPoints()
            r.icon:SetPoint("LEFT", (e and not e.head and tab == "boss") and 22 or 2, 0)
            if e and e.head then
                local k = e.head
                r.n = e.n
                r.e = e
                r.icon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
                local em = EmblemText(k)
                r.left:SetText("|cffffd100" .. k.name .. "|r" .. ((em ~= "") and ("　" .. em) or "")
                    .. ((e.n == 0) and "　|cff888888（沒有要分的物品）|r" or ""))
                r.right:SetText(date("%m/%d %H:%M", k.t) .. "　" .. (k.zone or ""))
                r.bg:SetTexture(0.9, 0.7, 0.1, 0.08)
                r:Show()
            elseif e then
                r.bg:SetTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
                if tab ~= "trade" then
                    r.icon:SetTexture(GetItemIcon(e.item) or "Interface\\Icons\\INV_Misc_QuestionMark")
                    local win = e.winner and ColorName(e.winner, e.class) or "|cff888888全部放棄|r"
                    local best = ""
                    if e.open then
                        -- 還沒分完
                        if time() - e.t > 3600 then win = "|cff888888未分配|r"
                        elseif #e.rolls > 0 then win = "|cffffff00擲骰中…|r"
                        else win = "|cffffff00等待分配…|r" end
                    elseif e.method == "擲骰" then
                        for _, x in ipairs(e.rolls) do
                            if x.who == e.winner and x.roll then best = "（" .. x.kind .. " " .. x.roll .. "）" end
                        end
                    elseif e.method then
                        best = "（" .. e.method .. "）"
                    end
                    r.left:SetText(e.item .. "  →  " .. win .. best)
                    if tab == "boss" then
                        r.right:SetText(date("%H:%M", e.t))
                    else
                        r.right:SetText(date("%m/%d %H:%M", e.t) .. "　" .. (e.source or "") .. (e.source and "，" or "") .. (e.zone or ""))
                    end
                else
                    local first = (e.get and e.get[1]) or (e.give and e.give[1])
                    r.icon:SetTexture(first and GetItemIcon(first.item) or "Interface\\Icons\\INV_Misc_Coin_01")
                    local give = Items(e.give) .. " " .. Money(e.giveMoney)
                    local get = Items(e.get) .. " " .. Money(e.getMoney)
                    r.left:SetText(ColorName(e.who, e.class) .. "　|cffff8080給|r " .. (strtrim(give) ~= "" and give or "—")
                        .. "　|cff80ff80拿|r " .. (strtrim(get) ~= "" and get or "—"))
                    r.right:SetText(date("%m/%d %H:%M", e.t) .. "　" .. (e.zone or ""))
                end
                r:Show()
            else
                r:Hide()
            end
        end
    end
    f.rows = rows
    f:SetScript("OnShow", f.Refresh)
end

StaticPopupDialogs["LOOTTRADELOG_CLEAR"] = {
    text = "清除全部的「%s」？",
    button1 = YES, button2 = NO,
    OnAccept = function()
        if tab == "trade" then wipe(DB.trade) else wipe(DB.loot) wipe(DB.kills) end
        if f then f.Refresh() end
    end,
    timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}

SLASH_LOOTTRADELOG1 = "/lt"
SLASH_LOOTTRADELOG2 = "/loottrade"
SlashCmdList.LOOTTRADELOG = function(msg)
    if not DB then return end
    if not f then Build() end
    msg = strtrim(msg or ""):lower()
    if msg == "trade" or msg == "交易" then tab = "trade"
    elseif msg == "trash" or msg == "小怪" then tab = "trash"
    elseif msg ~= "" then tab = "boss" end
    if f:IsShown() and msg == "" then f:Hide() else f:Show() f.Refresh() end
end

-- 小地圖按鈕：左鍵打開；按住拖曳可以繞著小地圖移動（位置會記住）
local function MakeMinimapButton(name, icon, title, lines, onClick, getAngle, setAngle)
    local b = CreateFrame("Button", name, Minimap)
    b:SetWidth(31)
    b:SetHeight(31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetWidth(20)
    bg:SetHeight(20)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("TOPLEFT", 7, -5)
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetWidth(18)
    ic:SetHeight(18)
    ic:SetTexture(icon)
    ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    ic:SetPoint("TOPLEFT", 7, -6)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    local function Place()
        local a = math.rad(getAngle() or 315)
        local r = (Minimap:GetWidth() / 2) + 10
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(self, button) onClick(button) end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            setAngle(math.deg(math.atan2(cy / s - my, cx / s - mx)))
            Place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(title)
        for _, l in ipairs(lines) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8) end
        GameTooltip:AddLine("拖曳：移動按鈕位置", 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Place()
    return b
end
local mmEv = CreateFrame("Frame")
mmEv:RegisterEvent("PLAYER_LOGIN")
mmEv:SetScript("OnEvent", function()
    if not DB then return end
    MakeMinimapButton("LootTradeLogMinimapButton", "Interface\\Icons\\INV_Misc_Bag_10", "拾取交易紀錄",
        { "左鍵：拾取紀錄（BOSS／小怪分開）", "右鍵：交易紀錄" },
        function(button) SlashCmdList.LOOTTRADELOG(button == "RightButton" and "trade" or "loot") end,
        function() return DB.mmAngle end, function(v) DB.mmAngle = v end)
end)