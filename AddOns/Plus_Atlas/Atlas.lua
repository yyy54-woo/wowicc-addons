------------------------------------------------------------
-- 副本圖鑑（參考 Atlas＋AtlasLoot）：巨龍 UI 風格的介面，資料用 Atlas 和 AtlasLoot 的
--   左：副本清單（分頁：巫妖王團隊／巫妖王地城／其他）
--   中：副本地圖（Atlas 的圖，上面有首領的編號位置）
--   右：首領清單；點首領 → 地圖位置換成掉落物品（10／25 人、英雄切換）
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("atlas", "副本圖鑑",
    "副本地圖、首領位置、各首領掉落（需要 Atlas 和 AtlasLoot 的資料）。", {
        defaults = { size = 10, heroic = false },
    })

local CATS = {
    { "巫妖王 團隊", { "IcecrownCitadelA", "IcecrownCitadelB", "IcecrownCitadelC", "RubySanctum", "TrialOfTheCrusader",
        "OnyxiasLair", "UlduarA", "UlduarB", "UlduarC", "UlduarD", "UlduarE", "Naxxramas", "ObsidianSanctum",
        "TheEyeOfEternity", "VaultOfArchavon" } },
    { "巫妖王 地城", { "FHTheForgeOfSouls", "FHPitOfSaron", "FHHallsOfReflection", "TrialOfTheChampion",
        "UtgardeKeep", "UtgardePinnacle", "TheNexus", "TheOculus", "AzjolNerub", "AhnKahet", "DrakTharonKeep",
        "VioletHold", "Gundrak", "UlduarHallsofStone", "UlduarHallsofLightning", "CoTOldStratholme" } },
    { "其他", nil },
}

local win, catBtns, instRows, entryRows = nil, {}, {}, {}
local curCat, curKey, curLoot = 1, nil, nil

local function HasData()
    return type(AtlasMaps) == "table"
end

local function CleanText(s)
    if type(s) ~= "string" then return "" end
    return s
end

local function ZoneName(key)
    local m = AtlasMaps[key]
    if not m then return key end
    local z = m.ZoneName
    return CleanText(type(z) == "table" and z[1] or z or key)
end

