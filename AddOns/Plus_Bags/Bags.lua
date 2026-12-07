------------------------------------------------------------
-- 整合背包（參考 Bagnon）：所有背包合成一個視窗、銀行也一樣
--   搜尋（物品名稱）、品質邊框、金錢、格子數；B 鍵／點背包都會打開這個
--   DragonUI 自己的 Combuctor 背包有開時，這裡自動讓開（不會兩個一起出現）
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("bags", "整合背包",
    "所有背包合成一個視窗（銀行也是），可以搜尋物品。", {
        defaults = { columns = 10, size = 36, showIlvl = true, showBoE = true, quality = true, junk = true,
                     mode = "bags" }, -- mode：bags＝依背包順序、category＝依分類一排一排（空格合成一格）
    })

local INV_BAGS = { 0, 1, 2, 3, 4 }
local BANK_BAGS = { -1, 5, 6, 7, 8, 9, 10, 11 }

local holders, buttons = {}, {}

-- 分類模式：物品類別 → 分類名稱（GetAuctionItemClasses 回傳的是遊戲語系的名稱）
--   武器、護甲 → 裝備；其餘照拍賣場分類；灰色品質 → 垃圾
local CAT_ORDER = { "裝備", "寶石", "消耗品", "雕紋", "商品（材料）", "配方", "任務", "容器", "彈藥", "雜項", "垃圾", "其他" }
local CAT_RANK = {}
for i, name in ipairs(CAT_ORDER) do CAT_RANK[name] = i end
local CLASS_TO_CAT
local function CategoryOf(link, quality)
    if not CLASS_TO_CAT then
        CLASS_TO_CAT = {}
        local names = { "裝備", "裝備", "容器", "消耗品", "雕紋", "商品（材料）", "彈藥", "彈藥", "配方", "寶石", "雜項", "任務" }
        for i, cls in ipairs({ GetAuctionItemClasses() }) do
            if names[i] then CLASS_TO_CAT[cls] = names[i] end
        end
    end
    if quality == 0 then return "垃圾" end
    local _, _, _, _, _, itemType = GetItemInfo(link)
    if not itemType then return "其他" end -- 物品資料還沒載入，載入後會重新排
    return CLASS_TO_CAT[itemType] or "雜項"
end

local function Holder(parent, bag)
    local key = parent:GetName() .. bag
    if not holders[key] then
        local h = CreateFrame("Frame", nil, parent)
        h:SetID(bag) -- 物品按鈕用「父框的 ID」當背包編號
        h:SetAllPoints()
        holders[key] = h
    end
    return holders[key]
end

