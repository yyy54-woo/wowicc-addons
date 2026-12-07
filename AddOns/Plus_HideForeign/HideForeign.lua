------------------------------------------------------------
-- 隱藏不同陣營的發言：對方陣營用他們的語言說話、大喊，你看到的只會是一串亂碼 → 不顯示
--   對方陣營的語言（聯盟看部落：獸人語、牛頭人語、亡靈語、食人妖語、薩拉斯語；部落看聯盟：通用語、矮人語、達納蘇斯語、地精語、德萊尼語）
--   名稱用各語言的技能讀出遊戲的翻譯，另外也認中英文名稱
--   同陣營別的種族說種族語（你不會的）預設照常顯示，可以選擇一起擋
--   聊天框、即時通（Plus_Messenger）都會擋；可以分別選「說」「大喊」「頻道」
--   從縮寫翻譯拆出來
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("foreign", "隱藏不同陣營發言",
    "對方陣營用他們的語言說話、大喊時（一串亂碼）不顯示；聊天框和即時通都會擋。/hidelang", {
        defaults = { say = true, yell = true, channel = true, sameFaction = false, count = 0 },
    })

-- 各陣營的語言：技能編號（讀遊戲的名稱）＋中英文名稱
local FACTION_LANG = {
    Horde = { ids = { 669, 670, 17737, 7341, 813 },
        names = { "獸人語", "牛頭人語", "亡靈語", "食人妖語", "薩拉斯語", "Orcish", "Taurahe", "Gutterspeak", "Troll", "Zandali", "Thalassian" } },
    Alliance = { ids = { 668, 672, 671, 7340, 29932 },
        names = { "通用語", "矮人語", "達納蘇斯語", "地精語", "德萊尼語", "Common", "Dwarvish", "Darnassian", "Gnomish", "Draenei" } },
}
local otherLang
-- 對方陣營的語言名稱集合
local function OtherFaction()
    if otherLang then return otherLang end
    local mine = UnitFactionGroup("player")
    local other = (mine == "Horde") and "Alliance" or (mine == "Alliance") and "Horde" or nil
    if not other then return {} end
    otherLang = {}
    for _, n in ipairs(FACTION_LANG[other].names) do otherLang[n] = true end
    for _, id in ipairs(FACTION_LANG[other].ids) do
        local s = GetSpellInfo(id)
        if s then
            otherLang[s] = true
            local short = s:match("[：:]%s*(.+)$")   -- 「語言：獸人語」→「獸人語」
            if short then otherLang[short] = true end
        end
    end
    return otherLang
end

local EVENT_KEY = { CHAT_MSG_SAY = "say", CHAT_MSG_YELL = "yell", CHAT_MSG_CHANNEL = "channel" }

-- 你會的語言（學會新語言時重算）
local known
local function KnownLanguages()
    if not known then
        known = {}
        for i = 1, (GetNumLanguages and GetNumLanguages() or 0) do
            local l = GetLanguageByIndex(i)
            if l then known[l] = true end
        end
        if next(known) == nil then known = nil end
    end
    return known
end

-- 這個語言看不看得懂（沒有語言＝一般發言，算看得懂）；event 給了就照那種訊息的開關
function M.IsForeign(lang, event)
    if not P.IsEnabled("foreign") or not M.db then return false end
    if not lang or lang == "" then return false end
    local key = event and EVENT_KEY[event]
    if key and not M.db[key] then return false end
    local k = KnownLanguages()
    if k and k[lang] then return false end          -- 看得懂
    if OtherFaction()[lang] then return true end     -- 對方陣營的語言
    return M.db.sameFaction and k ~= nil             -- 同陣營別的種族語言：有勾才擋
end

local function Filter(self, event, msg, author, lang)
    if M.IsForeign(lang, event) then
        M.db.count = (M.db.count or 0) + 1
        return true
    end
    return false
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("LANGUAGE_LIST_CHANGED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function() known, otherLang = nil, nil end)

local registered
function M:Enable()
    known = nil
    if not registered then
        registered = true
        for e in pairs(EVENT_KEY) do ChatFrame_AddMessageEventFilter(e, Filter) end
    end
end
function M:Disable() end   -- Filter 本身會檢查有沒有啟用

-- 設定視窗（/hidelang、插件總覽的「設定」）
local win
function M:OpenSettings()
    if not win then
        win = P.Window("DUIPlusHideForeign", "隱藏不同陣營發言", 340, 250)
        local c = win.content
        local y = 0
        win.checks = {}
        local function Chk(label, get, set)
            local cb = P.Check(c, label, get, set)
            cb:SetPoint("TOPLEFT", 0, -y)
            y = y + 26
            win.checks[#win.checks + 1] = cb
        end
        Chk("啟用", function() return P.IsEnabled("foreign") end, function(v) P.SetEnabled("foreign", v) end)
        Chk("擋「說」", function() return M.db.say end, function(v) M.db.say = v end)
        Chk("擋「大喊」", function() return M.db.yell end, function(v) M.db.yell = v end)
        Chk("擋頻道（綜合、交易…）", function() return M.db.channel end, function(v) M.db.channel = v end)
        Chk("同陣營別的種族說你不會的種族語，也擋", function() return M.db.sameFaction end, function(v) M.db.sameFaction = v end)
        win.info = P.Text(c, 11, 0.6, 0.6, 0.6)
        win.info:SetPoint("TOPLEFT", 0, -y - 4)
        win.info:SetWidth(300)
        win.OnShowHook = function()
            for _, cb in ipairs(win.checks) do cb:Refresh() end
            local langs = {}
            for l in pairs(KnownLanguages() or {}) do langs[#langs + 1] = l end
            table.sort(langs)
            win.info:SetText("你會的語言：" .. (#langs > 0 and table.concat(langs, "、") or "（還沒讀到）")
                .. "\n已經擋掉 " .. (M.db.count or 0) .. " 句")
        end
    end
    if win:IsShown() then win:Hide() else win:Show() end
end
function M:OpenButton() self:OpenSettings() end

SLASH_DUIPLUSHIDELANG1 = "/hidelang"
SlashCmdList.DUIPLUSHIDELANG = function(msg)
    if (msg or ""):lower() == "toggle" then
        P.SetEnabled("foreign", not P.IsEnabled("foreign"))
        P.Print("隱藏不同陣營發言：" .. (P.IsEnabled("foreign") and "開" or "關"))
        return
    end
    M:OpenSettings()
end
