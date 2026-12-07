------------------------------------------------------------
-- 插件總覽（Plus_Hub）：所有自製插件放在一個視窗裡管理（像大腳的設定，但不用一個一個點開）
--   外觀：遊戲原裝的對話框外框、按鈕、勾選框、翻頁鈕
--   每一格：圖示、名稱、說明、「啟用」、「小地圖」（小地圖按鈕顯示／隱藏）、「設定」（打開那個插件的設定）
--   左邊分類、上方搜尋、下方翻頁（滾輪也能翻）
--   Plus 系列的模組：啟用＝馬上開關；其他插件：啟用＝插件清單的勾選，要重新載入介面才生效
--   打開：/plus、/duip、小地圖按鈕（右鍵任何 Plus 小地圖按鈕也會打開這裡）
------------------------------------------------------------
local P = DUIPlus

-- 目錄：addon＝插件資料夾；key＝Plus 模組；slash＝打開設定的指令；mm＝小地圖按鈕的框架名稱（第一個找得到的）
local CATS = { "全部", "介面", "團隊", "聊天", "戰鬥", "物品" }
local LIST = {
    -- 介面
    { cat = "介面", addon = "DragonUI", title = "巨龍介面（DragonUI）", desc = "巨龍時代風格的動作條、頭像、小地圖、施法條；介面比例、設定檔。", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", slash = "/dragonui" },
    { cat = "介面", addon = "ElvUI_NamePlates", title = "ElvUI 名條", desc = "從 ElvUI 抽出的名條：外觀、施法條、光環監控、樣式過濾器、仇恨顏色。", icon = "Interface\\Icons\\Ability_Hunter_SniperShot", slash = "/enp", mm = { "ElvUI_NamePlatesMinimapButton" } },
    { cat = "介面", addon = "Plus_WorldMap", key = "worldmap", title = "浮動地圖", icon = "Interface\\Icons\\INV_Misc_Map02" },
    { cat = "介面", addon = "Plus_Bags", key = "bags", title = "整合背包", icon = "Interface\\Icons\\INV_Misc_Bag_08" },
    { cat = "介面", addon = "Plus_Tooltip", key = "tooltip", title = "滑鼠提示", icon = "Interface\\Icons\\INV_Misc_Spyglass_02" },
    { cat = "介面", addon = "Plus_Skin", key = "skin", title = "介面換膚（實驗）", icon = "Interface\\Icons\\INV_Fabric_Linen_01" },
    { cat = "介面", addon = "Parrot", title = "浮動戰鬥文字（Parrot）", desc = "戰鬥數字繞著角色的弧線飄：左邊受到的、右邊造成的，暴擊放大。", icon = "Interface\\Icons\\Spell_Nature_RavenForm", slash = "/parrot", mm = { "ParrotMinimapButton" } },
    { cat = "介面", addon = "MinimapButtonBar", title = "小地圖按鈕整合列", desc = "把小地圖周圍的插件按鈕收成一排，可收起。", icon = "Interface\\Icons\\INV_Misc_Gear_01", slash = "/mbb" },
    -- 團隊
    { cat = "團隊", addon = "Plus_RaidFrames", key = "raid", title = "團隊框架", icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02" },
    { cat = "團隊", addon = "Plus_RaidFrames", key = "dispel", title = "一鍵驅散", icon = "Interface\\Icons\\Spell_Holy_DispelMagic" },
    { cat = "團隊", addon = "Plus_RaidTools", key = "raidtools", title = "團隊助手", icon = "Interface\\Icons\\Ability_Warrior_RallyingCry" },
    { cat = "團隊", addon = "Plus_AuraMon", key = "auramon", title = "BUFF 監控", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield" },
    { cat = "團隊", addon = "DBM-Core", title = "首領警告（DBM）", desc = "Deadly Boss Mods 首領技能警告、計時條（繁體中文補譯）。", icon = "Interface\\Icons\\INV_Misc_Bomb_04", slash = "/dbm", mm = { "LibDBIcon10_DBM" } },
    { cat = "團隊", addon = "3DHudMap", title = "首領抬頭地圖", desc = "畫面上畫出自己和隊友的位置、首領機制提示（冰冠城塞）。", icon = "Interface\\Icons\\INV_Misc_Map_01", mm = { "LibDBIcon10_HudMap3D" } },
    { cat = "團隊", addon = "PallyPower", title = "聖騎士祝福（PallyPower）", desc = "團隊聖騎士的祝福、光環、聖印分配，互相同步。", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings", slash = "/pp" },
    { cat = "團隊", addon = "Plus_Lockout", key = "lockout", title = "團本 CD", icon = "Interface\\Icons\\Spell_Holy_BorrowedTime" },
    { cat = "團隊", addon = "Plus_LFG", key = "lfg", title = "隨機副本狀態", icon = "Interface\\Icons\\INV_Misc_GroupNeedMore" },
    -- 聊天
    { cat = "聊天", addon = "Plus_Messenger", key = "chat", title = "即時通", icon = "Interface\\Icons\\INV_Misc_Note_02" },
    { cat = "聊天", addon = "Plus_ChatBar", key = "chatbar", title = "聊天快捷", icon = "Interface\\Icons\\Ability_Warrior_BattleShout" },
    { cat = "聊天", addon = "Plus_Abbr", key = "abbr", title = "縮寫翻譯", icon = "Interface\\Icons\\INV_Misc_Book_11" },
    { cat = "聊天", addon = "Plus_HideForeign", key = "foreign", title = "隱藏不同陣營發言", icon = "Interface\\Icons\\Spell_Holy_Silence" },
    { cat = "聊天", addon = "Plus_Phrase", key = "phrase", title = "常用語組合", icon = "Interface\\Icons\\INV_Misc_Note_03" },
    -- 戰鬥
    { cat = "戰鬥", addon = "SeqCast", title = "序列施法（SeqCast）", desc = "一鍵輸出巨集：技能排成序列、觸發亮燈、浮動按鍵面板、斷法提示。", icon = "Interface\\Icons\\Spell_Nature_Lightning", slash = "/seqcast", mm = { "SeqCastMinimapButton" } },
    { cat = "戰鬥", addon = "KeyBoardBar", title = "鍵盤快捷列", desc = "鍵盤樣式的快捷列：每顆鍵顯示現在的功能和冷卻，拖技能上去就綁定。", icon = "Interface\\Icons\\INV_Misc_PunchCards_Blue", slash = "/kb", mm = { "KeyBoardBarMinimapButton" } },
    { cat = "戰鬥", addon = "Plus_Meter", key = "meter", title = "戰鬥紀錄", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
    { cat = "戰鬥", addon = "Plus_CastLatency", key = "castlat", title = "施法延遲（讀條紅區）", icon = "Interface\\Icons\\Spell_Nature_TimeStop" },
    -- 物品
    { cat = "物品", addon = "Plus_Gear", key = "gear", title = "裝備清單／GearScore", icon = "Interface\\Icons\\INV_Shield_06" },
    { cat = "物品", addon = "Plus_Atlas", key = "atlas", title = "副本圖鑑", icon = "Interface\\Icons\\INV_Misc_Book_09" },
    { cat = "物品", addon = "LootTradeLog", title = "拾取交易紀錄", desc = "團隊分到的物品（BOSS／小怪分開、每個人擲多少）和每次交易的紀錄。", icon = "Interface\\Icons\\INV_Misc_Bag_10", slash = "/lt", mm = { "LootTradeLogMinimapButton" } },
    { cat = "物品", addon = "MYGear", title = "裝備模擬器", desc = "配裝模擬：裝備、寶石、附魔、BIS 方案。", icon = "Interface\\Icons\\INV_Chest_Chain_15", slash = "/myb", mm = { "LibDBIcon10_MYGear", "MYGearMinimapButton" } },
    { cat = "物品", addon = "Auctionator", title = "拍賣行助手", desc = "一鍵搜尋依單價排列、自動填最低價、購物清單。", icon = "Interface\\Icons\\INV_Misc_Coin_02", slash = "/atr" },
    { cat = "物品", addon = "Postal", title = "信箱助手", desc = "一鍵收信、批次寄送、通訊錄（設定在信箱視窗左上角）。", icon = "Interface\\Icons\\INV_Letter_15" },
}

------------------------------------------------------------
-- 狀態
------------------------------------------------------------
local db
local needReload = false

local function Installed(e)
    local name, _, _, _, _, reason = GetAddOnInfo(e.addon)
    return name ~= nil and reason ~= "MISSING"
end
local function Loaded(e)
    return IsAddOnLoaded(e.addon) and true or false
end
local function AddonEnabled(e)
    local _, _, _, enabled = GetAddOnInfo(e.addon)
    return enabled and true or false
end
local function Module(e)
    return e.key and P.modules[e.key] and P.IsInited(e.key) and P.modules[e.key] or nil
end
local function Desc(e)
    local m = Module(e)
    if m and m.desc then return m.desc end
    if e.desc then return e.desc end
    local _, _, notes = GetAddOnInfo(e.addon)
    return notes or ""
end
local function Icon(e)
    local b = e.key and _G["DUIPlusMinimap_" .. e.key]
    return (b and b.icon and b.icon:GetTexture()) or e.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- 啟用：Plus 模組（插件有載入）＝模組開關；其他＝插件清單的勾選
local function IsOn(e)
    if Module(e) then return P.IsEnabled(e.key) end
    return AddonEnabled(e)
end
local function SetOn(e, v)
    if Module(e) then
        P.SetEnabled(e.key, v)
        return
    end
    if v then EnableAddOn(e.addon) else DisableAddOn(e.addon) end
    needReload = true
end

-- 小地圖按鈕
local hooked = {}
local function MinimapFrame(e)
    if e.key then return _G["DUIPlusMinimap_" .. e.key] end
    for _, n in ipairs(e.mm or {}) do
        if _G[n] then return _G[n] end
    end
end
local function MmShown(e)
    if e.key then return not (P.db.minimap[e.key] and P.db.minimap[e.key].hide) end
    return not db.mm[e.addon]
end
local function ApplyMm(e)
    if e.key then return end
    local b = MinimapFrame(e)
    if not b then return end
    -- 插件自己又把按鈕顯示出來時，照這裡的設定再藏起來
    if not hooked[b] then
        hooked[b] = true
        hooksecurefunc(b, "Show", function(self) if db.mm[e.addon] then self:Hide() end end)
    end
    if db.mm[e.addon] then b:Hide() end
end
local function SetMm(e, v)
    if e.key then
        P.db.minimap[e.key] = P.db.minimap[e.key] or {}
        P.db.minimap[e.key].hide = not v
        P.UpdateMinimap(e.key)
        return
    end
    db.mm[e.addon] = (not v) or nil
    local b = MinimapFrame(e)
    if b then
        ApplyMm(e)
        if v then b:Show() end
    end
end

-- 設定：Plus 模組的「打開」，或執行那個插件的指令
local function FindSlash(cmd)
    cmd = cmd:lower()
    for k in pairs(SlashCmdList) do
        for i = 1, 9 do
            local s = _G["SLASH_" .. k .. i]
            if not s then break end
            if s:lower() == cmd then return SlashCmdList[k] end
        end
    end
end
local function CanOpen(e)
    local m = Module(e)
    if m then return m.OpenSettings ~= nil or m.OpenButton ~= nil end
    return e.slash ~= nil and AddonEnabled(e)
end
local function Open(e)
    local m = Module(e)
    if m then
        -- 有專門的設定視窗（例如即時通的聊天室設定）就開它，不然打開那個功能
        if m.OpenSettings then m:OpenSettings() elseif m.OpenButton then m:OpenButton() end
        return
    end
    if not e.slash then return end
    local fn = FindSlash(e.slash)
    if not fn and not Loaded(e) and LoadAddOn then
        LoadAddOn(e.addon)
        fn = FindSlash(e.slash)
    end
    if fn then fn("") else P.Print(e.title .. "：找不到指令 " .. e.slash .. "（插件可能還沒載入，重新載入介面後再試）。") end
end

------------------------------------------------------------
-- 視窗
------------------------------------------------------------
local COLS, ROWS = 2, 5
local PER = COLS * ROWS
local CELL_W, CELL_H = 268, 76
local f, cells, catBtns, search
local cat, page = "全部", 1

local function Filtered()
    local q = search and strtrim(search:GetText() or ""):lower() or ""
    local out = {}
    for _, e in ipairs(LIST) do
        if Installed(e) and (cat == "全部" or e.cat == cat) then
            if q == "" or e.title:lower():find(q, 1, true) or Desc(e):lower():find(q, 1, true) then
                out[#out + 1] = e
            end
        end
    end
    return out
end

local Refresh

local function SmallCheck(parent, label)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetWidth(22)
    cb:SetHeight(22)
    cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 0, 1)
    cb.label:SetText(label)
    cb:SetHitRectInsets(0, -cb.label:GetStringWidth() - 4, 0, 0)
    return cb
end

local function MakeCell(i)
    local c = CreateFrame("Frame", nil, f)
    c:SetWidth(CELL_W)
    c:SetHeight(CELL_H)
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    c:SetPoint("TOPLEFT", f, "TOPLEFT", 132 + col * (CELL_W + 8), -72 - row * (CELL_H + 6))
    c:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    c:SetBackdropColor(0.05, 0.05, 0.08, 0.85)
    c:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.9)
    c:EnableMouse(true)

    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetWidth(36)
    c.icon:SetHeight(36)
    c.icon:SetPoint("TOPLEFT", 8, -8)
    c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.iconBorder = c:CreateTexture(nil, "OVERLAY")
    c.iconBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    c.iconBorder:SetWidth(62)
    c.iconBorder:SetHeight(62)
    c.iconBorder:SetPoint("CENTER", c.icon, "CENTER", 0, 0)

    c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.title:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 0)
    c.title:SetPoint("RIGHT", c, "RIGHT", -8, 0)
    c.title:SetJustifyH("LEFT")
    c.desc = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.desc:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3)
    c.desc:SetPoint("RIGHT", c, "RIGHT", -8, 0)
    c.desc:SetHeight(24)
    c.desc:SetJustifyH("LEFT")
    c.desc:SetJustifyV("TOP")

    c.on = SmallCheck(c, "啟用")
    c.on:SetPoint("BOTTOMLEFT", 6, 3)
    c.on:SetScript("OnClick", function(self)
        if c.e then SetOn(c.e, self:GetChecked() and true or false) end
        Refresh()
    end)
    c.mm = SmallCheck(c, "小地圖")
    c.mm:SetPoint("LEFT", c.on, "RIGHT", 34, 0)
    c.mm:SetScript("OnClick", function(self)
        if c.e then SetMm(c.e, self:GetChecked() and true or false) end
        Refresh()
    end)
    c.open = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
    c.open:SetWidth(60)
    c.open:SetHeight(20)
    c.open:SetText("設定")
    c.open:SetPoint("BOTTOMRIGHT", -6, 5)
    c.open:SetScript("OnClick", function() if c.e then Open(c.e) end end)
    c.status = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.status:SetPoint("RIGHT", c.open, "LEFT", -4, 0)

    c:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(e.title)
        GameTooltip:AddLine(Desc(e), 1, 1, 1, true)
        GameTooltip:AddLine("插件：" .. e.addon, 0.6, 0.6, 0.6)
        if e.slash then GameTooltip:AddLine("指令：" .. e.slash, 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

local function Build()
    f = CreateFrame("Frame", "PlusHubFrame", UIParent)
    f:SetWidth(132 + COLS * (CELL_W + 8) + 14)
    f:SetHeight(72 + ROWS * (CELL_H + 6) + 52)
    f:SetPoint("CENTER")
    f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "PlusHubFrame")

    local header = f:CreateTexture(nil, "ARTWORK")
    header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    header:SetWidth(300)
    header:SetHeight(64)
    header:SetPoint("TOP", 0, 12)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", header, "TOP", 0, -14)
    title:SetText("插件總覽")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    -- 上方：搜尋
    local sl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sl:SetPoint("TOPLEFT", 136, -44)
    sl:SetText("搜尋：")
    search = CreateFrame("EditBox", "PlusHubSearch", f, "InputBoxTemplate")
    search:SetWidth(180)
    search:SetHeight(20)
    search:SetAutoFocus(false)
    search:SetPoint("LEFT", sl, "RIGHT", 8, 0)
    search:SetScript("OnTextChanged", function() page = 1 Refresh() end)
    search:SetScript("OnEscapePressed", search.ClearFocus)
    search:SetScript("OnEnterPressed", search.ClearFocus)

    -- 左邊：分類
    local cl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cl:SetPoint("TOPLEFT", 22, -44)
    cl:SetText("分類")
    catBtns = {}
    for i, name in ipairs(CATS) do
        local b = CreateFrame("Button", "PlusHubCat" .. i, f, "UIPanelButtonTemplate")
        b:SetWidth(98)
        b:SetHeight(24)
        b:SetPoint("TOPLEFT", 20, -62 - (i - 1) * 30)
        b:SetText(name)
        b:SetScript("OnClick", function() cat, page = name, 1 Refresh() end)
        catBtns[name] = b
    end

    cells = {}
    for i = 1, PER do cells[i] = MakeCell(i) end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d)
        page = page - d
        Refresh()
    end)

    -- 下方：翻頁、重新載入、總覽自己的小地圖按鈕
    f.prev = CreateFrame("Button", nil, f)
    f.prev:SetWidth(28)
    f.prev:SetHeight(28)
    f.prev:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    f.prev:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
    f.prev:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled")
    f.prev:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    f.prev:SetPoint("BOTTOMLEFT", 300, 16)
    f.prev:SetScript("OnClick", function() page = page - 1 Refresh() end)
    f.pageText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.pageText:SetPoint("LEFT", f.prev, "RIGHT", 8, 0)
    f.next = CreateFrame("Button", nil, f)
    f.next:SetWidth(28)
    f.next:SetHeight(28)
    f.next:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    f.next:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
    f.next:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Disabled")
    f.next:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    f.next:SetPoint("LEFT", f.pageText, "RIGHT", 8, 0)
    f.next:SetScript("OnClick", function() page = page + 1 Refresh() end)

    f.profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.profBtn:SetWidth(90)
    f.profBtn:SetHeight(22)
    f.profBtn:SetText("配置檔")
    f.profBtn:SetPoint("BOTTOMLEFT", 186, 18)
    f.profBtn:SetScript("OnClick", function() PlusHub.Profiles() end)

    f.reload = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.reload:SetWidth(120)
    f.reload:SetHeight(22)
    f.reload:SetText("重新載入介面")
    f.reload:SetPoint("BOTTOMRIGHT", -20, 18)
    f.reload:SetScript("OnClick", function() ReloadUI() end)
    f.reloadNote = f:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
    f.reloadNote:SetPoint("RIGHT", f.reload, "LEFT", -6, 0)
    f.reloadNote:SetText("插件清單有改動")

    f.hubMm = SmallCheck(f, "總覽的小地圖按鈕")
    f.hubMm:SetPoint("BOTTOMLEFT", 18, 16)
    f.hubMm:SetScript("OnClick", function(self)
        P.db.minimap.hub = P.db.minimap.hub or {}
        P.db.minimap.hub.hide = not self:GetChecked()
        P.UpdateMinimap("hub")
    end)

    f:SetScript("OnShow", function() Refresh() end)
