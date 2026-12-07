------------------------------------------------------------
-- 常用語組合：點按鈕組出英文的徵人／交易句子（按鈕是中文，下方輸入框顯示英文）
--   我想徵／我想找／我想買／我想賣、副本（點開選）、英雄／普通、需要、金、職業（各天賦）、位置、預定、裝綁、職業裝、
--   特定物品（點開選）、裝分、數字…都可以隨意組合、重複點
--   下方：可以直接改文字、退一個、清除；選頻道送出，或貼到聊天框
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("phrase", "常用語組合",
    "點中文按鈕組出英文的徵人／交易句子（LFM ICC25 HC need Tank…），選頻道送出或貼到聊天框。/phrase", {
        defaults = { channel = "lfg" },
    })

-- 按鈕：{ 中文, 英文 } 或 { 中文, menu = 選單 }
local RAIDS = {
    { "冰冠城塞", "ICC" }, { "晶紅聖所", "RS" }, { "十字軍試煉", "TOC" }, { "大十字軍試煉", "TOGC" },
    { "奧杜亞", "Ulduar" }, { "納克薩瑪斯", "Naxx" }, { "黑曜聖所", "OS" }, { "永恆之眼", "EoE" },
    { "奧妮克希亞的巢穴", "Ony" }, { "亞夏梵穹殿", "VoA" },
}
local DUNGEONS = {
    { "眾魂熔爐", "FoS" }, { "薩倫之淵", "PoS" }, { "倒影大廳", "HoR" }, { "勇士試煉", "ToC5" },
    { "隨機英雄", "Random HC" }, { "隨機普通", "Random NM" },
}
local CLASSES = {
    { "戰士", "WARRIOR", { { "武器", "Arms War" }, { "狂暴", "Fury War" }, { "防護", "Prot War" } } },
    { "聖騎士", "PALADIN", { { "神聖", "Holy Pala" }, { "防護", "Prot Pala" }, { "懲戒", "Ret Pala" } } },
    { "死亡騎士", "DEATHKNIGHT", { { "血魄（坦）", "Blood DK Tank" }, { "冰霜", "Frost DK" }, { "穢邪", "Unholy DK" } } },
    { "獵人", "HUNTER", { { "野獸控制", "BM Hunter" }, { "射擊", "MM Hunter" }, { "生存", "SV Hunter" } } },
    { "盜賊", "ROGUE", { { "刺殺", "Assa Rogue" }, { "戰鬥", "Combat Rogue" }, { "敏銳", "Sub Rogue" } } },
    { "牧師", "PRIEST", { { "戒律", "Disc Priest" }, { "神聖", "Holy Priest" }, { "暗影", "Shadow Priest" } } },
    { "薩滿", "SHAMAN", { { "元素", "Ele Shaman" }, { "增強", "Enh Shaman" }, { "恢復", "Resto Shaman" } } },
    { "法師", "MAGE", { { "秘法", "Arcane Mage" }, { "火焰", "Fire Mage" }, { "冰霜", "Frost Mage" } } },
    { "術士", "WARLOCK", { { "痛苦", "Affli Lock" }, { "惡魔學識", "Demo Lock" }, { "毀滅", "Destro Lock" } } },
    { "德魯伊", "DRUID", { { "平衡", "Boomkin" }, { "野性（坦）", "Bear Tank" }, { "野性（輸出）", "Cat DPS" }, { "恢復", "Resto Druid" } } },
}
local ITEMS = {
    { "暗影霜寒碎片", "Shadowfrost Shard" }, { "原始薩鋼", "Primordial Saronite" }, { "冰凍寶珠", "Frozen Orb" },
    { "深淵水晶", "Abyss Crystal" }, { "符文寶珠", "Runed Orb" }, { "十字軍寶珠", "Crusader Orb" },
    { "寒冰紋章", "Emblem of Frost" }, { "凱旋紋章", "Emblem of Triumph" }, { "奧杜亞符印", "Ulduar Sigil" },
}
local ROWS = {
    { "我想", { { "我想徵", "LFM" }, { "我想找", "LF" }, { "我想買", "WTB" }, { "我想賣", "WTS" }, { "我想交換", "WTT" }, { "想組隊", "LFG" } } },
    { "副本", { { "團隊副本", menu = RAIDS }, { "五人副本", menu = DUNGEONS }, { "10人", "10" }, { "25人", "25" },
        { "英雄", "HC" }, { "普通", "NM" } } },
    { "職業", "class" },
    { "位置", { { "坦克", "Tank" }, { "輸出", "DPS" }, { "補師", "Heal" }, { "近戰", "Melee" }, { "遠程", "Ranged" }, { "全部", "all" } } },
    { "條件", { { "需要", "need" }, { "預定", "reserved" }, { "裝綁", "BoE" }, { "職業裝", "class items" }, { "特定物品", menu = ITEMS },
        { "成就", "achieve" }, { "自由 roll", "free roll" } } },
    { "裝分", { { "裝分 GS", "GS" }, { "5k+", "5k+" }, { "5.5k+", "5.5k+" }, { "5.8k+", "5.8k+" }, { "6k+", "6k+" }, { "6.2k+", "6.2k+" } } },
    { "數字", { { "1", "1" }, { "2", "2" }, { "3", "3" }, { "5", "5" }, { "0", "0" }, { "金(G)", "g" }, { "千(k)", "k" }, { "＋", "+" }, { "／", "/" } } },
    { "其他", { { "密我", "pst" }, { "/w 我", "/w me" }, { "快開了", "almost full" }, { "集合", "summon" }, { "還差", "last spot" } } },
}