local function ItemButton(parent, bag, slot)
    local key = parent:GetName() .. "_" .. bag .. "_" .. slot
    local b = buttons[key]
    if b then return b end
    local name = "DUIPlusItem" .. parent:GetName():gsub("%W", "") .. (bag + 10) .. "_" .. slot
    b = CreateFrame("Button", name, Holder(parent, bag), "ContainerFrameItemButtonTemplate")
    b:SetID(slot)
    b.bag, b.slot = bag, slot
    -- 空格底圖
    b.empty = b:CreateTexture(nil, "BACKGROUND")
    b.empty:SetAllPoints()
    b.empty:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
    b.empty:SetVertexColor(0.6, 0.6, 0.6, 0.8)
    -- 品質邊框
    b.qb = b:CreateTexture(nil, "OVERLAY")
    b.qb:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.qb:SetBlendMode("ADD")
    b.qb:SetPoint("CENTER")
    b.qb:Hide()
    -- 裝等（左下）、裝綁（左上）、灰色垃圾（右上的金幣）
    local ov = CreateFrame("Frame", nil, b)
    ov:SetAllPoints()
    ov:SetFrameLevel(b:GetFrameLevel() + 3)
    b.ilvl = P.Text(ov, 11, 1, 1, 1, "OUTLINE")
    b.ilvl:SetPoint("BOTTOMLEFT", 2, 2)
    b.boe = P.Text(ov, 9, 0.2, 1, 0.2, "OUTLINE")
    b.boe:SetPoint("TOPLEFT", 1, -1)
    b.junk = ov:CreateTexture(nil, "OVERLAY")
    b.junk:SetTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Up")
    b.junk:SetWidth(14)
    b.junk:SetHeight(14)
    b.junk:SetPoint("TOPRIGHT", 1, 1)
    b.junk:Hide()
    b.freeText = P.Text(ov, 13, 0.9, 0.9, 0.9, "OUTLINE")
    b.freeText:SetPoint("CENTER")
    -- 銀行主格（-1）的提示要用「身上欄位」的方式顯示
    if bag == -1 then
        local function Show(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip:SetInventoryItem("player", BankButtonIDToInvSlotID(self.slot)) then
                GameTooltip:Show()
            else
                GameTooltip:Hide()
            end
        end
        b:SetScript("OnEnter", Show)
        -- 範本會用「背包」的方式重抓提示（銀行本身的格子抓不到，只剩拍賣價格那幾行）：
        -- 範本的 OnUpdate 和 GameTooltip 每 0.2 秒呼叫的 UpdateTooltip 都要換掉，不然兩種提示會互相跳
        b:SetScript("OnUpdate", nil)
        b.UpdateTooltip = Show
    end
    buttons[key] = b
    return b
end

-- 裝綁判斷：掃這一格的物品提示（有「裝備後綁定」而且沒有「已綁定」）；結果依物品連結記住
local scanTip = CreateFrame("GameTooltip", "DUIPlusBagScan", nil, "GameTooltipTemplate")
local boeCache = {}
local function IsBoE(bag, slot, link)
    local key = bag .. ":" .. slot
    local c = boeCache[key]
    if c and c.link == link then return c.boe end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    if bag == -1 then
        scanTip:SetInventoryItem("player", BankButtonIDToInvSlotID(slot))
    else
        scanTip:SetBagItem(bag, slot)
    end
    local boe = false
    for i = 2, math.min(scanTip:NumLines(), 5) do
        local fs = _G["DUIPlusBagScanTextLeft" .. i]
        local s = fs and fs:GetText()
        if s == ITEM_SOULBOUND or s == ITEM_BIND_ON_PICKUP then boe = false break end
        if s == ITEM_BIND_ON_EQUIP then boe = true break end
    end
    scanTip:Hide()
    boeCache[key] = { link = link, boe = boe }
    return boe
end

local function UpdateButton(b, filter)
    local tex, count, locked, quality, _, _, link = GetContainerItemInfo(b.bag, b.slot)
    SetItemButtonTexture(b, tex)
    SetItemButtonCount(b, count)
    SetItemButtonDesaturated(b, locked)
    local cd = _G[b:GetName() .. "Cooldown"]
    if cd then
        local s, d, e = GetContainerItemCooldown(b.bag, b.slot)
        CooldownFrame_SetTimer(cd, s or 0, d or 0, e or 0)
        if not tex then cd:Hide() end
    end
    if tex then b.empty:Hide() else b.empty:Show() end
    -- 品質（物品資訊沒快取時用連結的顏色）
    if link and not quality then quality = select(3, GetItemInfo(link)) end
    -- 裝等、裝綁、垃圾
    local ilvl, equipLoc
    if link then
        local _
        _, _, _, ilvl, _, _, _, _, equipLoc = GetItemInfo(link)
    end
    local isGear = equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_BAG" and equipLoc ~= "INVTYPE_AMMO" and equipLoc ~= "INVTYPE_QUIVER"
    if tex and M.db.showIlvl and isGear and ilvl and ilvl > 1 then
        local qc = ITEM_QUALITY_COLORS[quality or 1]
        b.ilvl:SetText(ilvl)
        b.ilvl:SetTextColor(qc.r, qc.g, qc.b)
    else
        b.ilvl:SetText("")
    end
    if tex and M.db.showBoE and isGear and IsBoE(b.bag, b.slot, link) then b.boe:SetText("裝綁") else b.boe:SetText("") end
    if tex and M.db.junk and quality == 0 then b.junk:Show() else b.junk:Hide() end
    if tex and M.db.quality and quality and quality >= 2 then
        local c = ITEM_QUALITY_COLORS[quality]
        b.qb:SetVertexColor(c.r, c.g, c.b, 0.9)
        b.qb:Show()
    else
        b.qb:Hide()
    end
    -- 搜尋：名稱不符的變暗
    if filter and filter ~= "" then
        local name = link and GetItemInfo(link)
        if name and name:lower():find(filter, 1, true) then b:SetAlpha(1) else b:SetAlpha(0.2) end
    else
        b:SetAlpha(1)
    end
end

------------------------------------------------------------
-- 視窗（背包、銀行共用）
------------------------------------------------------------
local function MakeWindow(name, title, bags)
    local w = P.Window(name, title, 400, 300)
    w.bags = bags
    w.list = {}

    -- 搜尋框
    local search = CreateFrame("EditBox", name .. "Search", w.content)
    search:SetHeight(20)
    search:SetPoint("TOPLEFT", 0, 0)
    search:SetPoint("TOPRIGHT", 0, 0)
    search:SetAutoFocus(false)
    search:SetFont(STANDARD_TEXT_FONT, 12, "")
    search:SetTextInsets(6, 6, 0, 0)
    P.Skin(search, T.content, T.border)
    local hint = P.Text(search, 11, 0.5, 0.5, 0.5)
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText("搜尋物品…")
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        local t = self:GetText()
        if t == "" then hint:Show() else hint:Hide() end
        w.filter = t:lower()
        w:UpdateItems()
    end)
    w.search = search

    -- 背包欄：目前裝的背包（銀行＝銀行的背包欄）
    --   游標指著＝那個背包的物品變亮、其他變暗；點一下＝拿起背包（換背包）；把背包拖上來＝裝上
    --   銀行還沒買的欄位：點第一個可以買
    w.bagBar = CreateFrame("Frame", nil, w.content)
    w.bagBar:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -6)
    w.bagBar:SetHeight(26)
    w.bagBar:SetWidth(10)
    w.bagBtns = {}
    for i, bag in ipairs(bags) do
        local bb = CreateFrame("Button", nil, w.bagBar)
        bb:SetWidth(26)
        bb:SetHeight(26)
        bb:SetPoint("LEFT", (i - 1) * 29, 0)
        P.Skin(bb, T.content, T.border)
        bb.icon = bb:CreateTexture(nil, "ARTWORK")
        bb.icon:SetPoint("TOPLEFT", 1, -1)
        bb.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        bb.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        bb.count = P.Text(bb, 9, 1, 1, 1, "OUTLINE")
        bb.count:SetPoint("BOTTOMRIGHT", -1, 1)
        bb.count:SetJustifyH("RIGHT")
        bb:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        bb.bag = bag
        bb.bankIndex = (bag >= 5) and (bag - 4) or nil
        bb.inv = (bag > 0) and ContainerIDToInventoryID(bag) or nil
        bb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        bb:RegisterForDrag("LeftButton")
        local function locked(self)
            return self.bankIndex and self.bankIndex > (GetNumBankSlots() or 0)
        end
        bb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if self.bag == 0 then
                GameTooltip:SetText(BACKPACK_TOOLTIP or "背包")
            elseif self.bag == -1 then
                GameTooltip:SetText("銀行本身的格子")
            elseif locked(self) then
                GameTooltip:SetText("還沒買的銀行背包欄", 1, 0.3, 0.3)
                if self.bankIndex == (GetNumBankSlots() or 0) + 1 then
                    local cost = GetBankSlotCost(self.bankIndex)
                    if cost then SetTooltipMoney(GameTooltip, cost) end
                    GameTooltip:AddLine("點一下購買這一格", 0.6, 0.8, 1)
                end
            elseif self.inv and GetInventoryItemLink("player", self.inv) then
                GameTooltip:SetInventoryItem("player", self.inv)
                GameTooltip:AddLine("點一下＝拿起這個背包（換背包）", 0.6, 0.6, 0.6)
            else
                GameTooltip:SetText("空的背包欄位")
                GameTooltip:AddLine("把背包拖到這裡＝裝上", 0.6, 0.6, 0.6)
            end
            GameTooltip:Show()
            -- 這個背包的物品亮、其他暗
            for _, b in ipairs(w.list) do b:SetAlpha(b.bag == self.bag and 1 or 0.2) end
        end)
        bb:SetScript("OnLeave", function()
            GameTooltip:Hide()
            w:UpdateItems()
        end)
        local function put(self)
            if self.inv and CursorHasItem() then PutItemInBag(self.inv) return true end
        end
        bb:SetScript("OnClick", function(self)
            if put(self) then return end
            if locked(self) then
                if self.bankIndex == (GetNumBankSlots() or 0) + 1 then
                    BankFrame.nextSlotCost = GetBankSlotCost(self.bankIndex) -- 購買確認視窗要顯示的價錢
                    StaticPopup_Show("CONFIRM_BUY_BANK_SLOT")
                end
                return
            end
            if self.inv then PickupBagFromSlot(self.inv) end
        end)
        bb:SetScript("OnReceiveDrag", put)
        bb:SetScript("OnDragStart", function(self)
            if self.inv and not locked(self) then PickupBagFromSlot(self.inv) end
        end)
        w.bagBtns[i] = bb
    end
    w.bagBar:SetWidth(#bags * 29)

    function w:UpdateBagBar()
        for _, bb in ipairs(self.bagBtns) do
            local tex
            if bb.bag == 0 then
                tex = "Interface\\Buttons\\Button-Backpack-Up"
            elseif bb.bag == -1 then
                tex = "Interface\\Icons\\INV_Misc_Bag_10_Blue"
            elseif bb.inv then
                tex = GetInventoryItemTexture("player", bb.inv)
            end
            local isLocked = bb.bankIndex and bb.bankIndex > (GetNumBankSlots() or 0)
            bb.icon:SetTexture(tex or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
            if isLocked then bb.icon:SetVertexColor(1, 0.2, 0.2) else bb.icon:SetVertexColor(1, 1, 1) end
            local n = GetContainerNumSlots(bb.bag) or 0
            if n > 0 then
                bb.count:SetText((GetContainerNumFreeSlots(bb.bag) or 0) .. "/" .. n)
            else
                bb.count:SetText("")
            end
        end
    end

    w.grid = CreateFrame("Frame", name .. "Grid", w.content)
    w.grid:SetPoint("TOPLEFT", w.bagBar, "BOTTOMLEFT", 0, -6)

    -- 底部：金錢、格子數
    w.money = CreateFrame("Frame", name .. "Money", w.content, "SmallMoneyFrameTemplate")
    w.money:SetPoint("BOTTOMRIGHT", 10, 0)
    w.slots = P.Text(w.content, 11, 0.7, 0.7, 0.7)
    w.slots:SetPoint("BOTTOMLEFT", 0, 2)

    -- 分類標題（重複使用）
    w.headers = {}
    local function Header(i)
        if not w.headers[i] then
            local h = P.Text(w.grid, 12, 1, 0.82, 0)
            h:SetJustifyH("LEFT")
            w.headers[i] = h
        end
        return w.headers[i]
    end

    local function SizeButton(b, size)
        b:ClearAllPoints()
        b:SetWidth(size)
        b:SetHeight(size)
        b.qb:SetWidth(size * 1.75)
        b.qb:SetHeight(size * 1.75)
        local nt = _G[b:GetName() .. "NormalTexture"]
        if nt then nt:SetWidth(size * 1.7) nt:SetHeight(size * 1.7) end
        b.freeText:SetText("")
    end

    -- 分類模式：每個分類一個標題＋一排排物品；空格全部合成一格，上面顯示剩幾格
    function w:LayoutCategories()
        local cols, size, gap = M.db.columns, M.db.size, 2
        local groups, empties = {}, {}
        for _, b in ipairs(self.list) do
            local _, _, _, quality, _, _, link = GetContainerItemInfo(b.bag, b.slot)
            if link then
                if not quality then quality = select(3, GetItemInfo(link)) end
                local cat = CategoryOf(link, quality)
                groups[cat] = groups[cat] or {}
                local name, _, q, ilvl = GetItemInfo(link)
                b.sortQ, b.sortL, b.sortN = q or quality or 1, ilvl or 0, name or ""
                table.insert(groups[cat], b)
            else
                table.insert(empties, b)
            end
        end
        for _, h in ipairs(self.headers) do h:Hide() end
        local y, hi = 0, 0
        local function Row(list)
            for i, b in ipairs(list) do
                local row, col = math.floor((i - 1) / cols), (i - 1) % cols
                SizeButton(b, size)
                b:SetPoint("TOPLEFT", self.grid, "TOPLEFT", col * (size + gap), -(y + row * (size + gap)))
                b:Show()
            end
            y = y + math.ceil(#list / cols) * (size + gap) + 4
        end
        for _, cat in ipairs(CAT_ORDER) do
            local list = groups[cat]
            if list and #list > 0 then
                -- 同一類裡：品質高的在前，再來物品等級、名稱
                table.sort(list, function(a, b)
                    if a.sortQ ~= b.sortQ then return a.sortQ > b.sortQ end
                    if a.sortL ~= b.sortL then return a.sortL > b.sortL end
                    return a.sortN < b.sortN
                end)
                hi = hi + 1
                local h = Header(hi)
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", self.grid, "TOPLEFT", 0, -y)
                h:SetText(cat .. "：" .. #list)
                h:Show()
                y = y + 16
                Row(list)
            end
        end
        -- 剩餘空格：只放一格（物品可以拖進去），格子中間顯示剩幾格；其他空格藏起來
        hi = hi + 1
        local h = Header(hi)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", self.grid, "TOPLEFT", 0, -y)
        h:SetText("空格：" .. #empties)
        h:Show()
        y = y + 16
        for i, b in ipairs(empties) do
            if i == 1 then
                SizeButton(b, size)
                b:SetPoint("TOPLEFT", self.grid, "TOPLEFT", 0, -y)
                b:Show()
                b.freeText:SetText(#empties)
            else
                b:Hide()
            end
        end
        if #empties > 0 then y = y + size + gap end
        return cols * (size + gap) - gap, math.max(size, y)
    end

    -- 排出所有格子
    function w:Layout()
        local cols, size, gap = M.db.columns, M.db.size, 2
        wipe(self.list)
        for _, bag in ipairs(self.bags) do
            local n = GetContainerNumSlots(bag) or 0
            for slot = 1, n do
                self.list[#self.list + 1] = ItemButton(self.grid, bag, slot)
            end
        end
        -- 先把舊的（換掉的背包）藏起來
        for key, b in pairs(buttons) do
            if b:GetParent():GetParent() == self.grid then b:Hide() end
        end
        if M.db.mode == "category" then
            local gw, gh = self:LayoutCategories()
            self.grid:SetWidth(gw)
            self.grid:SetHeight(gh)
            self:SetWidth(math.max(gw + 16, 260, #self.bags * 29 + 16))
            self:SetHeight(gh + 40 + 26 + 30 + 8 + 32)
            self:UpdateBagBar()
            self:UpdateItems()
            return
        end
        for _, h in ipairs(self.headers) do h:Hide() end
        for i, b in ipairs(self.list) do
            local row, col = math.floor((i - 1) / cols), (i - 1) % cols
            b:ClearAllPoints()
            b:SetWidth(size)
            b:SetHeight(size)
            b.qb:SetWidth(size * 1.75)
            b.qb:SetHeight(size * 1.75)
            local nt = _G[b:GetName() .. "NormalTexture"]
            if nt then nt:SetWidth(size * 1.7) nt:SetHeight(size * 1.7) end
            b.freeText:SetText("")
            b:SetPoint("TOPLEFT", self.grid, "TOPLEFT", col * (size + gap), -row * (size + gap))
            b:Show()
        end
        local rows = math.max(1, math.ceil(#self.list / cols))
        local gw, gh = cols * (size + gap) - gap, rows * (size + gap) - gap
        self.grid:SetWidth(gw)
        self.grid:SetHeight(gh)
        self:SetWidth(math.max(gw + 16, 260, #self.bags * 29 + 16))
        self:SetHeight(gh + 40 + 26 + 30 + 8 + 32)
        self:UpdateBagBar()
        self:UpdateItems()
    end

    function w:UpdateItems()
        local free, total = 0, 0
        for _, b in ipairs(self.list) do
            UpdateButton(b, self.filter)
            total = total + 1
            if not GetContainerItemInfo(b.bag, b.slot) then free = free + 1 end
        end
        self.slots:SetText(format("空格 %d／%d", free, total))
        MoneyFrame_Update(self.money:GetName(), GetMoney())
    end
    return w
end

local inv, bank
local hooked = false

-- DragonUI 的 Combuctor 背包開著時，這裡讓開
local function CombuctorOn()
    local d = DragonUI and DragonUI.db and DragonUI.db.profile
    return d and d.modules and d.modules.combuctor and d.modules.combuctor.enabled
end

local function Active() return P.IsEnabled("bags") and not CombuctorOn() end

local function ShowInv()
    if not inv:IsShown() then
        inv:Layout()
        inv:Show()
    end
end
local function ToggleInv()
    if inv:IsShown() then inv:Hide() else ShowInv() end
end

-- 取代遊戲原本開背包的方式（B 鍵、點背包圖示、開商人／郵件時自動開）
local orig = {}
local function HookBags()
    if hooked then return end
    hooked = true
    for _, fn in ipairs({ "ToggleBackpack", "OpenBackpack", "CloseBackpack", "ToggleBag", "OpenAllBags", "CloseAllBags", "OpenBag", "CloseBag" }) do
        orig[fn] = _G[fn]
    end
    ToggleBackpack = function(...) if Active() then return ToggleInv() end return orig.ToggleBackpack(...) end
    OpenBackpack = function(...) if Active() then return ShowInv() end return orig.OpenBackpack(...) end
    CloseBackpack = function(...) if Active() then return inv:Hide() end return orig.CloseBackpack(...) end
    ToggleBag = function(id, ...)
        if Active() and id and id >= 0 and id <= 4 then return ToggleInv() end
        return orig.ToggleBag(id, ...)
    end
    OpenAllBags = function(...) if Active() then return ToggleInv() end return orig.OpenAllBags(...) end
    CloseAllBags = function(...) if Active() then return inv:Hide() end return orig.CloseAllBags(...) end
    OpenBag = function(id, ...)
        if Active() and id and id >= 0 and id <= 4 then return ShowInv() end
        return orig.OpenBag(id, ...)
    end
    CloseBag = function(id, ...)
        if Active() and id and id >= 0 and id <= 4 then return inv:Hide() end
        return orig.CloseBag(id, ...)
    end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(self, event, arg1)
    if not Active() then return end
    if event == "BANKFRAME_OPENED" then
        -- 原本的銀行視窗不顯示（關掉它會中斷銀行），改開我們的
        BankFrame:Hide()
        bank:Layout()
        bank:Show()
        ShowInv()
    elseif event == "BANKFRAME_CLOSED" then
        bank:Hide()
    elseif event == "BAG_UPDATE" or event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED"
        or (event == "GET_ITEM_INFO_RECEIVED" and M.db.mode == "category") then
        -- 換背包會改格子數：重新排
        if inv:IsShown() then inv:Layout() end
        if bank:IsShown() then bank:Layout() end
    else
        if inv:IsShown() then inv:UpdateItems() end
        if bank:IsShown() then bank:UpdateItems() end
    end
end)

function M:Init()
    inv = MakeWindow("DUIPlusBags", "背包", INV_BAGS)
    inv:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -80, 120)
    bank = MakeWindow("DUIPlusBank", "銀行", BANK_BAGS)
    bank:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 60, -120)
    bank:SetScript("OnHide", function() CloseBankFrame() end)
    -- 設定（標題列上的小按鈕）
    local cfg = P.Button(inv.bar, "設定", 44, 20, function() M:ToggleConfig() end)
    cfg:SetPoint("RIGHT", inv.close, "LEFT", -4, 0)
    cfg.tip = "背包設定：顯示裝等、裝綁、品質邊框、垃圾標記、每列格數、格子大小"
    -- 分類／背包 模式切換（背包、銀行一起切）
    local function ModeButton(win, anchor)
        local b
        b = P.Button(win.bar, (M.db and M.db.mode == "category") and "依背包" or "分類", 52, 20, function()
            M.db.mode = (M.db.mode == "category") and "bags" or "category"
            if inv.modeBtn then inv.modeBtn.text:SetText(M.db.mode == "category" and "依背包" or "分類") end
            if bank.modeBtn then bank.modeBtn.text:SetText(M.db.mode == "category" and "依背包" or "分類") end
            if inv:IsShown() then inv:Layout() end
            if bank:IsShown() then bank:Layout() end
        end)
        b:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
        b.tip = "切換排列方式：「分類」＝裝備、寶石、消耗品…一類一排，空格合成一格；「依背包」＝照背包順序"
        win.modeBtn = b
    end
    ModeButton(inv, cfg)
    ModeButton(bank, bank.close)
end

function M:Enable()
    HookBags()
    if BankFrame then BankFrame:UnregisterEvent("BANKFRAME_OPENED") end
    for _, e in ipairs({ "BAG_UPDATE", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY", "BANKFRAME_OPENED",
        "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "UNIT_INVENTORY_CHANGED",
        "GET_ITEM_INFO_RECEIVED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    if not self.mm then
        self.mm = P.MinimapButton("bags", "Interface\\Icons\\INV_Misc_Bag_08", "整合背包",
            { "左鍵：打開／關閉背包" }, function() ToggleInv() end, 45)
    end
    if CombuctorOn() then
        P.Print("DragonUI 的 Combuctor 背包已開啟，整合背包先讓開（要用這個請在 DragonUI 關掉 Combuctor）。")
    end
end

function M:Disable()
    ev:UnregisterAllEvents()
    if BankFrame then BankFrame:RegisterEvent("BANKFRAME_OPENED") end
    if inv then inv:Hide() end
    if bank then bank:Hide() end
end

function M:OpenButton() ToggleInv() end

-- 背包設定視窗
local cfgWin
local function Relayout()
    if inv and inv:IsShown() then inv:Layout() end
    if bank and bank:IsShown() then bank:Layout() end
end
function M:ToggleConfig()
    if not cfgWin then
        cfgWin = P.Window("DUIPlusBagsConfig", "背包設定", 300, 330)
        local c = cfgWin.content
        local y = 0
        local function Add(w, h)
            w:SetPoint("TOPLEFT", 0, -y)
            y = y + (h or 26)
        end
        local function Chk(text, key)
            Add(P.Check(c, text, function() return M.db[key] end, function(v) M.db[key] = v Relayout() end))
        end
        Chk("顯示裝等（裝備左下角）", "showIlvl")
        Chk("顯示「裝綁」（還沒綁定的裝備）", "showBoE")
        Chk("品質邊框（綠色以上）", "quality")
        Chk("灰色垃圾顯示金幣標記", "junk")
        Add(P.Check(c, "分類模式（一類一排，空格合成一格）", function() return M.db.mode == "category" end, function(v)
            M.db.mode = v and "category" or "bags"
            if inv.modeBtn then inv.modeBtn.text:SetText(v and "依背包" or "分類") end
            if bank.modeBtn then bank.modeBtn.text:SetText(v and "依背包" or "分類") end
            Relayout()
        end))
        y = y + 8
        local s1 = P.Slider(c, "每列格數", 6, 20, 1, function() return M.db.columns end, function(v) M.db.columns = v Relayout() end)
        s1:SetWidth(270)
        Add(s1, 44)
        local s2 = P.Slider(c, "格子大小", 26, 50, 1, function() return M.db.size end, function(v) M.db.size = v Relayout() end)
        s2:SetWidth(270)
        Add(s2, 44)
        local note = P.Text(c, 11, 0.6, 0.6, 0.6)
        note:SetPoint("TOPLEFT", 0, -y - 4)
        note:SetWidth(270)
        note:SetText("改了馬上套用。買銀行格：先在 /plus 暫時關閉整合背包。")
    end
    if cfgWin:IsShown() then cfgWin:Hide() else cfgWin:Show() end
end