-- 「其他」分頁：AtlasMaps 裡不在前兩頁的
local function OtherKeys()
    local used, out = {}, {}
    for i = 1, 2 do for _, k in ipairs(CATS[i][2]) do used[k] = true end end
    for k in pairs(AtlasMaps) do if not used[k] then out[#out + 1] = k end end
    table.sort(out, function(a, b) return ZoneName(a) < ZoneName(b) end)
    return out
end

local function CatKeys(i)
    local list = CATS[i][2] or OtherKeys()
    local out = {}
    for _, k in ipairs(list) do if AtlasMaps[k] then out[#out + 1] = k end end
    return out
end

-- 這個地圖第 i 行對應的 AtlasLoot 表
local function LootTable(key, i)
    local layout = (AtlasLootNewBossButtons and AtlasLootNewBossButtons[key]) or (AtlasLootBossButtons and AtlasLootBossButtons[key])
    local t = layout and layout[i]
    if not t or t == "" then return nil end
    return t
end

-- 依目前的人數／英雄設定找實際的表名
local function ResolveLoot(base)
    if not base then return nil end
    if not AtlasLoot_Data then return base end
    local tries = {}
    if M.db.size == 25 then
        if M.db.heroic then tries[#tries + 1] = base .. "25ManHEROIC" end
        tries[#tries + 1] = base .. "25Man"
    end
    if M.db.heroic then tries[#tries + 1] = base .. "HEROIC" end
    tries[#tries + 1] = base
    for _, n in ipairs(tries) do if AtlasLoot_Data[n] then return n end end
    return base
end

-- AtlasLoot 的資料在隨需載入的模組裡（巫妖王之怒等），第一次看時載入
local function EnsureLootData()
    if AtlasLoot_Data and AtlasLoot_Data["ICCLordMarrowgar"] then return end
    for _, n in ipairs({ "AtlasLoot_WrathoftheLichKing", "AtlasLoot_BurningCrusade", "AtlasLoot_OriginalWoW", "AtlasLoot_WorldEvents" }) do
        if not IsAddOnLoaded(n) then pcall(LoadAddOn, n) end
    end
end

------------------------------------------------------------
-- 畫面
------------------------------------------------------------
local function Build()
    win = P.Window("DUIPlusDungeon", "副本圖鑑", 1000, 600)
    local c = win.content

    -- 左：分頁＋副本清單
    local left = CreateFrame("Frame", nil, c)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(200)
    P.Skin(left, T.content, T.border)
    for i, cat in ipairs(CATS) do
        local b = P.Button(left, cat[1], 64, 20, function()
            curCat = i
            M:RefreshList()
        end)
        b:SetPoint("TOPLEFT", 2 + (i - 1) * 66, -2)
        b.text:SetFont(STANDARD_TEXT_FONT, 11, "")
        catBtns[i] = b
    end
    local scroll = CreateFrame("ScrollFrame", "DUIPlusDungeonScroll", left, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 2, -26)
    scroll:SetPoint("BOTTOMRIGHT", -24, 2)
    scroll:SetScript("OnVerticalScroll", function(self, off)
        FauxScrollFrame_OnVerticalScroll(self, off, 20, function() M:RefreshList() end)
    end)
    win.scroll = scroll
    for i = 1, 26 do
        local r = P.Button(left, "", 174, 19, function(self)
            if self.key then M:ShowMap(self.key) end
        end)
        r:SetPoint("TOPLEFT", 2, -26 - (i - 1) * 20)
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetWidth(164)
        r.text:SetFont(STANDARD_TEXT_FONT, 11, "")
        instRows[i] = r
    end

    -- 中：地圖／掉落
    local mid = CreateFrame("Frame", nil, c)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    mid:SetWidth(512)
    mid:SetHeight(512)
    P.Skin(mid, { 0, 0, 0, 1 }, T.border)
    win.map = mid:CreateTexture(nil, "ARTWORK")
    win.map:SetPoint("TOPLEFT", 1, -1)
    win.map:SetPoint("BOTTOMRIGHT", -1, 1)
    win.mapTitle = P.Text(c, 14, 1, 0.82, 0)
    win.mapTitle:SetPoint("TOPLEFT", mid, "BOTTOMLEFT", 2, -8)
    win.mapTitle:SetWidth(512)
    win.mapInfo = P.Text(c, 11, 0.7, 0.7, 0.7)
    win.mapInfo:SetPoint("TOPLEFT", win.mapTitle, "BOTTOMLEFT", 0, -4)
    win.noData = P.Text(mid, 13, 1, 0.5, 0.3)
    win.noData:SetPoint("CENTER")
    win.noData:SetJustifyH("CENTER")
    win.noData:SetWidth(440)

    -- 掉落面板（蓋在地圖上）
    local loot = CreateFrame("Frame", nil, mid)
    loot:SetAllPoints()
    loot:SetFrameLevel(mid:GetFrameLevel() + 5)
    P.Skin(loot, { 0.05, 0.05, 0.07, 0.97 }, T.border)
    loot:Hide()
    win.loot = loot
    win.lootTitle = P.Text(loot, 14, 1, 0.82, 0)
    win.lootTitle:SetPoint("TOPLEFT", 10, -10)
    local back = P.Button(loot, "返回地圖", 70, 20, function() loot:Hide() curLoot = nil end)
    back:SetPoint("TOPRIGHT", -6, -6)
    local b10 = P.Button(loot, "10 人", 50, 20, function() M.db.size = 10 M:ShowLoot(curLoot) end)
    b10:SetPoint("RIGHT", back, "LEFT", -12, 0)
    local b25 = P.Button(loot, "25 人", 50, 20, function() M.db.size = 25 M:ShowLoot(curLoot) end)
    b25:SetPoint("LEFT", b10, "RIGHT", 2, 0)
    local bh = P.Button(loot, "英雄", 44, 20, function() M.db.heroic = not M.db.heroic M:ShowLoot(curLoot) end)
    bh:SetPoint("RIGHT", b10, "LEFT", -6, 0)
    win.b10, win.b25, win.bh = b10, b25, bh
    win.items = {}
    for i = 1, 30 do
        local it = CreateFrame("Button", nil, loot)
        it:SetWidth(246)
        it:SetHeight(30)
        local col, row = (i <= 15) and 0 or 1, (i - 1) % 15
        it:SetPoint("TOPLEFT", 8 + col * 250, -36 - row * 31)
        it.icon = it:CreateTexture(nil, "ARTWORK")
        it.icon:SetWidth(26)
        it.icon:SetHeight(26)
        it.icon:SetPoint("LEFT")
        it.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        it.name = P.Text(it, 12)
        it.name:SetPoint("TOPLEFT", it.icon, "TOPRIGHT", 6, -1)
        it.name:SetWidth(210)
        it.sub = P.Text(it, 10, 0.6, 0.6, 0.6)
        it.sub:SetPoint("BOTTOMLEFT", it.icon, "BOTTOMRIGHT", 6, 1)
        it.sub:SetWidth(210)
        it:SetHighlightTexture(P.FLAT)
        it:GetHighlightTexture():SetVertexColor(T.accent[1], T.accent[2], T.accent[3], 0.15)
        it:SetScript("OnEnter", function(self)
            if not self.id then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.id)
            GameTooltip:Show()
        end)
        it:SetScript("OnLeave", function() GameTooltip:Hide() end)
        it:SetScript("OnClick", function(self)
            if not self.id then return end
            local _, link = GetItemInfo(self.id)
            if link and IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(link)
            elseif link and IsModifiedClick("DRESSUP") then DressUpItemLink(link) end
        end)
        win.items[i] = it
    end

    -- 右：首領／地點清單
    local right = CreateFrame("Frame", nil, c)
    right:SetPoint("TOPLEFT", mid, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT")
    P.Skin(right, T.content, T.border)
    local rt = P.Text(right, 12, 0.7, 0.7, 0.7)
    rt:SetPoint("TOPLEFT", 8, -6)
    rt:SetText("首領與地點（點首領看掉落）")
    for i = 1, 26 do
        local r = P.Button(right, "", 250, 19, function(self)
            if self.loot then M:ShowLoot(self.loot, self.label) end
        end)
        r:SetPoint("TOPLEFT", 4, -24 - (i - 1) * 20)
        r:SetPoint("RIGHT", -4, 0)
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetPoint("RIGHT", -6, 0)
        r.text:SetFont(STANDARD_TEXT_FONT, 11, "")
        entryRows[i] = r
    end
    win.OnShowHook = function() M:RefreshList() end
end

function M:RefreshList()
    if not win then return end
    for i, b in ipairs(catBtns) do b:SetActive(i == curCat) end
    if not HasData() then
        for _, r in ipairs(instRows) do r:Hide() end
        win.noData:SetText("找不到 Atlas 的資料。\n請確認插件清單裡有勾選 Atlas 和 AtlasLoot。")
        return
    end
    win.noData:SetText("")
    local keys = CatKeys(curCat)
    FauxScrollFrame_Update(win.scroll, #keys, #instRows, 20)
    local off = FauxScrollFrame_GetOffset(win.scroll)
    for i, r in ipairs(instRows) do
        local k = keys[i + off]
        r.key = k
        if k then
            r.text:SetText(ZoneName(k))
            r:SetActive(k == curKey)
            r:Show()
        else
            r:Hide()
        end
    end
    if not curKey and keys[1] then self:ShowMap(keys[1]) end
end

function M:ShowMap(key)
    curKey = key
    curLoot = nil
    win.loot:Hide()
    local m = AtlasMaps[key]
    win.map:SetTexture("Interface\\AddOns\\Atlas\\Images\\Maps\\" .. key)
    win.mapTitle:SetText(ZoneName(key))
    local info = {}
    if m.Location then info[#info + 1] = "位置：" .. CleanText(type(m.Location) == "table" and m.Location[1] or m.Location) end
    if m.LevelRange then info[#info + 1] = "等級：" .. m.LevelRange end
    if m.PlayerLimit then info[#info + 1] = "人數：" .. m.PlayerLimit end
    win.mapInfo:SetText(table.concat(info, "　"))
    for i, r in ipairs(entryRows) do
        local e = m[i]
        if type(e) == "table" and e[1] then
            r.label = CleanText(e[1])
            r.text:SetText(r.label)
            r.loot = LootTable(key, i)
            r:SetActive(false)
            if r.loot then r.text:SetText(r.label .. "  |cff1784d1(掉落)|r") end
            r:Show()
        else
            r:Hide()
        end
    end
    self:RefreshList()
end

function M:ShowLoot(base, label)
    if not base then return end
    EnsureLootData()
    curLoot = base
    local name = ResolveLoot(base)
    local data = AtlasLoot_Data and AtlasLoot_Data[name]
    win.b10:SetActive(M.db.size == 10)
    win.b25:SetActive(M.db.size == 25)
    win.bh:SetActive(M.db.heroic)
    win.lootTitle:SetText((label and label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or base))
    for i, it in ipairs(win.items) do it:Hide() it.id = nil end
    if not data then
        win.lootTitle:SetText(win.lootTitle:GetText() .. "  |cffff6060（沒有掉落資料）|r")
        win.loot:Show()
        return
    end
    -- 依 AtlasLoot 的格位（1～15 左欄、16～30 右欄）
    for _, row in ipairs(data) do
        local slot, id, icon, text, sub = row[1], row[2], row[3], row[4], row[5]
        local it = type(slot) == "number" and win.items[slot]
        if it and id and id ~= 0 then
            local itemName, _, quality, _, _, _, _, _, _, tex = GetItemInfo(id)
            local q = quality or tonumber((text or ""):match("=q(%d)=") or 1)
            local c = ITEM_QUALITY_COLORS[q] or ITEM_QUALITY_COLORS[1]
            it.id = id
            it.icon:SetTexture(tex or GetItemIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
            it.name:SetText(itemName or (text or ""):gsub("=q%d=", ""))
            it.name:SetTextColor(c.r, c.g, c.b)
            it.sub:SetText((sub or ""):gsub("=ds=", ""):gsub("#%w+#", ""):gsub("^[,%s]+", ""))
            it:Show()
        elseif it and type(icon) == "string" and icon ~= "" then
            -- 分類標題列
            it.icon:SetTexture("Interface\\Icons\\" .. icon)
            it.name:SetText((text or ""):gsub("=q%d=", ""))
            it.name:SetTextColor(1, 0.82, 0)
            it.sub:SetText("")
            it:Show()
        end
    end
    win.loot:Show()
end

function M:Toggle()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show() end
end

function M:Enable()
    if not self.mm then
        self.mm = P.MinimapButton("atlas", "Interface\\Icons\\INV_Misc_Map02", "副本圖鑑",
            { "左鍵：打開副本地圖／首領掉落" }, function() M:Toggle() end, 75)
    end
end

function M:Disable()
    if win then win:Hide() end
end

function M:OpenButton() self:Toggle() end

SLASH_DUIPLUSATLAS1 = "/duiatlas"
SlashCmdList.DUIPLUSATLAS = function() M:Toggle() end