-- 文字：一段一段接（中間空格；數字後面的 g／k／+ 直接接上，不空格）
local parts = {}
local win
local function Text() return win and win.out:GetText() or "" end
local function Add(en)
    local cur = Text()
    local glue = (en == "g" or en == "k" or en == "+" or en == "/") or (cur:match("[%d/]$") and en:match("^%d"))
    local new = (cur == "" or glue) and (cur .. en) or (cur .. " " .. en)
    parts[#parts + 1] = cur
    win.out:SetText(new)
end
local function Undo()
    local prev = table.remove(parts)
    win.out:SetText(prev or "")
end

-- 送出：說、喊、隊伍、團隊、公會、綜合、交易、求組（尋求組隊／Global）
local CHANNELS = {
    { "say", "說" }, { "yell", "喊" }, { "party", "隊伍" }, { "raid", "團隊" }, { "guild", "公會" },
    { "general", "綜合頻道" }, { "trade", "交易頻道" }, { "lfg", "求組頻道" },
}
local CHAN_MATCH = { general = { "綜合", "general" }, trade = { "交易", "trade" }, lfg = { "尋求組隊", "lookingforgroup", "global", "lfg" } }
local function ChannelNum(key)
    local list = { GetChannelList() }
    for _, k in ipairs(CHAN_MATCH[key]) do
        for i = 1, #list, 2 do
            if (list[i + 1] or ""):lower():find(k, 1, true) then return list[i] end
        end
    end
end
local function Send()
    local t = strtrim(Text())
    if t == "" then return end
    local ch = M.db.channel
    if CHAN_MATCH[ch] then
        local num = ChannelNum(ch)
        if not num then P.Print("你沒有加入這個頻道。") return end
        SendChatMessage(t, "CHANNEL", nil, num)
    else
        SendChatMessage(t, ch:upper())
    end
end

local menuFrame = CreateFrame("Frame", "DUIPlusPhraseMenu", UIParent, "UIDropDownMenuTemplate")
local function ShowMenu(list, title)
    local m = { { text = title, isTitle = true, notCheckable = true } }
    for _, x in ipairs(list) do
        m[#m + 1] = { text = x[1] .. "  |cff888888" .. x[2] .. "|r", notCheckable = true, func = function() Add(x[2]) end }
    end
    EasyMenu(m, menuFrame, "cursor", 0, 0, "MENU")
end
local function ClassMenu(c)
    local m = { { text = c[1], isTitle = true, notCheckable = true } }
    for _, s in ipairs(c[3]) do
        m[#m + 1] = { text = s[1] .. "  |cff888888" .. s[2] .. "|r", notCheckable = true, func = function() Add(s[2]) end }
    end
    local any = (c[2] == "DEATHKNIGHT") and "DK" or (c[2]:sub(1, 1) .. c[2]:sub(2):lower())   -- WARRIOR → Warrior
    m[#m + 1] = { text = "任何天賦  |cff888888" .. any .. "|r", notCheckable = true, func = function() Add(any) end }
    EasyMenu(m, menuFrame, "cursor", 0, 0, "MENU")
end

local function Build()
    win = P.Window("DUIPlusPhrase", "常用語組合", 600, 430)
    local c = win.content
    local y = 0
    for _, row in ipairs(ROWS) do
        local lbl = P.Text(c, 12, 1, 0.82, 0)
        lbl:SetPoint("TOPLEFT", 0, -y - 4)
        lbl:SetText(row[1])
        local x = 44
        local function Btn(text, onClick, tip, color)
            local b = P.Button(c, text, 10, 22, onClick)
            b.text:SetFont(STANDARD_TEXT_FONT, 12, "")
            b:SetWidth(math.max(36, b.text:GetStringWidth() + 14))
            if x + b:GetWidth() > 580 then
                x = 44
                y = y + 26
            end
            b:SetPoint("TOPLEFT", x, -y)
            if color then b.text:SetTextColor(color.r, color.g, color.b) end
            b.tip = tip
            x = x + b:GetWidth() + 4
        end
        if row[2] == "class" then
            for _, cl in ipairs(CLASSES) do
                Btn(cl[1] .. " ▼", function() ClassMenu(cl) end, "點開選天賦", RAID_CLASS_COLORS[cl[2]])
            end
        else
            for _, it in ipairs(row[2]) do
                if it.menu then
                    Btn(it[1] .. " ▼", function() ShowMenu(it.menu, it[1]) end, "點開選一個")
                else
                    Btn(it[1], function() Add(it[2]) end, it[2])
                end
            end
        end
        y = y + 28
    end

    -- 下方：英文句子（可以直接改）
    local out = CreateFrame("EditBox", "DUIPlusPhraseOut", c)
    out:SetHeight(26)
    out:SetPoint("BOTTOMLEFT", 0, 30)
    out:SetPoint("BOTTOMRIGHT", 0, 30)
    out:SetAutoFocus(false)
    out:SetFont(STANDARD_TEXT_FONT, 13, "")
    out:SetTextInsets(8, 8, 0, 0)
    out:SetMaxLetters(255)
    P.Skin(out, T.bg, T.border)
    out:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    out:SetScript("OnEnterPressed", function(s) Send() s:ClearFocus() end)
    win.out = out

    local undo = P.Button(c, "退一個", 60, 22, Undo)
    undo:SetPoint("BOTTOMLEFT", 0, 2)
    local clear = P.Button(c, "清除", 50, 22, function() wipe(parts) out:SetText("") end)
    clear:SetPoint("LEFT", undo, "RIGHT", 4, 0)
    local paste = P.Button(c, "貼到聊天框", 86, 22, function()
        local t = Text()
        if t ~= "" then ChatFrame_OpenChat(t) end
    end)
    paste:SetPoint("LEFT", clear, "RIGHT", 4, 0)
    paste.tip = "打開聊天輸入框並填好這句（可以再改、選頻道）"
    local send = P.Button(c, "送出", 60, 22, Send)
    send:SetPoint("BOTTOMRIGHT", 0, 2)
    send:SetActive(true)
    local ch = P.Choice(c, "頻道", CHANNELS, function() return M.db.channel end, function(v) M.db.channel = v end)
    ch:SetPoint("RIGHT", send, "LEFT", -8, 0)
    ch:SetWidth(170)
    ch.button:SetWidth(110)

    win:SetHeight(y + 40 + 70)
end

function M:OpenButton()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show() end
end
function M:Enable()
    if not self.mm then
        self.mm = P.MinimapButton("phrase", "Interface\\Icons\\INV_Misc_Note_03", "常用語組合",
            { "左鍵：打開常用語組合", "點中文按鈕組出英文句子" }, function() M:OpenButton() end, 300)
    end
end

SLASH_DUIPLUSPHRASE1 = "/phrase"
SLASH_DUIPLUSPHRASE2 = "/常用語"
SlashCmdList.DUIPLUSPHRASE = function() M:OpenButton() end