end

function Refresh()
    if not f then return end
    local list = Filtered()
    local pages = math.max(1, math.ceil(#list / PER))
    if page > pages then page = pages end
    if page < 1 then page = 1 end
    for name, b in pairs(catBtns) do
        if name == cat then b:LockHighlight() else b:UnlockHighlight() end
    end
    for i, c in ipairs(cells) do
        local e = list[(page - 1) * PER + i]
        c.e = e
        if e then
            local m = Module(e)
            c.icon:SetTexture(Icon(e))
            c.title:SetText(e.title)
            c.desc:SetText(Desc(e))
            local on = IsOn(e)
            c.on:SetChecked(on)
            c.icon:SetDesaturated(not on)
            local mmb = MinimapFrame(e)
            if mmb then
                c.mm:Enable()
                c.mm.label:SetTextColor(1, 1, 1)
                c.mm:SetChecked(MmShown(e))
            else
                c.mm:Disable()
                c.mm.label:SetTextColor(0.5, 0.5, 0.5)
                c.mm:SetChecked(false)
            end
            if CanOpen(e) then c.open:Enable() else c.open:Disable() end
            -- 狀態：插件清單勾了但還沒載入／取消勾選但還在跑
            local st = ""
            if not Loaded(e) and AddonEnabled(e) then st = "|cffffd100重新載入後生效|r"
            elseif Loaded(e) and not AddonEnabled(e) then st = "|cffff6060重新載入後關閉|r"
            elseif not Loaded(e) then st = "未載入" end
            c.status:SetText(st)
            c:Show()
        else
            c:Hide()
        end
    end
    f.pageText:SetText(format("第 %d / %d 頁", page, pages))
    if page > 1 then f.prev:Enable() else f.prev:Disable() end
    if page < pages then f.next:Enable() else f.next:Disable() end
    if needReload then f.reloadNote:Show() else f.reloadNote:Hide() end
    f.hubMm:SetChecked(not (P.db.minimap.hub and P.db.minimap.hub.hide))
end

------------------------------------------------------------
-- 對外：PlusHub.Toggle()（Plus 核心的 P.ToggleSettings 會呼叫）
------------------------------------------------------------
PlusHub = {}
function PlusHub.Toggle()
    if not f then Build() end
    if f:IsShown() then f:Hide() else f:Show() end
end
PlusHub.List = LIST

------------------------------------------------------------
-- 配置檔：把插件設定存成配置檔、匯出成文字（可以單獨一個插件或全部）、貼上文字匯入
--   只帶「設定」，不帶紀錄和個人資料：SC 的配置檔／序列／亮燈規則、即時通聊天紀錄、戰鬥紀錄、拍賣價格資料庫…都不包含
--   EXPORT[插件]：vars＝存檔變數；only[變數]＝只帶這幾個欄位（白名單）
--   Plus 系列：DUIPlusDB[模組]＋那個模組的小地圖按鈕、啟用；PLUS_SKIP＝不帶的欄位（紀錄）
------------------------------------------------------------
local EXPORT = {
    DragonUI = { vars = { "DragonUIDB" } },
    ElvUI_NamePlates = { vars = { "ElvNP_DB", "ElvNP_PrivateDB", "ElvNP_CharDB" } },
    Parrot = { vars = { "ParrotDB" } },
    MinimapButtonBar = { vars = { "MinimapButtonBarDB" } },
    ["DBM-Core"] = { vars = { "DBM_AllSavedOptions", "DBM_MinimapIcon", "DBT_AllPersistentOptions", "DBM_SpellTimers_Settings" } },
    ["3DHudMap"] = { vars = { "HudMap3DDB" } },
    PallyPower = { vars = { "PallyPowerDB", "PallyPower_SavedPresets" } },
    -- SC：只帶介面設定（面板外觀、位置、DBM 警示…）；配置檔、序列、亮燈規則、按鍵都不帶
    SeqCast = { vars = { "SeqCastDB" }, only = { SeqCastDB = {
        "dbm", "dbmPrewarn", "dbmSound", "dbmSpecialOnly", "extraBigMode", "keyPanel", "keyPanelPos", "locked",
        "minimapAngle", "minimapHide", "panelLayout", "procCenter", "resetOnCombatEnd", "scale", "showAlertFrame",
        "showFocusCasts", "showTargetCasts", "interruptSound", "collapsed", "floatCfg" } } },
    KeyBoardBar = { vars = { "KeyBoardBarDB" } },
    MYGear = { vars = { "MYGearDB" }, only = { MYGearDB = { "settings" } } },
    Auctionator = { vars = { "AUCTIONATOR_SAVEDVARS", "AUCTIONATOR_SHOPPING_LISTS", "AUCTIONATOR_STACKING_PREFS",
        "AUCTIONATOR_SHOW_ST_PRICE", "AUCTIONATOR_ENABLE_ALT", "AUCTIONATOR_OPEN_ALL_BAGS", "AUCTIONATOR_DEF_DURATION",
        "AUCTIONATOR_SHOW_TIPS", "AUCTIONATOR_V_TIPS", "AUCTIONATOR_A_TIPS", "AUCTIONATOR_D_TIPS", "AUCTIONATOR_SHIFT_TIPS",
        "AUCTIONATOR_DE_DETAILS_TIPS", "AUCTIONATOR_DEFTAB" } },
    Postal = { vars = { "Postal3DB" } },
}
local PLUS_SKIP = {
    chat = { chats = true, lastRaid = true, lastParty = true },
    raidtools = { roster = true, changed = true, cdState = true, loot = true },
}

-- 可以選的項目（照總覽的順序；同一個插件只列一次）
local function ExportItems()
    local out, seen = {}, {}
    for _, e in ipairs(LIST) do
        if Installed(e) then
            local id = e.key and ("plus:" .. e.key) or e.addon
            if not seen[id] and (e.key or EXPORT[e.addon]) then
                seen[id] = true
                out[#out + 1] = { id = id, title = e.title, e = e }
            end
        end
    end
    return out
end

local function Copy(v, depth)
    if type(v) ~= "table" then return v end
    depth = depth or 0
    if depth > 40 then return nil end
    local t = {}
    for k, x in pairs(v) do
        local kt, xt = type(k), type(x)
        if (kt == "string" or kt == "number") and (xt == "table" or xt == "string" or xt == "number" or xt == "boolean") then
            t[k] = Copy(x, depth + 1)
        end
    end
    return t
end

-- 收集：ids＝{ [項目] = true } → 配置檔內容
local function Collect(ids)
    local data = { v = 1, t = date("%Y-%m-%d %H:%M"), addons = {}, plus = {} }
    for _, it in ipairs(ExportItems()) do
        if ids[it.id] then
            local e = it.e
            if e.key then
                local src = P.db[e.key]
                local db = Copy(src)
                for k in pairs(PLUS_SKIP[e.key] or {}) do if db then db[k] = nil end end
                data.plus[e.key] = { db = db, mm = Copy(P.db.minimap[e.key]), en = P.db.enabled[e.key] }
                -- 視窗位置（即時通、各設定視窗…）存在共用的 P.db.windows，不在模組自己的設定裡：一起帶
                data.windows = data.windows or Copy(P.db.windows)
            elseif Loaded(e) then
                local spec = EXPORT[e.addon]
                local vars = {}
                for _, n in ipairs(spec.vars) do
                    local g = _G[n]
                    local only = spec.only and spec.only[n]
                    if only and type(g) == "table" then
                        local t = {}
                        for _, k in ipairs(only) do t[k] = Copy(g[k]) end
                        vars[n] = t
                    elseif g ~= nil then
                        vars[n] = Copy(g)
                    end
                end
                data.addons[e.addon] = { vars = vars }
            end
        end
    end
    return data
end

-- 照角色分設定檔的插件（AceDB：Postal、首領抬頭地圖…）：配置檔來自別的角色時，目前角色對不到設定檔，
-- 等於沒套用 → 目前角色沒有對應的話，指到 Default（沒有 Default 而且只有一個設定檔就指到那個）
local function FixProfileKeys(v)
    if type(v) ~= "table" or type(v.profiles) ~= "table" then return end
    local me = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
    local target
    if v.profiles.Default then
        target = "Default"
    else
        local only, n = nil, 0
        for k in pairs(v.profiles) do only, n = k, n + 1 end
        if n == 1 then target = only end
    end
    if not target then return end
    for _, map in ipairs({ "profileKeys", "currentProfile" }) do
        if type(v[map]) == "table" and v[map][me] == nil then v[map][me] = target end
    end
end

-- 套用：Plus 模組的紀錄（PLUS_SKIP）、白名單外的欄位保留現在的；套用後要重新載入介面
local function Apply(data)
    local names = {}
    for key, p in pairs(data.plus or {}) do
        if P.modules[key] then
            local new = type(p.db) == "table" and Copy(p.db) or {}
            local cur = P.db[key] or {}
            for k in pairs(PLUS_SKIP[key] or {}) do new[k] = cur[k] end
            P.db[key] = new
            if p.mm then P.db.minimap[key] = Copy(p.mm) end
            if p.en ~= nil then P.db.enabled[key] = p.en end
            names[#names + 1] = P.modules[key].label or key
        end
    end
    -- 視窗位置：配置檔裡有的才換，其他視窗維持現在的位置
    if type(data.windows) == "table" then
        P.db.windows = P.db.windows or {}
        for name, pos in pairs(data.windows) do
            if type(pos) == "table" then P.db.windows[name] = Copy(pos) end
        end
    end
    for addon, a in pairs(data.addons or {}) do
        local spec = EXPORT[addon]
        if spec and IsAddOnLoaded(addon) then
            for n, v in pairs(a.vars or {}) do
                local only = spec.only and spec.only[n]
                if only then
                    local g = type(_G[n]) == "table" and _G[n] or {}
                    for _, k in ipairs(only) do
                        if type(v) == "table" and v[k] ~= nil then g[k] = Copy(v[k]) end
                    end
                    _G[n] = g
                else
                    _G[n] = Copy(v)
                end
                FixProfileKeys(_G[n])
            end
            names[#names + 1] = addon
        end
    end
    return names
end

------------------------------------------------------------
-- 文字格式：PLUSCFG1: 後面接資料（只有字串、數字、true/false、表格；不會執行任何程式碼）
--   字串裡的 \ " | 和控制字元寫成 \十進位（| 在輸入框裡會被當成顏色碼）
------------------------------------------------------------
local function Esc(s)
    return (s:gsub('[%c\\"|]', function(c) return "\\" .. string.byte(c) .. ";" end))
end
local function Ser(v, out, depth)
    local t = type(v)
    if t == "string" then
        out[#out + 1] = '"' .. Esc(v) .. '"'
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then v = 0 end
        out[#out + 1] = string.format("%.10g", v)
    elseif t == "boolean" then
        out[#out + 1] = v and "T" or "F"
    elseif t == "table" then
        if depth > 40 then out[#out + 1] = "{}" return end
        out[#out + 1] = "{"
        for k, x in pairs(v) do
            local kt, xt = type(k), type(x)
            if (kt == "string" or kt == "number") and (xt == "table" or xt == "string" or xt == "number" or xt == "boolean") then
                Ser(k, out, depth + 1)
                out[#out + 1] = "="
                Ser(x, out, depth + 1)
                out[#out + 1] = ";"
            end
        end
        out[#out + 1] = "}"
    else
        out[#out + 1] = "F"
    end
end
local function Encode(data)
    local out = { "PLUSCFG1:" }
    Ser(data, out, 0)
    return table.concat(out)
end
-- 解析（自己寫的，只認上面的格式；格式錯回傳 nil）
local function Decode(s)
    s = strtrim(s or "")
    if s:sub(1, 9) ~= "PLUSCFG1:" then return nil, "不是配置檔文字（要以 PLUSCFG1: 開頭）" end
    local i = 10
    local Value
    local function Skip()
        local _, e = s:find("^[\r\n\t ]*", i)
        i = e + 1
    end
    function Value(depth)
        if depth > 60 then error("太多層") end
        Skip()
        local c = s:sub(i, i)
        if c == '"' then
            local j = i + 1
            local buf = {}
            while true do
                local ch = s:sub(j, j)
                if ch == "" then error("字串沒有結束") end
                if ch == '"' then break end
                if ch == "\\" then
                    local num, e = s:match("^(%d+);()", j + 1)
                    if not num then error("跳脫字元錯誤") end
                    buf[#buf + 1] = string.char(tonumber(num) % 256)
                    j = e
                else
                    local k = s:find('["\\]', j) or (#s + 1)
                    buf[#buf + 1] = s:sub(j, k - 1)
                    j = k
                end
            end
            i = j + 1
            return table.concat(buf)
        elseif c == "T" then i = i + 1 return true
        elseif c == "F" then i = i + 1 return false
        elseif c == "{" then
            i = i + 1
            local t = {}
            while true do
                Skip()
                if s:sub(i, i) == "}" then i = i + 1 return t end
                local k = Value(depth + 1)
                Skip()
                if s:sub(i, i) ~= "=" then error("缺少 =") end
                i = i + 1
                local v = Value(depth + 1)
                Skip()
                if s:sub(i, i) ~= ";" then error("缺少 ;") end
                i = i + 1
                if type(k) == "string" or type(k) == "number" then t[k] = v end
            end
        else
            local num, e = s:match("^(%-?[%d%.]+[eE]?[%+%-]?%d*)()", i)
            local n = num and tonumber(num)
            if not n then error("看不懂的內容（第 " .. i .. " 個字）") end
            i = e
            return n
        end
    end
    local ok, res = pcall(Value, 0)
    if not ok then return nil, tostring(res):gsub("^.-:%d+: ", "") end
    if type(res) ~= "table" or res.v ~= 1 then return nil, "版本不對" end
    return res
end

-- 內建預設：配置檔清單最上面固定一個；新帳號第一次登入會問要不要套用（資料在 DEFAULT_CFG，檔案最下面）
local BUILTIN = "內建預設"
local DEFAULT_CFG
local function ProfileData(name)
    if name == BUILTIN then return DEFAULT_CFG and Decode(DEFAULT_CFG) end
    return db.profiles[name]
end

------------------------------------------------------------
-- 配置檔視窗
------------------------------------------------------------
local pf, textDlg
local selProfile
local checked = {}

StaticPopupDialogs["PLUSHUB_SAVE_PROFILE"] = {
    text = "配置檔名稱：",
    button1 = OKAY, button2 = CANCEL,
    hasEditBox = 1, maxLetters = 32,
    OnShow = function(self) self.editBox:SetText(date("%m/%d %H:%M")) self.editBox:SetFocus() self.editBox:HighlightText() end,
    OnAccept = function(self) PlusHub.SaveProfile(self.editBox:GetText()) end,
    EditBoxOnEnterPressed = function(self) PlusHub.SaveProfile(self:GetText()) self:GetParent():Hide() end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}
StaticPopupDialogs["PLUSHUB_APPLY"] = {
    text = "套用「%s」的設定？（%s）\n套用後要重新載入介面。",
    button1 = "套用並重新載入", button2 = CANCEL,
    OnAccept = function(self, data)
        local names = Apply(data)
        if #names == 0 then P.Print("配置檔裡沒有目前有裝的插件。") return end
        ReloadUI()
    end,
    timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}
StaticPopupDialogs["PLUSHUB_DEL_PROFILE"] = {
    text = "刪除配置檔「%s」？",
    button1 = YES, button2 = NO,
    OnAccept = function(self, name)
        db.profiles[name] = nil
        if selProfile == name then selProfile = nil end
        if pf then pf.Refresh() end
    end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local function Contents(data)
    local t = {}
    for key in pairs(data.plus or {}) do t[#t + 1] = (P.modules[key] and P.modules[key].label) or key end
    for a in pairs(data.addons or {}) do t[#t + 1] = a end
    table.sort(t)
    return t
end
local function AskApply(title, data)
    local list = Contents(data)
    local shown = #list > 6 and (table.concat({ unpack(list, 1, 6) }, "、") .. "…共 " .. #list .. " 個") or table.concat(list, "、")
    local d = StaticPopup_Show("PLUSHUB_APPLY", title, shown, data)
    if d then d.data = data end
end

-- 大輸入框：匯出（全選好讓你 Ctrl+C）／匯入（貼上後按套用）
local function TextDialog(mode, text)
    if not textDlg then
        local d = CreateFrame("Frame", "PlusHubText", UIParent)
        d:SetWidth(520)
        d:SetHeight(380)
        d:SetPoint("CENTER")
        d:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
        d:SetFrameStrata("FULLSCREEN_DIALOG")
        d:EnableMouse(true)
        d:SetMovable(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", d.StartMoving)
        d:SetScript("OnDragStop", d.StopMovingOrSizing)
        tinsert(UISpecialFrames, "PlusHubText")
        d.title = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        d.title:SetPoint("TOP", 0, -18)
        local sf = CreateFrame("ScrollFrame", "PlusHubTextScroll", d, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 20, -40)
        sf:SetPoint("BOTTOMRIGHT", -40, 50)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetMaxLetters(0)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(450)
        eb:SetScript("OnEscapePressed", function() d:Hide() end)
        sf:SetScrollChild(eb)
        d.eb = eb
        d.apply = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
        d.apply:SetWidth(120)
        d.apply:SetHeight(22)
        d.apply:SetText("套用匯入")
        d.apply:SetPoint("BOTTOMLEFT", 20, 18)
        d.apply:SetScript("OnClick", function()
            local data, err = Decode(eb:GetText())
            if not data then P.Print("匯入失敗：" .. tostring(err)) return end
            d:Hide()
            AskApply("匯入的設定", data)
        end)
        d.save = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
        d.save:SetWidth(140)
        d.save:SetHeight(22)
        d.save:SetText("存成配置檔（不套用）")
        d.save:SetPoint("LEFT", d.apply, "RIGHT", 6, 0)
        d.save:SetScript("OnClick", function()
            local data, err = Decode(eb:GetText())
            if not data then P.Print("匯入失敗：" .. tostring(err)) return end
            local name = "匯入 " .. date("%m/%d %H:%M")
            db.profiles[name] = data
            selProfile = name
            P.Print("已存成配置檔「" .. name .. "」。")
            d:Hide()
            if pf then pf.Refresh() end
        end)
        local close = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
        close:SetWidth(80)
        close:SetHeight(22)
        close:SetText(CLOSE)
        close:SetPoint("BOTTOMRIGHT", -20, 18)
        close:SetScript("OnClick", function() d:Hide() end)
        textDlg = d
    end
    local d = textDlg
    if mode == "export" then
        d.title:SetText("匯出：按 Ctrl+A 全選、Ctrl+C 複製")
        d.apply:Hide()
        d.save:Hide()
        d.eb:SetText(text or "")
        d:Show()
        d.eb:SetFocus()
        d.eb:HighlightText()
    else
        d.title:SetText("匯入：把配置檔文字貼上（Ctrl+V）")
        d.apply:Show()
        d.save:Show()
        d.eb:SetText("")
        d:Show()
        d.eb:SetFocus()
    end
end

local function BuildProfiles()
    pf = CreateFrame("Frame", "PlusHubProfiles", UIParent)
    pf:SetWidth(600)
    pf:SetHeight(470)
    pf:SetPoint("CENTER")
    pf:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    pf:SetFrameStrata("DIALOG")
    pf:SetToplevel(true)
    pf:EnableMouse(true)
    pf:SetMovable(true)
    pf:RegisterForDrag("LeftButton")
    pf:SetScript("OnDragStart", pf.StartMoving)
    pf:SetScript("OnDragStop", pf.StopMovingOrSizing)
    pf:Hide()
    tinsert(UISpecialFrames, "PlusHubProfiles")
    local header = pf:CreateTexture(nil, "ARTWORK")
    header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    header:SetWidth(260)
    header:SetHeight(64)
    header:SetPoint("TOP", 0, 12)
    local title = pf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", header, "TOP", 0, -14)
    title:SetText("配置檔")
    local close = CreateFrame("Button", nil, pf, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    local function Btn(text, w, onClick)
        local b = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        b:SetWidth(w)
        b:SetHeight(22)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end

    -- 左：存好的配置檔
    local ll = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ll:SetPoint("TOPLEFT", 22, -40)
    ll:SetText("存好的配置檔（所有角色共用）")
    pf.profBtns = {}
    for i = 1, 10 do
        local b = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        b:SetWidth(180)
        b:SetHeight(22)
        b:SetPoint("TOPLEFT", 20, -56 - (i - 1) * 26)
        b:SetScript("OnClick", function(self) selProfile = self.name pf.Refresh() end)
        pf.profBtns[i] = b
    end
    pf.profInfo = pf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pf.profInfo:SetPoint("TOPLEFT", 22, -322)
    pf.profInfo:SetWidth(180)
    pf.profInfo:SetJustifyH("LEFT")
    pf.load = Btn("載入", 88, function()
        local d = selProfile and ProfileData(selProfile)
        if d then AskApply(selProfile, d) end
    end)
    pf.load:SetPoint("TOPLEFT", 20, -380)
    pf.del = Btn("刪除", 88, function()
        if not selProfile or selProfile == BUILTIN then return end
        local d = StaticPopup_Show("PLUSHUB_DEL_PROFILE", selProfile, nil, selProfile)
        if d then d.data = selProfile end
    end)
    pf.del:SetPoint("LEFT", pf.load, "RIGHT", 4, 0)
    pf.exp = Btn("匯出這個配置檔", 180, function()
        local d = selProfile and ProfileData(selProfile)
        if d then TextDialog("export", Encode(d)) end
    end)
    pf.exp:SetPoint("TOPLEFT", 20, -406)

    -- 右：目前的設定要包含哪些插件
    local rl = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rl:SetPoint("TOPLEFT", 222, -40)
    rl:SetText("目前的設定：勾選要包含的插件（可以只勾一個）")
    pf.checks = {}
    local all = Btn("全選", 60, function() for _, it in ipairs(ExportItems()) do checked[it.id] = true end pf.Refresh() end)
    all:SetPoint("TOPRIGHT", -84, -36)
    local none = Btn("全不選", 64, function() wipe(checked) pf.Refresh() end)
    none:SetPoint("LEFT", all, "RIGHT", 4, 0)
    pf.saveNew = Btn("存成新配置檔", 120, function()
        if not next(checked) then P.Print("先勾選要包含的插件。") return end
        StaticPopup_Show("PLUSHUB_SAVE_PROFILE")
    end)
    pf.saveNew:SetPoint("BOTTOMLEFT", 222, 40)
    pf.expNow = Btn("匯出勾選的", 110, function()
        if not next(checked) then P.Print("先勾選要包含的插件。") return end
        TextDialog("export", Encode(Collect(checked)))
    end)
    pf.expNow:SetPoint("LEFT", pf.saveNew, "RIGHT", 4, 0)
    pf.imp = Btn("匯入…", 80, function() TextDialog("import") end)
    pf.imp:SetPoint("LEFT", pf.expNow, "RIGHT", 4, 0)
    local note = pf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 222, 18)
    note:SetWidth(360)
    note:SetJustifyH("LEFT")
    note:SetText("只帶設定，不帶紀錄：SC 的配置檔／序列、聊天紀錄、戰鬥紀錄、拍賣價格…都不包含。")

    function pf.Refresh()
        -- 左：配置檔
        local names = {}
        for n in pairs(db.profiles) do if n ~= BUILTIN then names[#names + 1] = n end end
        table.sort(names)
        if DEFAULT_CFG then table.insert(names, 1, BUILTIN) end
        for i, b in ipairs(pf.profBtns) do
            local n = names[i]
            b.name = n
            if n then
                b:SetText(n)
                if n == selProfile then b:LockHighlight() else b:UnlockHighlight() end
                b:Show()
            else
                b:Hide()
            end
        end
        local d = selProfile and ProfileData(selProfile)
        if d then
            local list = Contents(d)
            pf.profInfo:SetText((selProfile == BUILTIN and "插件內建的預設設定（不能刪除）" or ("存於 " .. (d.t or "?"))) .. "\n包含 " .. #list .. " 個：" .. table.concat(list, "、", 1, math.min(#list, 8)) .. (#list > 8 and "…" or ""))
            pf.load:Enable() pf.exp:Enable()
            if selProfile == BUILTIN then pf.del:Disable() else pf.del:Enable() end
        else
            pf.profInfo:SetText(#names == 0 and "還沒有配置檔：右邊勾選插件後按「存成新配置檔」。" or "點一個配置檔來選取。")
            pf.load:Disable() pf.del:Disable() pf.exp:Disable()
        end
        -- 右：插件勾選（兩欄）
        local items = ExportItems()
        local rows = math.ceil(#items / 2)
        for i, it in ipairs(items) do
            local cb = pf.checks[i]
            if not cb then
                cb = CreateFrame("CheckButton", nil, pf, "UICheckButtonTemplate")
                cb:SetWidth(22)
                cb:SetHeight(22)
                cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                cb.label:SetPoint("LEFT", cb, "RIGHT", 0, 1)
                cb:SetScript("OnClick", function(self) checked[self.id] = self:GetChecked() and true or nil end)
                pf.checks[i] = cb
            end
            local col, row = math.floor((i - 1) / rows), (i - 1) % rows
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", 218 + col * 180, -56 - row * 20)
            cb.id = it.id
            cb.label:SetText(it.title)
            cb:SetHitRectInsets(0, -math.min(150, cb.label:GetStringWidth() + 4), 0, 0)
            cb:SetChecked(checked[it.id])
            cb:Show()
        end
        for i = #items + 1, #pf.checks do pf.checks[i]:Hide() end
    end
    pf:SetScript("OnShow", pf.Refresh)
end

function PlusHub.SaveProfile(name)
    name = strtrim(name or "")
    if name == "" then return end
    db.profiles[name] = Collect(checked)
    selProfile = name
    P.Print("已存配置檔「" .. name .. "」。")
    if pf then pf.Refresh() end
end
function PlusHub.Profiles()
    if not pf then BuildProfiles() end
    if pf:IsShown() then pf:Hide() else pf:Show() end
end


SLASH_PLUSHUB1 = "/hub"
SLASH_PLUSHUB2 = "/插件"
SlashCmdList.PLUSHUB = function() PlusHub.Toggle() end

-- 登入：建立總覽的小地圖按鈕；其他插件的小地圖按鈕照設定隱藏（有些插件比較晚才建按鈕，3 秒後再套一次）
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    local fresh = PlusHubDB == nil   -- 這個帳號第一次裝總覽
    PlusHubDB = PlusHubDB or {}
    db = PlusHubDB
    if not fresh then db.defaultAsked = true end   -- 已經在用的帳號不打擾，要用就到配置檔選「內建預設」
    db.mm = db.mm or {}
    db.profiles = db.profiles or {}
    P.MinimapButton("hub", "Interface\\Icons\\Trade_Engineering", "插件總覽",
        { "所有自製插件：啟用、小地圖按鈕、設定" }, function() PlusHub.Toggle() end, 215)
    P.UpdateMinimap("hub")
    for _, e in ipairs(LIST) do ApplyMm(e) end
    local t = 0
    ev:SetScript("OnUpdate", function(self, el)
        t = t + el
        if t < 3 then return end
        self:SetScript("OnUpdate", nil)
        for _, e in ipairs(LIST) do ApplyMm(e) end
        -- 新帳號：問一次要不要套用內建預設
        if not db.defaultAsked and DEFAULT_CFG then
            db.defaultAsked = true
            local data = Decode(DEFAULT_CFG)
            if data then
                local d = StaticPopup_Show("PLUSHUB_APPLY", "內建預設（第一次使用）", "聊天框位置、即時通、團隊框架、DBM、SC 外觀…", data)
                if d then d.data = data end
            end
        end
    end)
end)

------------------------------------------------------------
-- 內建預設的內容：插件總覽「匯出」的文字（PLUSCFG1:…），已去掉角色名；要換預設就整段換掉
------------------------------------------------------------
DEFAULT_CFG = [==[
PLUSCFG1:{"plus"={"castlat"={"db"={"color"="red";"sound"=F;"soundKey"="tick";"known"={"CastingBarFrame"=T;};"ticks"=T;"maxRatio"=40;"alpha"=0.6;};};"chatbar"={"db"={"pos"={1="LEFT";2="LEFT";3=5.571256734;4=-162.8836371;};};"en"=T;};"lfg"={"db"={"show"=T;"pos"={1="TOP";2="TOP";3=0.992210967;4=0;};"hideIdle"=T;};"mm"={"spreadV1"=T;"angle"=225;};};"auramon"={"db"={"removed"={};"debuffs"=T;"tAllDebuffs"=F;"myDebuffs"=T;"safe"=T;"locked"=T;"size"=30;"extra"={};"pos_DUIPlusProcBar"={1="CENTER";2="CENTER";3=-142.0248244;4=-72.51814385;};"pos_DUIPlusMyDebuffBar"={1="CENTER";2="CENTER";3=-139.7037987;4=11.21686736;};"pos_DUIPlusDebuffBar"={1="CENTER";2="CENTER";3=165.9551586;4=-62.62637719;};"short"=T;"layout"={"mydebuff"={"perRow"=4;"timeSize"=13;"dir"="RIGHT";"rows"=2;"gap"=3;"grow"="UP";"showTime"=T;"countSize"=11;"border"=T;"alpha"=1;"timePos"="CENTER";"tooltip"=T;"cdAnim"=T;"size"=27;};"proc"={"perRow"=4;"timeSize"=13;"dir"="RIGHT";"rows"=2;"gap"=3;"grow"="UP";"showTime"=T;"countSize"=11;"border"=T;"alpha"=1;"timePos"="CENTER";"tooltip"=T;"cdAnim"=T;"size"=27;};"tbuff"={"perRow"=4;"timeSize"=13;"dir"="RIGHT";"rows"=2;"gap"=3;"grow"="UP";"showTime"=T;"countSize"=11;"border"=T;"alpha"=1;"timePos"="CENTER";"tooltip"=T;"cdAnim"=T;"size"=27;};"debuff"={"perRow"=4;"timeSize"=13;"dir"="RIGHT";"rows"=2;"gap"=3;"grow"="UP";"showTime"=T;"countSize"=11;"border"=T;"alpha"=1;"timePos"="CENTER";"tooltip"=T;"cdAnim"=T;"size"=27;};};"pos_DUIPlusTargetBuffBar"={1="CENTER";2="CENTER";3=164.3471284;4=19.03503991;};"attach"={};"rightCancel"=T;"tBuffs"=T;};"mm"={"spreadV1"=T;"angle"=255;};};"tooltip"={"db"={"guildRank"=T;"gs"=T;"spec"=T;"border"=T;"name"=T;"tot"=T;"ilvl"=T;"cursor"=F;"health"=T;};};"meter"={"db"={"maxBoss"=50;"maxRot"=600;"maxTrash"=5;"follow"=T;"bars"={1={"h"=175.000009;"off"=0;"scale"=1;"mode"="dmg";"w"=240.0000033;"pos"={1="TOPLEFT";2="TOPLEFT";3=1.167142255e-005;4=-34.72864429;};};};};"mm"={"spreadV1"=T;"angle"=165;};};"chat"={"db"={"tab"="group";"inputH"=17;"bgAlpha"=0.1;"sendW"=63;"rooms"={"@friend"={"sound"=T;"off"={};};"#loot"={"sound"=F;"off"={};};"#guild"={"sound"=F;"off"={};};"#raid"={"sound"=F;"off"={};};"#general"={"sound"=F;"off"={};};"#lfg"={"sound"=F;"off"={};};"#party"={"sound"=F;"off"={};};"@stranger"={"sound"=T;"off"={};};};"autoOpen"=F;"h"=196;"locked"=T;"mode"="full";"sound"=T;"secOrder"={1="friend";2="stranger";};"barOpts"=F;"listW"=76;"collapsed"={"friend"=T;"stranger"=T;};"hideInChat"=F;"sendSize"=15;"inputSize"=10;"chatW"=325;"hideChat"=T;"fontSize"=14;};"mm"={"spreadV1"=T;"angle"=195;};};"dispel"={"db"={};"mm"={"spreadV1"=T;"angle"=135;};};"phrase"={"db"={"channel"="yell";};"mm"={"spreadV1"=T;"angle"=300;};};"foreign"={"db"={"count"=5257;"say"=T;"sameFaction"=F;"channel"=T;"yell"=T;};};"abbr"={"db"={"hideForeign"=T;"mode"="replace";};"en"=T;};"gear"={"db"={"showChar"=T;"showInspect"=T;};"mm"={"spreadV1"=T;"angle"=15;};};"raid"={"db"={"locked"=T;"cell"={"appearance"={"outline"="shadow";"bgAlpha"=1;"scale"=1;"barMode"="class";"deathOn"=F;"targetHL"=T;"outOfRangeAlpha"=0.45;"texture"="cell";"healColor"={1=1;2=1;3=1;4=0.4;};"powerColor"={1=0.7;2=0.7;3=0.7;};"hoverHL"=T;"decimal"=0;"healPred"=T;"barColor"={1=0.2;2=0.2;3=0.2;};"highlightSize"=1;"lossColor"={1=0.667;2=0;3=0;};"mouseoverColor"={1=1;2=1;3=1;4=0.6;};"healCustom"=F;"lossAlpha"=1;"font"="default";"lossMode"="class_dark";"deathColor"={1=0.545;2=0;3=0;};"targetColor"={1=1;2=0.31;3=0.31;4=1;};"powerMode"="power";"barAlpha"=1;"auraAnim"=T;};"general"={"gps"=T;"tooltip"=T;"previewNum"=25;"tooltipCombat"=T;};"clicks"={1={"mod"="";"key"="Left";"action"="target";};2={"mod"="";"key"="Right";"action"="dispel1";};3={"mod"="shift";"key"="Right";"action"="dispel2";};4={"mod"="ctrl";"key"="Right";"action"="menu";};};"layouts"={"預設"={"showSolo"=T;"spacingY"=3;"indicators"={1={"enabled"=T;"point"="CENTER";"color"={1=1;2=1;3=1;};"colorMode"="custom";"rel"="CENTER";"x"=0;"key"="nameText";"showGroup"=F;"widthPct"=100;"y"=0;"size"=13;};2={"y"=0;"showTimer"=T;"point"="BOTTOM";"showBg"=T;"enabled"=T;"key"="statusText";"x"=0;"size"=11;};3={"enabled"=F;"point"="TOP";"color"={1=1;2=1;3=1;};"hideFull"=F;"rel"="CENTER";"x"=0;"key"="healthText";"format"="percent";"y"=-6;"size"=10;};4={"enabled"=F;"point"="BOTTOMRIGHT";"color"={1=1;2=1;3=1;};"hideFull"=T;"rel"="BOTTOMRIGHT";"x"=0;"key"="powerText";"format"="number";"y"=3;"size"=10;};5={"enabled"=F;"key"="healthThresholds";"value"=35;"color"={1=1;2=0;3=0;4=1;};"thickness"=1;};6={"y"=0;"hideDamager"=F;"point"="TOPLEFT";"enabled"=T;"rel"="TOPLEFT";"key"="roleIcon";"x"=0;"size"=11;};7={"y"=-10;"x"=1;"point"="TOPLEFT";"enabled"=T;"rel"="TOPLEFT";"hideInCombat"=T;"key"="leaderIcon";"size"=11;};8={"enabled"=F;"x"=4;"point"="BOTTOMRIGHT";"key"="combatIcon";"y"=-4;"rel"="BOTTOMRIGHT";"size"=16;};9={"enabled"=T;"x"=0;"point"="CENTER";"key"="readyCheckIcon";"y"=0;"rel"="CENTER";"size"=16;};10={"y"=3;"x"=0;"point"="TOP";"enabled"=T;"rel"="TOP";"key"="playerRaidIcon";"alpha"=77;"size"=14;};11={"y"=3;"x"=-14;"point"="TOP";"enabled"=F;"rel"="TOP";"key"="targetRaidIcon";"alpha"=77;"size"=14;};12={"enabled"=T;"x"=0;"point"="TOPLEFT";"key"="aggroBlink";"y"=0;"rel"="TOPLEFT";"size"=11;};13={"y"=-1;"x"=0;"point"="BOTTOMLEFT";"rel"="TOPLEFT";"height"=4;"key"="aggroBar";"enabled"=T;"width"=20;};14={"thickness"=2;"key"="aggroBorder";"enabled"=F;};15={"enabled"=T;"showDuration"=T;"point"="RIGHT";"width"=12;"rel"="RIGHT";"x"=2;"key"="externalCooldowns";"height"=20;"num"=2;"orientation"="right-to-left";"y"=5;};16={"enabled"=T;"showDuration"=T;"point"="LEFT";"width"=12;"rel"="LEFT";"x"=-2;"key"="defensiveCooldowns";"height"=20;"num"=2;"orientation"="left-to-right";"y"=5;};17={"enabled"=T;"point"="BOTTOMRIGHT";"rel"="BOTTOMRIGHT";"onlyMine"=T;"key"="dispels";"highlight"="gradient-half";"orientation"="right-to-left";"x"=0;"y"=4;"size"=12;};18={"enabled"=T;"num"=4;"onlyDispellable"=F;"excludeImportant"=T;"rel"="BOTTOMLEFT";"x"=1;"key"="debuffs";"point"="BOTTOMLEFT";"orientation"="left-to-right";"showDuration"=T;"y"=4;"size"=15;};19={"enabled"=T;"showDuration"=T;"point"="CENTER";"border"=2;"rel"="CENTER";"x"=0;"key"="raidDebuffs";"orientation"="left-to-right";"num"=1;"y"=3;"size"=22;};20={"y"=4;"x"=0;"point"="BOTTOMRIGHT";"enabled"=F;"orientation"="right-to-left";"rel"="BOTTOMRIGHT";"key"="missingBuffs";"size"=13;};21={"showDuration"=T;"point"="TOPRIGHT";"color"={1=0;2=1;3=0;4=1;};"auras"={1=48068;2=48066;3=41635;4=10060;5=6346;6=48441;7=48443;8=48451;9=53251;10=53563;11=53601;12=6940;13=1044;14=10278;15=49284;16=61301;17=16237;18=57933;19=54646;20=3411;21=50720;22=49016;23=34477;24=20707;};"rel"="TOPRIGHT";"key"="custommybuffs";"textSize"=11;"size"=12;"enabled"=T;"type"="icons";"auraType"="buff";"castBy"="me";"custom"=T;"width"=12;"y"=0;"x"=0;"name"="我的增益";"num"=3;"height"=12;"orientation"="right-to-left";"showStack"=T;"allClassV1"=T;};};"spacingX"=3;"showPlayer"=T;"barOrientation"="horizontal";"combineGroups"=F;"groupSpacing"=0;"anchor"="TOPRIGHT";"unitsPerColumn"=5;"groupFilter"={1=T;2=T;3=T;4=T;5=T;6=F;7=F;8=F;};"width"=60;"maxColumns"=8;"orientation"="horizontal";"height"=50;"sortBy"="group";"powerSize"=2;"pos"={1="LEFT";2="LEFT";3=308.7442482;4=175.0310666;};};};"rd"={};"rdCustom"={};"auto"={"party"="預設";"solo"="預設";"raid40"="預設";"raid10"="預設";"arena"="預設";"bg"="預設";"raid25"="預設";};};};"mm"={"spreadV1"=T;"angle"=105;};};"lockout"={"db"={"collapsed"={};"raidsOnly"=F;};"mm"={"spreadV1"=T;"angle"=135;};};"raidtools"={"db"={"extendSec"=10;"announceTanks"=F;"dbmPull"=T;"cdCustom"={"HUNTER"={"off"={};"cd"={};"add"={};};"WARRIOR"={"off"={};"cd"={};"add"={};};"ROGUE"={"off"={};"cd"={};"add"={};};"MAGE"={"off"={};"cd"={};"add"={};};"PRIEST"={"off"={};"cd"={};"add"={};};"WARLOCK"={"off"={};"cd"={};"add"={};};"SHAMAN"={"off"={};"cd"={};"add"={};};"DRUID"={"off"={};"cd"={};"add"={};};"PALADIN"={"off"={};"cd"={};"add"={};};"DEATHKNIGHT"={"off"={};"cd"={};"add"={};};};"setMainTank"=T;"tankIcons"={1=6;2=4;3=5;4=3;};"onlyProvided"=T;"cdShow"=T;"lootKind"="roll";"tankOrder"={};"page"="loot";"buffGroups"={};"cdGroups"={1=F;2=F;3=F;4=F;5=F;6=F;7=F;8=F;};"dkpMax"=100;"autoLoot"=T;"locked"=F;"pull"=10;"rollTime"=20;"lang"="en";"lootQuality"=4;};"mm"={"spreadV1"=T;"angle"=250;};};};"addons"={"3DHudMap"={"vars"={"HudMap3DDB"={"namespaces"={"Ping"={};"Party & Raid"={"profiles"={"Default"={"arrowToTarget"=F;"highlightTarget"=T;"healthBars"={"yoff"=0;"edgeSize"=7;"bgAlpha"=0.7;"hideWhenFull"=T;"width"=20;"show"=F;"height"=7;"hideWhenEmpty"=T;"inset"=1.8;"xoff"=0;};"highlightMouseover"=F;"showSpellTargets"=F;"iconSize"=24;"targetLabel"=F;"targetArrowColor"={1=1;2=1;3=1;4=0.4;};};};};"Range Markers"={"profiles"={"Default"={"enable"=T;"serial"=0;"markers"={};};};};"Player Icon"={"profiles"={"Default"={"pulseSpeed"=29;"texture"="minimapArrow";"rotationSpeed"=0;"color"={"a"=1;"b"=1;"g"=1;"r"=1;};"pulseSize"=1.6;"size"=32;};};};"Totem Ranges"={"profiles"={"Default"={"partyTotems"={"風懲圖騰"=T;"地縛圖騰"=T;"enable"=F;"戰慄圖騰"=T;"slotColor2"={1=0.7843137255;2=0.4745098039;3=0.168627451;4=0.7;};"火舌圖騰"=T;"憤怒圖騰"=T;"自然抗性圖騰"=T;"texture"="radius";"slotColor4"={1=0.5882352941;2=1;3=0;4=0.7;};"slotColor3"={1=0;2=0.5411764706;3=1;4=0.7;};"灼熱圖騰"=T;"熔岩圖騰"=T;"石甲圖騰"=T;"根基圖騰"=T;"法力之泉圖騰"=T;"抗火圖騰"=T;"抗寒圖騰"=T;"風怒圖騰"=T;"淨化圖騰"=T;"石爪圖騰"=T;"大地之力圖騰"=T;"法力之潮圖騰"=T;"治療之泉圖騰"=T;"slotColor1"={1=1;2=0.1411764706;3=0;4=0.7;};};"fireNova"={"enable"=F;"slotColor"={1=1;2=0.7;3=0;4=0.7;};"texture"="ring";};"myTotems"={"風懲圖騰"=T;"地縛圖騰"=T;"enable"=T;"戰慄圖騰"=T;"slotColor2"={1=0.7843137255;2=0.4745098039;3=0.168627451;4=0.7;};"火舌圖騰"=T;"憤怒圖騰"=T;"自然抗性圖騰"=T;"texture"="radius";"slotColor4"={1=0.5882352941;2=1;3=0;4=0.7;};"slotColor3"={1=0;2=0.5411764706;3=1;4=0.7;};"灼熱圖騰"=T;"熔岩圖騰"=T;"石甲圖騰"=T;"根基圖騰"=T;"法力之泉圖騰"=T;"抗火圖騰"=T;"抗寒圖騰"=T;"風怒圖騰"=T;"淨化圖騰"=T;"石爪圖騰"=T;"大地之力圖騰"=T;"法力之潮圖騰"=T;"治療之泉圖騰"=T;"slotColor1"={1=1;2=0.1411764706;3=0;4=0.7;};};};};};"AOE Healing"={"profiles"={"Default"={"spells"={"治療禱言"={"color"={1=1;2=0.88;3=0.36;4=0.7;};"size"=25;"enable"=T;"texture"="cyanstar";};"野性痊癒"={"color"={1=1;2=0.88;3=0.36;4=0.7;};"size"=25;"enable"=T;"texture"="cyanstar";};"治療鍊"={"color"={1=0.5;2=1;3=0;4=0.7;};"enable"=T;"size"=25;};"癒合禱言"={"color"={1=0.7;2=1;3=0;4=0.7;};"enable"=T;"size"=25;};"治療之環"={"color"={1=1;2=0.88;3=0.36;4=0.7;};"size"=25;"enable"=T;"texture"="cyanstar";};};};};};"Encounters"={"profiles"={"Default"={"zones"={"RubySanctum"={"Halion"={"meteorStrikeColor"={"a"=0.4;"b"=0;"g"=0.35;"r"=1;};"soulConsumptionEnabled"=T;"fieryCombustionColor"={"a"=0.4;"b"=0;"g"=0.35;"r"=1;};"fieryCombustionEnabled"=T;"soulConsumptionColor"={"a"=0.4;"b"=0.5;"g"=0.35;"r"=0;};};};"陣營勇士"={"北裂境獸群"={"fireColor"={"a"=0.6;"b"=0;"g"=0.2;"r"=0.7;};"bileEnabled"=T;"fireEnabled"=T;"bileColor"={"a"=0.6;"b"=0;"g"=0.7;"r"=0;};};};"奧杜亞"={"Yogg-Saron"={"maladyEnabled"=T;"maladyColor"={"a"=0.6;"b"=1;"g"=0.4;"r"=0.9;};};"Hodir"={"stormCloudColor"={"a"=0.6;"b"=0;"g"=1;"r"=1;};"stormCloudEnabled"=T;};"XT-002拆解者"={"gravityBombColor"={"a"=0.6;"b"=1;"g"=0.4;"r"=0.1;};"searingLightColor"={"a"=0.6;"b"=0.13;"g"=0.8;"r"=1;};"gravityBombEnabled"=T;"searingLightEnabled"=T;};"Freya"={"rootsEnabled"=T;"furyColor"={"a"=0.6;"b"=1;"g"=0.4;"r"=0.9;};"furyEnabled"=T;"rootsColor"={"a"=0.6;"b"=0.4;"g"=1;"r"=0.1;};};"威札斯將軍"={"markColor"={"a"=0.6;"b"=1;"g"=0.4;"r"=0.9;};"crashEnabled"=T;"markEnabled"=T;"crashColor"={"a"=0.6;"b"=1;"g"=0.4;"r"=0.1;};};};"冰冠城塞"={"巫妖王"={"shadowTrapColor"={"a"=0.8;"b"=0.9;"g"=0.3;"r"=0.4;};"harvestColor"={"a"=0.9;"b"=1;"g"=0.8;"r"=0.6;};"iceSphereEnabled"=T;"defileEnabled"=T;"necroticPlagueEnabled"=T;"ragingSpiritEnabled"=T;"harvestEnabled"=T;"ragingSpiritColor"={"a"=0.9;"b"=1;"g"=0.6;"r"=0.3;};"shadowTrapEnabled"=T;"defileColor"={"a"=0.8;"b"=0.9;"g"=0.3;"r"=0.4;};"iceSphereColor"={"a"=0.9;"b"=1;"g"=0.9;"r"=0.5;};"necroticPlagueColor"={"a"=0.4;"b"=0;"g"=0.6;"r"=0.8;};};"瓦莉絲瑞雅"={"manaVoidColor"={"a"=0.7;"b"=1;"g"=0.3;"r"=0.6;};"manaVoidEnabled"=T;};"血王子議會"={"fireArrowsColor"={"a"=0.8;"b"=0;"g"=0.8;"r"=1;};"princeArrowsColor"={"a"=0.8;"b"=0;"g"=0;"r"=1;};"princeArrowsEnabled"=T;"vortexesColor"={"a"=0.4;"b"=1;"g"=1;"r"=1;};"empoweredShockColor"={"a"=0.6;"b"=1;"g"=1;"r"=1;};"empoweredShockEnabled"=T;"fireArrowsEnabled"=T;"vortexesEnabled"=T;};"辛德拉苟莎"={"unchainedColor"={"a"=0.6;"b"=1;"g"=0.4;"r"=0.6;};"tombsColor"={"a"=0.7;"b"=1;"g"=0.9;"r"=0.2;};"unchainedEnabled"=T;"instabilityEnabled"=T;"coldColor"={"a"=0.7;"b"=1;"g"=0.5;"r"=0.3;};"coldEnabled"=T;"instabilityColor"={"a"=0.7;"b"=1;"g"=0.3;"r"=0.7;};"sindraPositions"=F;"tombsEnabled"=T;};"普崔希德教授"={"allGooSpotsColor"={"a"=0.25;"b"=0;"g"=1;"r"=1;};"plagueColor"={"a"=0.8;"b"=0;"g"=0.5;"r"=1;};"bloatEnabled"=T;"adhesiveEnabled"=T;"gasVariableColor"={"a"=0.35;"b"=0;"g"=0.5;"r"=1;};"bloatColor"={"a"=0.9;"b"=0.1;"g"=0.45;"r"=1;};"oozeVariableEnabled"=T;"plagueEnabled"=T;"gasVariableEnabled"=T;"gooColor"={"a"=0.8;"b"=0;"g"=1;"r"=0;};"gooEnabled"=T;"allGooSpotsEnabled"=T;"oozeVariableColor"={"a"=0.35;"b"=0;"g"=1;"r"=0;};"adhesiveColor"={"a"=0.8;"b"=0.2;"g"=1;"r"=0.2;};};"膿腸"={"sporesColor"={"a"=0.8;"b"=0;"g"=0.5;"r"=1;};"sporesEnabled"=T;"gasEnabled"=T;"gasColor"={"a"=0.8;"b"=0;"g"=0.5;"r"=0.5;};};"亡語女士"={"dndColor"={"a"=0.7;"b"=0.8;"g"=0.2;"r"=0.5;};"mindControlEnabled"=T;"shadeEnabled"=T;"shadeColor"={"a"=0.9;"b"=1;"g"=0.3;"r"=0.6;};"mindControlColor"={"a"=0.4;"b"=0;"g"=0.35;"r"=1;};"dndEnabled"=T;};"血腥女王菈娜薩爾"={"bloodboltColor"={"a"=0.5;"b"=0.15;"g"=0.15;"r"=1;};"swarmColor"={"a"=0.9;"b"=0.7;"g"=0.1;"r"=0.5;};"fearEnabled"=T;"fearColor"={"a"=0.6;"b"=1;"g"=0.4;"r"=1;};"pactColor"={"a"=0.8;"b"=0.3;"g"=0.1;"r"=1;};"pactEnabled"=T;"bloodboltEnabled"=T;"swarmEnabled"=T;};"砲艇戰"={"rocketEnabled"=T;"rocketColor"={"a"=0.85;"b"=0.05;"g"=0.45;"r"=1;};};"腐臉"={"splashEnabled"=T;"splashColor"={"a"=0.5;"b"=0;"g"=1;"r"=0;};"infectionEnabled"=T;"vileEnabled"=T;"infectionColor"={"a"=0.8;"b"=0;"g"=1;"r"=0;};"vileColor"={"a"=0.8;"b"=0;"g"=0.5;"r"=1;};};"瑪洛嘉領主"={"coldflameColor"={"a"=0.8;"b"=1;"g"=0.7;"r"=0.3;};"coldflameEnabled"=T;"spikeRadius"=3;"spikesColor"={"a"=0.6;"b"=0;"g"=0;"r"=1;};"spikesEnabled"=T;};"薩魯法爾"={"bloodNovaColor"={"a"=0.8;"b"=0.1;"g"=0.1;"r"=1;};"markEnabled"=T;"bloodNovaEnabled"=T;"boilingColor"={"a"=0.7;"b"=0.1;"g"=0.5;"r"=1;};"boilingEnabled"=T;"markColor"={"a"=0.9;"b"=0.2;"g"=0.2;"r"=1;};};};};};};};"Compass"={"profiles"={"Default"={"color"={1=0;2=0.6;3=0;4=0.5;};"size"=30;};};};"Battlegrounds"={"profiles"={"Default"={"showFlags"=T;"battlegrounds"={"IsleofConquest"={"showLabels"=T;"points"={"docks"=T;"workshop"=T;"refinery"=T;"hangar"=T;"quarry"=T;};};"AlteracValley"={"showLabels"=T;"points"={"deadTowers"=T;"mines"=T;"liveTowers"=T;"graveyards"=T;};};"WarsongGulch"={"showLabels"=T;"points"={"flag"=T;};};"ArathiBasin"={"showLabels"=T;"points"={"mill"=T;"farm"=T;"smith"=T;"mine"=T;"stables"=T;};};"NetherstormArena"={"showLabels"=T;"points"={"flag"=T;"towers"=T;};};"StrandoftheAncients"={"showLabels"=T;"points"={"deadGates"=T;"liveGates"=T;"brokenGates"=T;"graveyards"=T;};};};};};};};"profileKeys"={};"profiles"={"Default"={"minRadius"=15;"scale"=6;"maxSize"=368.6399916;"frameSettings"={"borderColor"={1=1;2=1;3=1;4=1;};"inset"=3;"background"="Blizzard Dialog Background";"border"="Blizzard Tooltip";"backgroundColor"={1=0;2=0;3=0;4=1;};};"modules"={};"autoHide"=T;"mode"="hud";"textColor"={"a"=1;"b"=0.5;"g"=1;"r"=0.5;};"maxSizeSet"=F;"enabled"=T;"minimapIcon"={};"clipRadius"=T;"labels"={"enable"=T;"outline"="THICKOUTLINE";"size"=12;};"useQuestHelper"=T;"tilt"={"floorAlpha"=0;"floor"=F;"enable"=T;"floorColor"={1=0.1215686275;2=0;3=0;};"lock45"=T;"angle25V1"=T;"camDist"=8;"floorOffV1"=T;"angle"=25;"lock45V1"=T;"rings"=T;};"zoomLevel"=100;"interestRadius"=100;"clipFar"=T;"useAdaptiveZoom"=T;"useRoutes"=T;"rotateMap"=T;"hudColor"={};"alpha"=1;"visibility"={"anywhere"=F;"raid"=T;};"useGatherMate"=T;};};};};};"SeqCast"={"vars"={"SeqCastDB"={"minimapHide"=F;"showTargetCasts"=T;"scale"=0.7;"dbmPrewarn"=0;"showFocusCasts"=T;"locked"=T;"minimapAngle"=200;"dbm"=F;"dbmSound"=F;"floatCfg"={"keyOn"=T;"tipOff"=T;"group"=F;"gap"=2;"snap"=T;"size"=30;};"collapsed"={};"interruptSound"=F;"resetOnCombatEnd"=T;"keyPanelPos"={"y"=731.2868237;"x"=1042.139351;};"extraBigMode"={};"panelLayout"={"bigOn"=T;"textW"=118;"brightBar"=45;"clipOn"=T;"antsOn"=T;"bigSize"=20;"gcdOn"=T;"textSize"=12;"clipSound"=F;"brightCD"=80;"miniSize"=20;"keyOn"=T;"miniGap"=2;"keyW"=35;"miniOn"=T;"brightProc"=100;"brightDim"=45;"clipTick"=1;"textOn"=F;"antsCD"=F;"antsSpeed"=80;"clipCenter"=F;"keySize"=15;"cdNum"=T;"clipCenterV2"=T;"clipPanel"=T;"brightHl"=25;};"dbmSpecialOnly"=T;"showAlertFrame"=T;"procCenter"=T;"keyPanel"=T;};};};"DBM-Core"={"vars"={"DBM_AllSavedOptions"={"Default"={"DontShowFarWarnings"=T;"AlwaysPlayVoice"=F;"LogCurrentNormal"=F;"SpamSpecRolestack"=F;"InfoFrameX"=75;"DontShowNameplateIcons"=F;"SpecialWarningFlash5"=F;"FilterInterruptNoteName"=F;"EnableModels"=T;"ArrowPoint"="TOP";"FilterTInterruptCooldown"=T;"SpecialWarningSound2"="Sound\92;Creature\92;AlgalonTheObserver\92;UR_Algalon_BHole01.wav";"InfoFramePoint"="CENTER";"OverrideBossSay"=F;"WorldBossAlert"=F;"PerCharacterSettings"=F;"GroupOptionsBySpell"=T;"WorldBuffAlert"=F;"SpamSpecRoledispel"=F;"ShowGuildMessages"=T;"WarningPoint"="CENTER";"SpecialWarningSound3"="Interface\92;AddOns\92;DBM-Core\92;sounds\92;AirHorn.ogg";"SpamSpecRolesoak"=F;"ShowWarningsInChat"=T;"InfoFrameFontStyle"="None";"WarningFontStyle"="None";"VPReplacesSA1"=T;"ChatFrame"="DEFAULT_CHAT_FRAME";"RangeFrameRadarX"=100;"LogCurrentRaids"=T;"InfoFrameCols"=0;"SpamBlockRaidWarning"=T;"ShowFakedRaidWarnings"=F;"LatencyThreshold"=250;"ShowGuildMessagesPlus"=F;"LFDEnhance"=T;"LogCurrentMythicRaids"=T;"RLReadyCheckSound"=T;"DisableChatBubbles"=F;"NPAuraSize"=40;"HideObjectivesFrame"=F;"SpecialWarningShortText"=T;"DontShowPTText"=F;"FilterBInterruptHealer"=F;"SpecialWarningFontSize2"=35;"SpecialWarningFlashCol5"={1=0.2;2=1;3=1;};"NewsMessageShown2"=1;"EventSoundPullTimer"="None";"SpecialWarningFlashCount2"=1;"EventSoundDungeonBGM"="None";"DisableRaidIcons"=F;"VPReplacesCustom"=F;"VPReplacesSA4"=T;"DontShowTimersWithNameplates"=T;"WarningShortText"=T;"SpecialWarningFlash4"=F;"DisableSFX"=F;"ReportSkada"=F;"SpecialWarningFlashDura4"=0.7;"SpecialWarningFlashCol3"={1=1;2=0;3=0;};"ModelSoundValue"="Short";"SpecialWarningY"=75;"VPReplacesSA2"=T;"ReplaceMyConfigOnOverride"=F;"LogTrivialDungeons"=F;"RaidWarningSound"="Sound\92;Doodad\92;BellTollNightElf.wav";"CustomSounds"=0;"ShortTimerText"=T;"LogCurrentMPlus"=T;"DontPlayPTCountdown"=F;"DoNotLogLFG"=T;"WarningIconLeft"=T;"RangeFrameLocked"=F;"SpamSpecRolegtfo"=F;"SpecialWarningFlashDura2"=0.4;"LogTrivialRaids"=F;"GroupOptionsExcludeIcon"=F;"FilterBTargetFocus"=T;"RecordOnlyBosses"=F;"DontPlayCountdowns"=F;"OverrideBossIcon"=F;"SpecialWarningFlashAlph1"=0.3;"ShowDefeatMessage"=T;"WarningDuration2"=5;"InfoFrameShowSelf"=F;"WarningFontShadow"=T;"DontShowBossTimers"=F;"SpecialWarningFontStyle"="THICKOUTLINE";"HPFrameMaxEntries"=5;"BadIDAlert"=F;"WarningIconChat"=T;"HideGuildChallengeUpdates"=T;"ShowPizzaMessage"=T;"RangeFrameSound2"="none";"HideTooltips"=F;"LogCurrentMythicZero"=F;"GUIWidth"=800;"FilterVoidFormSay"=T;"EventSoundMusic"="None";"LogTWRaids"=F;"SpamBlockBossWhispers"=F;"NoTimerOverridee"=T;"HelpMessageVersion"=3;"SpecialWarningFlashAlph2"=0.3;"DontShowHudMap2"=F;"SpecialWarningFlashCount4"=2;"ShowSWarningsInChat"=T;"SpamSpecRoledefensive"=F;"RangeFrameRadarY"=-100;"OverrideBossAnnounce"=F;"CoreSavedRevision"=2.024072023e+013;"RangeFrameX"=50;"RangeFrameY"=-50;"SpecialWarningFlashAlph3"=0.4;"FilterTInterruptHealer"=F;"FakeBWVersion"=F;"SpecialWarningFlashCol2"={1=1;2=0.5;3=0;};"WarningAlphabetical"=T;"WarningFont"="standardFont";"FilterBInterruptCooldown"=T;"CheckGear"=T;"PlayTTCountdown"=F;"SpecialWarningX"=0;"DontShowPT2"=F;"FixCLEUOnCombatStart"=T;"MoviesSeen"={};"ShowQueuePop"=T;"SpecialWarningFlashCol4"={1=1;2=0;3=1;};"DebugMode"=F;"DisableGuildStatus"=F;"ShowReminders"=T;"SpecialWarningFontCol"={1=1;2=0.7;3=0;};"EventSoundEngage2"="None";"InfoFrameY"=-75;"SpecialWarningSound"="Sound\92;Spells\92;PVPFlagTaken.wav";"OverrideBossTimer"=F;"UseSoundChannel"="Master";"ShowRespawn"=T;"ReportRecount"=F;"VPReplacesSA3"=T;"AlwaysShowSpeedKillTimer2"=F;"FilterDispel"=T;"DebugLevel"=1;"VPReplacesGTFO"=T;"BadTimerAlert"=F;"DontShowPTNoID"=F;"HideGarrisonToasts"=T;"RangeFramePoint"="CENTER";"SpecialWarningFontShadow"=F;"EventMusicMythicFilter"=T;"SpecialWarningFlashCol1"={1=1;2=1;3=0;};"SWarnClassColor"=T;"UseNameplateHandoff"=T;"AlwaysShowHealthFrame"=F;"PTCountThreshold2"=5;"PlayTT"=T;"CountdownVoice2"="Kolt";"EnableWBSharing"=T;"ArrowPosX"=0;"AITimer"=T;"LogTWDungeons"=F;"HPFramePoint"="CENTER";"SpecialWarningSound4"="Sound\92;Creature\92;HoodWolf\92;HoodWolfTransformPlayer01.wav";"DontShowTrashTimers"=F;"AutologBosses"=F;"LogCurrentHeroic"=F;"VPDontMuteSounds"=F;"WarningColors"={1={"r"=0.41;"g"=0.8;"b"=0.94;};2={"r"=0.95;"g"=0.95;"b"=0;};3={"r"=1;"g"=0.5;"b"=0;};4={"r"=1;"g"=0.1;"b"=0.1;};};"SWarningAlphabetical"=T;"BlockNoteShare"=F;"DontPlaySpecialWarningSound"=F;"RangeFrameRadarPoint"="CENTER";"DontShowInfoFrame"=F;"MovieFilter2"="Never";"RoleSpecAlert"=T;"DontRestoreRange"=F;"DontShowPTCountdownText"=F;"SpecialWarningFlashCount3"=3;"InfoFrameLocked"=F;"WhisperStats"=F;"SilentMode"=F;"DontShowRangeFrame"=F;"RangeFrameUpdates"="Fast";"SpecialWarningFlashAlph5"=0.5;"SpecialWarningDuration2"=1.5;"HealthFrameWidth"=200;"SpamSpecRoleswitch"=F;"ShowEngageMessage"=T;"RangeFrameSound1"="none";"HPFrameY"=300;"FilterTTargetFocus"=T;"EventSoundVictory2"="None";"AutoExpandSpellGroups"=F;"LastRevision"=0;"SpecialWarningFlashDura3"=1;"SettingsMessageShown"=T;"WarningFontSize"=20;"VPReplacesAnnounce"=T;"WarningY"=260;"DontShowEventTimers"=F;"DontSetIcons"=F;"BigBrotherAnnounceToRaid"=F;"SpecialWarningFlashDura1"=0.3;"CountdownVoice"="Corsica";"DontRestoreIcons"=F;"SpecialWarningPoint"="CENTER";"CountdownVoice3"="Smooth";"DontShowSpecialWarningText"=F;"DontShowBossAnnounces"=F;"DisableStatusWhisper"=F;"EventDungMusicMythicFilter"=T;"ArrowPosY"=-150;"RangeFrameFrames"="radar";"SpecialWarningFlash1"=F;"ShowBigBrotherOnCombatStart"=F;"SpecialWarningIcon"=T;"InfoFrameFont"="standardFont";"DontPlayTrivialSpecialWarningSound"=T;"SWarnNameInNote"=T;"FilterTankSpec"=T;"SpecialWarningFont"="standardFont";"EventSoundMusicCombined"=F;"EventSoundWipe"="None";"SpamSpecRoletaunt"=F;"SpecialWarningFlash2"=F;"HealthFrameLocked"=F;"PlayTTCountdownFinished"=F;"DontSendBossGUIDs"=F;"DontShowSpecialWarningFlash"=F;"SpamSpecInformationalOnly"=F;"SpecialWarningFlashCount5"=3;"WorldBossNearAlert"=F;"ChosenVoicePack2"="None";"DontShowTargetAnnouncements"=F;"ShowAllVersions"=T;"AutoAcceptFriendInvite"=F;"SpecialWarningFlashAlph4"=0.4;"SpecialWarningFlashCount1"=1;"PullVoice"="Corsica";"SpecialWarningSound5"="Sound\92;Creature\92;Loathstare\92;Loa_Naxx_Aggro02.wav";"DontSendYells"=F;"SpamSpecRoleinterrupt"=F;"AdvancedAutologBosses"=F;"SpecialWarningFlashDura5"=1;"SpecialWarningFlash3"=F;"NoAnnounceOverride"=T;"Enabled"=T;"HealthFrameGrowUp"=F;"WarningIconRight"=T;"WarningX"=0;"HideBossEmoteFrame2"=F;"InfoFrameFontSize"=12;"AutoAcceptGuildInvite"=F;"AutoRespond"=T;"StripServerName"=T;"InfoFrameLines"=0;"FilterTrashWarnings2"=T;"HPFrameX"=-150;"GUIHeight"=600;"AFKHealthWarning"=F;"AutoReplySound"=T;"DontShowUserTimers"=F;};};"DBM_MinimapIcon"={};"DBT_AllPersistentOptions"={"Default"={"DBM"={"StartColorPR"=1;"Scale"=0.9;"HugeBarsEnabled"=T;"StartColorR"=1;"EndColorPR"=0.5;"Sort"="Sort";"ExpandUpwardsLarge"=F;"ExpandUpwards"=F;"TimerPoint"="TOPRIGHT";"EndColorDG"=0;"Alpha"=0.8;"HugeTimerPoint"="CENTER";"StartColorIR"=0.47;"DisableRightClick"=F;"StartColorUIR"=1;"StartColorAG"=0.545;"StartColorIG"=0.97;"HugeBarXOffset"=0;"StartColorRR"=0.5;"StartColorUIG"=1;"FillUpLargeBars"=T;"HugeScale"=1.03;"BarYOffset"=0;"StartColorDG"=0.3;"StartColorAR"=0.375;"TextColorR"=1;"EndColorAER"=1;"StartColorIB"=1;"ClickThrough"=F;"Skin"="";"Font"="standardFont";"IconRight"=F;"EndColorAEB"=0.247;"Height"=20;"HugeSort"="Sort";"BarXOffset"=0;"EndColorB"=0;"EndColorAR"=0.15;"EndColorG"=0;"StartColorB"=0;"StartColorAER"=1;"Width"=183;"FadeBars"=T;"TextColorB"=1;"EndColorIB"=1;"StartColorAEG"=0.466;"DynamicColor"=T;"EndColorRB"=0.3;"TimerX"=-223.0000166;"EndColorIR"=0.047;"StartColorPB"=0.42;"EndColorRR"=0.11;"Texture"="Interface\92;AddOns\92;DBM-StatusBarTimers\92;textures\92;default.blp";"BarStyle"="NoAnim";"EnlargeBarTime"=11;"Spark"=T;"StartColorPG"=0.776;"Bar7ForceLarge"=F;"FontFlag"="None";"EndColorAB"=1;"IconLocked"=T;"EndColorPG"=0.41;"HugeHeight"=20;"EndColorIG"=0.88;"EndColorAEG"=0.043;"EndColorPB"=0.285;"StartColorAEB"=0.459;"FontSize"=10;"TextColorG"=1;"KeepBars"=T;"HugeTimerX"=0;"HugeTimerY"=-120.0000016;"HugeAlpha"=1;"IconLeft"=T;"ColorByType"=T;"HugeWidth"=200;"HugeBarYOffset"=0;"DesaturateValue"=1;"StartColorAB"=1;"FillUpBars"=T;"TimerY"=-260.0000123;"Bar7CustomInline"=T;"EndColorUIB"=0.01176470588;"EndColorUIG"=0.9215686275;"FlashBar"=F;"EndColorUIR"=1;"EndColorRG"=1;"StartColorUIB"=0.06274509804;"StartColorG"=0.7;"NoBarFade"=F;"EndColorDB"=1;"EndColorR"=1;"StartColorRG"=1;"StartColorDR"=0.9;"StartColorRB"=0.5;"EndColorAG"=0.385;"EndColorDR"=1;"StartColorDB"=1;"TDecimal"=11;"StripCDText"=F;"InlineIcons"=T;};};};"DBM_SpellTimers_Settings"={"enabled"=F;"active_in_pvp"=T;"showlocal"=T;"spells"={1={"enabled"=T;"spell"=6346;"cooldown"=180;"bartext"="%spell: %player";};2={"enabled"=T;"spell"=1161;"cooldown"=180;"bartext"="%spell: %player";};3={"enabled"=T;"spell"=871;"cooldown"=12;"bartext"="%spell on %player";};4={"enabled"=T;"spell"=12975;"cooldown"=20;"bartext"="%spell on %player";};5={"enabled"=T;"spell"=48792;"cooldown"=12;"bartext"="%spell on %player";};6={"enabled"=T;"spell"=498;"cooldown"=12;"bartext"="%spell on %player";};7={"enabled"=T;"spell"=61336;"cooldown"=20;"bartext"="%spell on %player";};8={"enabled"=T;"spell"=48477;"cooldown"=600;"bartext"="%spell: %player";};9={"enabled"=T;"spell"=29166;"cooldown"=180;"bartext"="%spell: %player";};10={"enabled"=T;"spell"=5209;"cooldown"=180;"bartext"="%spell: %player";};11={"enabled"=T;"spell"=33206;"cooldown"=8;"bartext"="%spell on %target";};12={"enabled"=T;"spell"=6940;"cooldown"=12;"bartext"="%spell on %target";};13={"enabled"=T;"spell"=64205;"cooldown"=10;"bartext"="%spell: %player";};14={"enabled"=T;"spell"=34477;"cooldown"=30;"bartext"="%spell: %player";};15={"enabled"=T;"spell"=57934;"cooldown"=30;"bartext"="%spell: %player";};16={"enabled"=T;"spell"=32182;"cooldown"=300;"bartext"="%spell: %player";};17={"enabled"=T;"spell"=2825;"cooldown"=300;"bartext"="%spell: %player";};18={"enabled"=T;"spell"=20608;"cooldown"=1800;"bartext"="%spell: %player";};19={"enabled"=T;"spell"=22700;"cooldown"=600;"bartext"="%spell: %player";};20={"enabled"=T;"spell"=44389;"cooldown"=600;"bartext"="%spell: %player";};21={"enabled"=T;"spell"=54711;"cooldown"=300;"bartext"="%spell: %player";};22={"enabled"=T;"spell"=67826;"cooldown"=600;"bartext"="%spell: %player";};};"only_from_raid"=T;"own_bargroup"=F;"portal_alliance"={1={"spell"=53142;"cooldown"=60;"bartext"="%spell: %player";};2={"spell"=33691;"cooldown"=60;"bartext"="%spell: %player";};3={"spell"=11416;"cooldown"=60;"bartext"="%spell: %player";};4={"spell"=10059;"cooldown"=60;"bartext"="%spell: %player";};5={"spell"=49360;"cooldown"=60;"bartext"="%spell: %player";};6={"spell"=11419;"cooldown"=60;"bartext"="%spell: %player";};7={"spell"=32266;"cooldown"=60;"bartext"="%spell: %player";};};"show_portal"=T;"portal_horde"={1={"spell"=53142;"cooldown"=60;"bartext"="%spell: %player";};2={"spell"=35717;"cooldown"=60;"bartext"="%spell: %player";};3={"spell"=11417;"cooldown"=60;"bartext"="%spell: %player";};4={"spell"=11418;"cooldown"=60;"bartext"="%spell: %player";};5={"spell"=11420;"cooldown"=60;"bartext"="%spell: %player";};6={"spell"=32667;"cooldown"=60;"bartext"="%spell: %player";};7={"spell"=49361;"cooldown"=60;"bartext"="%spell: %player";};};};};};"PallyPower"={"vars"={"PallyPower_SavedPresets"={};"PallyPowerDB"={"profiles"={"Default"={"disabled"=F;"cBuffGood"={"b"=0;"t"=0.5;"g"=0.7;"r"=0;};"auras"=T;"configscale"=0.9;"cBuffNeedSpecial"={"b"=1;"t"=0.5;"g"=0;"r"=0;};"greaterbuffs"=T;"ShowInParty"=T;"extras"=F;"skin"="Smooth";"cBuffNeedSome"={"b"=0.5;"t"=0.5;"g"=1;"r"=1;};"autobuff"={"autokey1"=",";"autokey2"="CTRL-,";"waitforpeople"=T;"autobutton"=T;};"cBuffNeedAll"={"b"=0;"t"=0.5;"g"=0;"r"=1;};"layout"="Standard";"seal"=0;"ShowWhenSingle"=T;"smartbuffs"=T;"smartpets"=T;"rfbuff"=T;"sets"={"secondary"={"rf"=F;"buffs"={1=0;2=0;3=0;4=0;5=0;6=0;7=0;8=0;9=0;10=0;11=0;};"seal"=0;"aura"=1;};"primary"={"rf"=F;"buffs"={1=0;2=0;3=0;4=0;5=0;6=0;7=0;8=0;9=0;10=0;11=0;};"seal"=0;"aura"=1;};};"display"={"gapping"=2;"buttonHeight"=34;"rows"=11;"alignClassButtons"="9";"LockBuffBars"=F;"alignPlayerButtons"="compact-left";"columns"=1;"frameLocked"=F;"HideKeyText"=F;"buttonWidth"=100;"hidePlayerButtons"=F;"HideTimerText"=F;"PlainButtons"=F;"HideCountText"=F;"hideClassButtons"=F;"edges"=T;"hideDragHandle"=F;"HideCount"=F;};"buffscale"=0.9;"aura"=1;"disable"=F;};};"currentProfile"={};};};};"Auctionator"={"vars"={"AUCTIONATOR_DEF_DURATION"="N";"AUCTIONATOR_SHOPPING_LISTS"={1={"items"={1="冰凍寶珠";2="寒地毛皮";3="重北風皮革";4="北風皮革";};"isRecents"=1;"name"="最近的搜尋";};};"AUCTIONATOR_SHOW_TIPS"=1;"AUCTIONATOR_STACKING_PREFS"={};"AUCTIONATOR_OPEN_ALL_BAGS"=1;"AUCTIONATOR_SHIFT_TIPS"=1;"AUCTIONATOR_A_TIPS"=1;"AUCTIONATOR_DEFTAB"=0;"AUCTIONATOR_DE_DETAILS_TIPS"=4;"AUCTIONATOR_D_TIPS"=1;"AUCTIONATOR_SAVEDVARS"={"_200000"=1;"_50000"=1;"STARTING_DISCOUNT"=5;"_1000000"=1;"_5000000"=1;"_500"=1;"_10000"=1;"_2000"=1;};"AUCTIONATOR_V_TIPS"=1;"AUCTIONATOR_SHOW_ST_PRICE"=0;"AUCTIONATOR_ENABLE_ALT"=1;};};"MinimapButtonBar"={"vars"={"MinimapButtonBarDB"={"perRow"=6;"excluded"={};"dir"="LEFT";"scale"=1;"order"={1="DUIPlusMinimap_chat";2="DUIPlusMinimap_dispel";3="DUIPlusMinimap_gear";4="DUIPlusMinimap_hub";5="DUIPlusMinimap_lfg";6="DUIPlusMinimap_lockout";7="DUIPlusMinimap_meter";8="DUIPlusMinimap_raid";9="DUIPlusMinimap_raidtools";10="KeyBoardBarMinimapButton";11="LibDBIcon10_MYGear";12="LootTradeLogMinimapButton";13="ParrotMinimapButton";14="PlateBuffsMinimapButton";15="SeqCastMinimapButton";16="DUIPlusMinimap_auramon";17="DUIPlusMinimap_phrase";18="LibDBIcon10_DBM";19="LibDBIcon10_HudMap3D";};"bg"=T;"locked"=F;"expanded"=T;"collapsed"=3;"pos"={1="TOPRIGHT";2=1356.403108;3=560.6201453;};};};};"MYGear"={"vars"={"MYGearDB"={"settings"={"race"={"id"=6;"bit"=32;"name"="牛?人";"group"="Horde";};"uuid"=32;"spec"={"specId"=281;"name"="野性";"className"="德魯伊";"icon"="Interface\92;Icons\92;Ability_Druid_PredatoryInstincts";"classFile"="DRUID";};"minimap"={"minimapPos"=218;};};};};};"KeyBoardBar"={"vars"={"KeyBoardBarDB"={"showFn"=T;"shown"=T;"layer"="auto";"alpha"=0.75;"scale"=0.8;"locked"=F;"showNum"=F;"showMouse"=T;"pos"={1="BOTTOM";2="BOTTOM";3=1.240263726;4=-0;};};};};"Postal"={"vars"={"Postal3DB"={"global"={"BlackBook"={};};"profileKeys"={};"profiles"={"Default"={"Express"={"AutoSend"=T;"MouseWheel"=T;"EnableAltClick"=T;"MultiItemTooltip"=T;};"ModuleEnabledState"={};"OpenSpeed"=0.1;"Select"={"SpamChat"=T;"KeepFreeSpace"=1;};"OpenAll"={"SpamChat"=T;"AHOutbid"=T;"KeepFreeSpace"=1;"NeutralAHWon"=T;"AHWon"=T;"AHCancelled"=T;"NeutralAHCancelled"=T;"NeutralAHExpired"=T;"AHSuccess"=T;"NeutralAHSuccess"=T;"Attachments"=T;"NeutralAHOutbid"=T;"AHExpired"=T;};"BlackBook"={"ExcludeRandoms"=T;"AutoFill"=T;"UseAutoComplete"=T;"contacts"={};"AutoCompleteAlts"=T;"AutoCompleteGuild"=T;"AutoCompleteFriends"=T;"AutoCompleteRecent"=T;"AutoCompleteContacts"=T;"DisableBlizzardAutoComplete"=F;"recent"={};};};};};};};"Parrot"={"vars"={"ParrotDB"={"namespaces"={"CombatEvents"={"profiles"={"Default"={"abbreviateLength"=30;"abbreviateStyle"="abbreviate";"throttles"={};"stickyCrit"=T;"Incoming"={"Pet skill parries"={};"Skill immunes"={};"Melee reflects"={};"Skill misses"={};"Melee dodges"={};"Melee damage"={};"Environmental damage"={};"Skill deflects"={};"Pet melee absorbs"={};"Skill resists"={};"Pet melee misses"={};"Pet skill deflects"={};"Pet melee resists"={};"Melee parries"={};"Skill DoTs"={};"Skill reflects"={};"Pet heals over time"={};"Melee resists"={};"Melee misses"={};"Pet skill reflects"={};"Dispel fail"={};"Melee absorbs"={};"Pet skill resists"={};"Skill interrupts"={};"Melee immunes"={};"Skill dodges"={};"Pet skill immunes"={};"Reactive skills"={};"Pet skill evades"={};"Pet melee blocks"={};"Pet melee evades"={};"Melee deflects"={};"Pet heals"={};"Pet melee parries"={};"Spell steal"={};"Pet skill DoTs"={};"Pet skill blocks"={};"Pet melee reflects"={};"Pet melee immunes"={};"Pet melee deflects"={};"Skill evades"={};"Pet Skill interrupts"={};"Pet skill absorbs"={};"Self heals over time"={};"Heals"={};"Pet skill misses"={};"Skill blocks"={};"Melee blocks"={};"Skill absorbs"={};"Dispel"={};"Pet melee dodges"={};"Pet melee damage"={};"Heals over time"={};"Skill parries"={};"Self heals"={};"Skill damage"={};"Pet skill dodges"={};"Pet skill damage"={};"Melee evades"={};};"hideFullOverheals"=T;"modifier"={"overheal"={"enabled"=T;"color"="00af7f";"tag"="（過量治療 [Amount]）";};"absorb"={"enabled"=T;"color"="ffff00";"tag"="（吸收 [Amount]）";};"crushing"={"enabled"=T;"color"="7f0000";"tag"="[Text]（碾壓）";};"color"=T;"overkill"={"enabled"=T;"color"="00af7f";"tag"="（傷害溢出 [Amount]）";};"glancing"={"enabled"=T;"color"="ff0000";"tag"="[Text]（擦過）";};"vulnerable"={"enabled"=T;"color"="7f7fff";"tag"="（易傷 [Amount]）";};"block"={"enabled"=T;"color"="7f00ff";"tag"="（格擋 [Amount]）";};"crit"={"enabled"=F;"color"="ffffff";"tag"="[Text]（爆擊）";};"resist"={"enabled"=T;"color"="7f007f";"tag"="（抵抗 [Amount]）";};};"dbver"=3;"useShortThrottleText"=T;"filters"={};"sthrottles"={"回復"={"time"=5;};};"hideSkillNames"=F;"damageTypes"={"Physical"="ffffff";"Froststorm"="7f7f7f";"color"=T;"Frostfire"="ff0088";"Nature"="7fff7f";"Frost"="7f7fff";"Arcane"="ff7fff";"Fire"="ff7f7f";"Shadowstorm"="1f1f1f";"Shadow"="7f007f";"Holy"="ffff7f";};"Notification"={"Enemy debuff gains"={};"Power gain"={};"Pet debuff gains"={};"Experience gains"={};"Debuff fades"={};"Pet buff gains"={};"Reputation losses"={};"Enemy buff gains"={};"Combo points full"={};"Buff fades"={};"Reputation gains"={};"NPC killing blows"={};"Enemy buff fades"={};"Enter combat"={};"Item buff fades"={};"Item buff gains"={};"Combo point gain"={};"Pet debuff fades"={};"Power loss"={};"Pet buff fades"={};"Loot items"={};"Enemy debuff fades"={};"Loot money"={};"Target buff stack gains"={};"Skill cooldown finish"={};"Skill gains"={};"Buff gains"={};"Leave combat"={};"Honor gains"={};"Extra attacks"={};"Player killing blows"={};"Target buff gains"={};"Debuff gains"={};"Buff stack gains"={};"Debuff stack gains"={};};"cancelUIDSoon"=T;"classcolor"=T;"sfilters"={};"hideUnitNames"=F;"disable_in_10man"=F;"hideRealm"=T;"Outgoing"={"Pet skill parries"={};"Skill immunes"={};"Heals over time"={};"Skill misses"={};"Melee dodges"={};"Pet siege damage"={};"Skill parries"={};"Siege damage"={};"Skill deflects"={};"Pet melee absorbs"={};"Skill resists"={};"Pet melee misses"={};"Pet skill deflects"={};"Pet melee resists"={};"Melee parries"={};"Skill DoTs"={};"Pet skill reflects"={};"Skill dodges"={};"Melee resists"={};"Melee misses"={};"Pet heals over time"={};"Dispel fail"={};"Melee absorbs"={};"Pet skill resists"={};"Pet skill dodges"={};"Melee immunes"={};"Pet skill immunes"={};"Reactive skills"={};"Pet heals"={};"Pet skill evades"={};"Pet melee blocks"={};"Skill reflects"={};"Melee deflects"={};"Pet melee reflects"={};"Pet melee parries"={};"Spell steal"={};"Dispel"={};"Pet skill blocks"={};"Pet melee evades"={};"Pet skill misses"={};"Pet skill absorbs"={};"Skill evades"={};"Pet melee deflects"={};"Pet melee immunes"={};"Self heals over time"={};"Heals"={};"Spell interrupts"={};"Pet skill DoTs"={};"Melee blocks"={};"Skill absorbs"={};"Pet melee damage"={};"Pet melee dodges"={};"Melee reflects"={};"Melee damage"={};"Pet spell interrupts"={};"Self heals"={};"Skill damage"={};"Skill blocks"={};"Pet skill damage"={};"Melee evades"={};};"totemDamage"=T;"disable_in_25man"=F;};};};"Debug"={};"Suppressions"={"profiles"={"Default"={"suppressions"={};};};};"Display"={"profiles"={"Default"={"iconAlpha"=0.25;"stickyFont"="傷害數字";"stickyFontOutline"="OUTLINE";"iconsEnabled"=T;"alpha"=0.25;"font"="傷害數字";"stickyFontSize"=12;"fontOutline"="OUTLINE";"fontSize"=12;};};};"Cooldowns"={};"ScrollAreas"={"profiles"={"Default"={"areas"={"Notification"={"stickyDirection"="UP;CENTER";"direction"="UP;CENTER";"stickyAnimationStyle"="Pow";"xOffset"=0;"size"=150;"animationStyle"="Straight";"yOffset"=175;};"Incoming"={"stickyDirection"="DOWN;RIGHT";"direction"="DOWN;LEFT";"stickyAnimationStyle"="Pow";"iconSide"="RIGHT";"xOffset"=-60;"size"=260;"animationStyle"="Parabola";"yOffset"=-30;};"Outgoing"={"stickyDirection"="DOWN;LEFT";"direction"="DOWN;RIGHT";"stickyAnimationStyle"="Pow";"xOffset"=60;"size"=260;"animationStyle"="Parabola";"yOffset"=-30;};};};};};"Triggers"={"profiles"={"Default"={"dbver"=3;"triggers2"={1018={"name"="殺戮酷刑！";"sticky"=T;"color"="0000ff";"class"="DEATHKNIGHT";"icon"=51130;"conditions"={"Aura gain"={1={"spell"="殺戮酷刑";"auraType"="BUFF";"unit"="player";};};};};1003={"secondaryConditions"={"Spell ready"={1="反擊";};};"name"="反擊！";"class"="HUNTER";"color"="ffff00";"conditions"={"Incoming miss"={1="PARRY";};};"icon"=27067;"sticky"=T;};1019={"name"="符文打擊！";"disabled"=T;"sticky"=T;"color"="0000ff";"class"="DEATHKNIGHT";"icon"=56816;"conditions"={"Incoming miss"={1="DODGE";2="PARRY";};};};1004={"secondaryConditions"={"Spell ready"={1="斬殺";};};"name"="斬殺！";"class"="WARRIOR";"color"="ffff00";"conditions"={"Unit health"={1={"comparator"="<";"amount"=0.2;"friendly"=0;"unit"="target";};};};"icon"=25236;"sticky"=T;};1020={"name"="蓄勢待發！";"sticky"=T;"color"="ff0000";"class"="HUNTER";"icon"=56344;"conditions"={"Aura gain"={1={"spell"="蓄勢待發";"auraType"="BUFF";"unit"="player";};};};};1005={"name"="霜寒刺骨！";"sticky"=T;"color"="0000ff";"class"="MAGE";"icon"=12497;"conditions"={"Aura gain"={1={"spell"="霜寒刺骨";"auraType"="DEBUFF";"unit"="target";};};};};1021={"name"="腦部凍結！";"sticky"=T;"color"="0000ff";"class"="MAGE";"icon"=57761;"conditions"={"Aura gain"={1={"spell"="火球術!";"auraType"="BUFF";"unit"="player";};};};};1006={"secondaryConditions"={"Spell ready"={1="憤怒之錘";};};"name"="憤怒之錘！";"class"="PALADIN";"color"="ffff00";"conditions"={"Unit health"={1={"comparator"="<";"amount"=0.2;"friendly"=0;"unit"="target";};};};"icon"=27180;"sticky"=T;};1022={"name"="驟亡！";"sticky"=T;"color"="ff0000";"class"="WARRIOR";"icon"=52437;"conditions"={"Aura gain"={1={"spell"="驟亡";"auraType"="BUFF";"unit"="player";};};};};1007={"name"="衝擊！";"sticky"=T;"color"="ff0000";"class"="MAGE";"icon"=11103;"conditions"={"Aura gain"={1={"spell"="衝擊";"auraType"="DEBUFF";"unit"="target";};};};};1023={"color"="ffffff";"name"="蝕星蔽月(月蝕) 星火術！";"sticky"=T;"id"=28;"class"="DRUID";"icon"=48518;"conditions"={"Aura gain"={1={"spell"=48518;"auraType"="BUFF";"unit"="player";};};};};1008={"secondaryConditions"={"Trigger cooldown"=3;};"name"="低血量！";"color"="ff7f7f";"class"="DRUID;HUNTER;MAGE;PALADIN;PRIEST;ROGUE;SHAMAN;WARLOCK;WARRIOR;DEATHKNIGHT";"sticky"=T;"conditions"={"Unit health"={1={"comparator"="<=";"amount"=0.4;"friendly"=1;"unit"="player";};};};};1025={"name"="戰爭藝術！";"sticky"=T;"color"="ffff00";"class"="PALADIN";"icon"=53489;"conditions"={"Aura gain"={1={"spell"="戰爭藝術";"auraType"="BUFF";"unit"="player";};};};};1009={"secondaryConditions"={"Trigger cooldown"=3;};"name"="低法力！";"color"="7f7fff";"class"="DRUID;HUNTER;MAGE;PALADIN;PRIEST;SHAMAN;WARLOCK";"sticky"=T;"conditions"={"Unit power"={1={"powerType"="MANA";"amount"=0.35;"comparator"="<=";"friendly"=1;"unit"="player";};};};};1027={"name"="熔火之心！";"sticky"=T;"color"="7f007f";"class"="WARLOCK";"icon"=71165;"conditions"={"Aura gain"={1={"spell"="熔火之心";"auraType"="BUFF";"unit"="player";};};};};1010={"secondaryConditions"={"Trigger cooldown"=3;};"name"="寵物低血量！";"color"="ff7f7f";"class"="HUNTER;MAGE;WARLOCK;DEATHKNIGHT";"conditions"={"Unit health"={1={"comparator"="<=";"amount"=0.4;"friendly"=1;"unit"="pet";};};};};1029={"name"="飛彈彈幕！";"sticky"=T;"color"="cc00cc";"class"="MAGE";"icon"=44401;"conditions"={"Aura gain"={1={"spell"="飛彈彈幕";"auraType"="BUFF";"unit"="player";};};};};1011={"name"="夜暮！";"sticky"=T;"color"="7f007f";"class"="WARLOCK";"icon"=18095;"conditions"={"Aura gain"={1={"spell"="暗影沉思";"auraType"="BUFF";"unit"="player";};};};};1031={"name"="冰霜之指！";"sticky"=T;"color"="005ba9";"class"="MAGE";"icon"=44544;"conditions"={"Aura gain"={1={"spell"="冰霜之指";"auraType"="BUFF";"unit"="player";};};};};1012={"name"="光之澎湃！";"disabled"=T;"sticky"=T;"color"="ff0000";"class"="PRIEST";"icon"=25364;"conditions"={"Aura gain"={1={"spell"="光之澎湃";"auraType"="BUFF";"unit"="player";};};};};1013={"secondaryConditions"={"Spell ready"={1="壓制";};"Warrior stance"={1="Battle Stance";};};"name"="壓制！";"class"="WARRIOR";"color"="7f007f";"conditions"={"Outgoing miss"={1="DODGE";};};"icon"=11585;"sticky"=T;};1030={"name"="屠虐！";"sticky"=T;"color"="ffbe00";"class"="WARLOCK";"icon"=63165;"conditions"={"Aura gain"={1={"spell"="屠虐";"auraType"="BUFF";"unit"="player";};};};};1014={"secondaryConditions"={"Spell ready"={1="復仇";};"Warrior stance"={1="Defensive Stance";};};"disabled"=T;"name"="復仇！";"sticky"=T;"color"="ffff00";"class"="WARRIOR";"icon"=30357;"conditions"={"Incoming miss"={1="BLOCK";2="DODGE";3="PARRY";};};};1028={"name"="機緣回復！";"disabled"=T;"sticky"=T;"color"="00c0ff";"class"="PRIEST";"icon"=63734;"conditions"={"Aura stack gain"={1={"amount"=3;"spell"="機緣回復";"auraType"="BUFF";"unit"="player";};};};};1015={"secondaryConditions"={"Spell ready"={1="還擊";};};"name"="還擊！";"class"="ROGUE";"color"="ffff00";"conditions"={"Incoming miss"={1="PARRY";};};"icon"=14251;"sticky"=T;};1026={"secondaryConditions"={"Spell ready"={1="擊殺射擊";};};"name"="擊殺射擊！";"class"="HUNTER";"color"="ff0000";"conditions"={"Unit health"={1={"comparator"="<=";"amount"=0.2;"friendly"=0;"unit"="target";};};};"icon"=53351;"sticky"=T;};1016={"name"="氣漩武器！";"sticky"=T;"color"="0000ff";"class"="SHAMAN";"icon"=51532;"conditions"={"Aura stack gain"={1={"amount"=5;"spell"="氣漩武器";"auraType"="BUFF";"unit"="player";};};};};1001={"name"="反衝！";"sticky"=T;"color"="ff00ff";"class"="WARLOCK";"icon"=34939;"conditions"={"Aura gain"={1={"spell"="反衝";"auraType"="BUFF";"unit"="player";};};};};1017={"name"="冰封之霧！";"sticky"=T;"color"="0000ff";"class"="DEATHKNIGHT";"icon"=59052;"conditions"={"Aura gain"={1={"spell"="冰封之霧";"auraType"="BUFF";"unit"="player";};};};};1002={"name"="節能施法！";"sticky"=T;"color"="ffff00";"class"="MAGE;PRIEST;SHAMAN";"icon"=16246;"conditions"={"Aura gain"={1={"spell"="節能施法";"auraType"="BUFF";"unit"="player";};};};};1024={"name"="蝕星蔽月(日蝕) 憤怒！";"sticky"=T;"color"="ffffff";"class"="DRUID";"icon"=48517;"conditions"={"Aura gain"={1={"spell"=48517;"auraType"="BUFF";"unit"="player";};};};};};};};};};"profileKeys"={};"global"={"minimap"={"v2"=T;"angle"=345;};};"profiles"={"Default"={"gameDamage"=F;"gameText"=F;"gameHealing"=F;};};};};};};"windows"={"DUIPlusChat"={1="TOPLEFT";2="BOTTOMLEFT";3=0;4=212.0000047;};"DUIPlusAuraConfig"={1="TOPRIGHT";2="TOPRIGHT";3=0;4=-24.31003328;};};"t"="內建預設";"v"=1;}
]==]
DEFAULT_CFG = strtrim(DEFAULT_CFG)
