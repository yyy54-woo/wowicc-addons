------------------------------------------------------------
-- 裝備清單＋GearScore（參考 GearScore、Examiner、InspectEquip）
--   人物視窗右邊：一排自己的裝備（圖示、名稱、裝等、沒附魔的會標紅）＋ GS、平均裝等、天賦
--   觀察別人時：觀察視窗右邊同樣一排（對方的裝備）
--   兩邊各有一顆按鈕可以收起／展開
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("gear", "裝備清單／GearScore",
    "人物與觀察視窗旁邊顯示整排裝備、裝等、附魔、GearScore。", {
        defaults = { showChar = true, showInspect = true },
    })

-- 顯示順序（跟正式服一樣：左欄 → 右欄 → 武器）
local SLOTS = {
    { 1, "HEADSLOT", true }, { 2, "NECKSLOT" }, { 3, "SHOULDERSLOT", true }, { 15, "BACKSLOT", true },
    { 5, "CHESTSLOT", true }, { 9, "WRISTSLOT", true }, { 10, "HANDSSLOT", true }, { 6, "WAISTSLOT" },
    { 7, "LEGSSLOT", true }, { 8, "FEETSLOT", true }, { 11, "FINGER0SLOT" }, { 12, "FINGER1SLOT" },
    { 13, "TRINKET0SLOT" }, { 14, "TRINKET1SLOT" }, { 16, "MAINHANDSLOT", true }, { 17, "SECONDARYHANDSLOT", true },
    { 18, "RANGEDSLOT" },
}
local ROW_H = 22

-- 物品連結裡的附魔編號（item:物品:附魔:...）
local function EnchantID(link)
    return tonumber(link:match("item:%d+:(%-?%d+)") or 0) or 0
end

-- 副手是「可以附魔的」才檢查（武器、盾；副手物品不算）
local function NeedsEnchant(slot, link)
    if slot ~= 17 then return true end
    local equipLoc = select(9, GetItemInfo(link))
    return equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND" or equipLoc == "INVTYPE_SHIELD"
        or equipLoc == "INVTYPE_2HWEAPON"
end

-- 寶石：直接讀物品連結（item:物品:附魔:寶石1:寶石2:寶石3:寶石4:...），不是 0 就是有鑲
--   插槽總數與顏色用 GetItemStats（物品本身的插槽）；鐵匠／腰帶扣多開的插槽有鑲才算得到
--   寶石資料還沒載入時先用通用寶石圖示，pending＝true 讓清單過一下再更新
local SOCKET_TEX = "Interface\\ItemSocketingFrame\\UI-EmptySocket"
local SOCKET_ORDER = {
    { "EMPTY_SOCKET_META", "-Meta" }, { "EMPTY_SOCKET_RED", "-Red" }, { "EMPTY_SOCKET_YELLOW", "-Yellow" },
    { "EMPTY_SOCKET_BLUE", "-Blue" }, { "EMPTY_SOCKET_PRISMATIC", "" }, { "EMPTY_SOCKET_NO_COLOR", "" },
}
local function Gems(link)
    local list, pending = {}, false
    local ids = { link:match("item:%d+:%-?%d+:(%-?%d+):(%-?%d+):(%-?%d+):(%-?%d+)") }
    -- 插槽顏色（依 GetItemStats 的數量排出順序）
    local colors = {}
    local stats = GetItemStats and GetItemStats(link)
    if stats then
        for _, s in ipairs(SOCKET_ORDER) do
            for _ = 1, (stats[s[1]] or 0) do colors[#colors + 1] = SOCKET_TEX .. s[2] end
        end
    end
    local n = math.max(#colors, 0)
    for k = 1, 4 do if (tonumber(ids[k]) or 0) ~= 0 and k > n then n = k end end
    for k = 1, math.min(n, 4) do
        if (tonumber(ids[k]) or 0) ~= 0 then
            local _, gemLink = GetItemGem(link, k)
            local icon = gemLink and (GetItemIcon(gemLink) or select(10, GetItemInfo(gemLink)))
            if not icon then pending = true end
            list[#list + 1] = { icon = icon or "Interface\\Icons\\INV_Misc_Gem_Variety_01", link = gemLink }
        else
            list[#list + 1] = { icon = colors[k] or SOCKET_TEX, empty = true }
        end
    end
    return list, pending
end

-- 附魔名稱：把物品說明跟「拿掉附魔」的版本比對，多出來的那一行就是附魔
local scan = CreateFrame("GameTooltip", "DUIPlusGearScan", UIParent, "GameTooltipTemplate")
local function ScanLines(link)
    scan:SetOwner(UIParent, "ANCHOR_NONE")
    scan:ClearLines()
    scan:SetHyperlink(link)
    local out = {}
    for i = 2, scan:NumLines() do
        local fs = _G["DUIPlusGearScanTextLeft" .. i]
        local s = fs and fs:GetText()
        if s and s ~= "" then out[#out + 1] = s end
    end
    scan:Hide()
    return out
end
local enchantCache = {}
local function EnchantText(link)
    local eid = tonumber(link:match("item:%d+:(%-?%d+)") or 0) or 0
    if eid == 0 then return nil end
    local base = link:match("(item:[%-%d:]+)")
    if not base then return nil end
    if enchantCache[base] then return enchantCache[base] end
    local without = base:gsub("^(item:%d+:)%-?%d+", "%10")
    local a, b = ScanLines(base), ScanLines(without)
    local seen = {}
    for _, s in ipairs(b) do seen[s] = (seen[s] or 0) + 1 end
    for _, s in ipairs(a) do
        if seen[s] and seen[s] > 0 then
            seen[s] = seen[s] - 1
        else
            -- 「附魔：xxx」或直接是屬性文字
            local txt = s:gsub("^附魔：", ""):gsub("^Enchanted: ", "")
            enchantCache[base] = txt
            return txt
        end
    end
    return nil
end

local function Spec(inspect)
    local group = GetActiveTalentGroup and GetActiveTalentGroup(inspect) or nil
    local best, bestPts, pts = nil, 0, {}
    for i = 1, (GetNumTalentTabs(inspect) or 3) do
        local name, _, p = GetTalentTabInfo(i, inspect, nil, group)
        pts[#pts + 1] = p or 0
        if (p or 0) > bestPts then best, bestPts = name, p end
    end
    if not best then return nil end
    return best .. "  |cffaaaaaa" .. table.concat(pts, "/") .. "|r"
end

-- 建立一排裝備清單，貼在 host 視窗的右邊
local function MakePanel(host, name, xOff, yOff)
    local f = CreateFrame("Frame", name, host)
    f:SetWidth(300)
    f:SetHeight(84 + #SLOTS * ROW_H)
    f:SetPoint("TOPLEFT", host, "TOPRIGHT", xOff, yOff)
    f:SetFrameStrata(host:GetFrameStrata())
    P.Skin(f)

    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(70)
    P.Skin(head, T.title, { 0, 0, 0, 0 })
    local line = head:CreateTexture(nil, "OVERLAY")
    line:SetTexture(P.FLAT)
    line:SetVertexColor(unpack(T.accent))
    line:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
    line:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT")
    line:SetHeight(2)

    f.gs = P.Text(head, 20, 1, 1, 1, "OUTLINE")
    f.gs:SetPoint("TOPLEFT", 10, -8)
    f.gsLabel = P.Text(head, 11, 0.6, 0.6, 0.6)
    f.gsLabel:SetPoint("BOTTOMLEFT", f.gs, "BOTTOMRIGHT", 6, 3)
    f.gsLabel:SetText("GearScore")
    f.ilvl = P.Text(head, 12, 1, 0.82, 0)
    f.ilvl:SetPoint("TOPRIGHT", -10, -12)
    f.ilvl:SetJustifyH("RIGHT")
    f.spec = P.Text(head, 12, 1, 1, 1)
    f.spec:SetPoint("TOPLEFT", f.gs, "BOTTOMLEFT", 0, -6)
    f.warn = P.Text(head, 11, 1, 0.3, 0.3)
    f.warn:SetPoint("TOPLEFT", f.spec, "BOTTOMLEFT", 0, -3)

    -- 重新載入：寶石、附魔、物品資料晚到時，手動再讀一次（觀察別人時也會重新向伺服器要資料）
    f.reload = P.Button(head, "重新載入", 64, 18, function()
        wipe(enchantCache)
        f.retries = 0
        local unit = f.unit
        if unit and not UnitIsUnit(unit, "player") and CanInspect(unit) then NotifyInspect(unit) end
        f:Update(unit)
        -- 伺服器回傳需要一點時間：0.5 秒後再讀一次
        local t = 0
        f.reload:SetScript("OnUpdate", function(s, el)
            t = t + el
            if t > 0.5 then
                s:SetScript("OnUpdate", nil)
                f:Update(f.unit)
            end
        end)
    end)
    f.reload:SetPoint("TOPRIGHT", -8, -32)
    f.reload.tip = "寶石、附魔或物品沒顯示時按一下，重新讀取裝備資料"

    f.rows = {}
    for i, s in ipairs(SLOTS) do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(ROW_H - 2)
        r:SetPoint("TOPLEFT", 6, -(78 + (i - 1) * ROW_H))
        r:SetPoint("RIGHT", -6, 0)
        r.slot, r.slotName, r.enchantable = s[1], _G[s[2]] or s[2], s[3]
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetTexture(P.FLAT)
        r.bg:SetVertexColor(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetWidth(ROW_H - 4)
        r.icon:SetHeight(ROW_H - 4)
        r.icon:SetPoint("LEFT", 0, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.ilvl = P.Text(r, 12, 1, 0.82, 0)
        r.ilvl:SetPoint("RIGHT", -2, 0)
        r.ilvl:SetJustifyH("RIGHT")
        r.ilvl:SetWidth(30)
        -- 寶石（名稱和裝等中間）
        r.gemBox = CreateFrame("Frame", nil, r)
        r.gemBox:SetPoint("RIGHT", r.ilvl, "LEFT", -3, 0)
        r.gemBox:SetHeight(14)
        r.gemBox:SetWidth(1)
        r.gems = {}
        for g = 1, 4 do
            local gb = CreateFrame("Button", nil, r.gemBox)
            gb:SetWidth(14)
            gb:SetHeight(14)
            gb:SetPoint("LEFT", (g - 1) * 15, 0)
            gb.tex = gb:CreateTexture(nil, "ARTWORK")
            gb.tex:SetAllPoints()
            gb:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if self.link then
                    GameTooltip:SetHyperlink(self.link)
                else
                    GameTooltip:SetText("空的插槽", 1, 0.3, 0.3)
                end
                GameTooltip:Show()
            end)
            gb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            gb:Hide()
            r.gems[g] = gb
        end
        r.name = P.Text(r, 12)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetPoint("RIGHT", r.gemBox, "LEFT", -3, 0)
        r.ench = r:CreateTexture(nil, "OVERLAY")
        r.ench:SetTexture(P.FLAT)
        r.ench:SetVertexColor(1, 0.2, 0.2, 0.9)
        r.ench:SetWidth(3)
        r.ench:SetPoint("TOPRIGHT", r.icon, "TOPLEFT", -1, 0)
        r.ench:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMLEFT", -1, 0)
        r:SetHighlightTexture(P.FLAT)
        r:GetHighlightTexture():SetVertexColor(T.accent[1], T.accent[2], T.accent[3], 0.15)
        r:SetScript("OnEnter", function(self)
            if not f.unit then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GetInventoryItemLink(f.unit, self.slot) then
                GameTooltip:SetInventoryItem(f.unit, self.slot)
            else
                GameTooltip:SetText(self.slotName)
            end
            if self.noEnchant then GameTooltip:AddLine("沒有附魔", 1, 0.3, 0.3) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- Shift＋點＝把物品連結貼到聊天框
        r:SetScript("OnClick", function(self)
            local link = f.unit and GetInventoryItemLink(f.unit, self.slot)
            if link and IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(link) end
        end)
        f.rows[i] = r
    end

    -- 更新：讀這個單位的裝備（觀察別人時資料可能晚到，缺的過一下再算一次）
    function f:Update(unit)
        self.unit = unit
        if not unit or not UnitExists(unit) then return end
        local missingEnchant, missingGem = 0, 0
        local missingGemInfo = false
        for _, r in ipairs(self.rows) do
            local link = GetInventoryItemLink(unit, r.slot)
            r.noEnchant = nil
            if link then
                local itemName, _, quality, ilvl = GetItemInfo(link)
                r.icon:SetTexture(GetInventoryItemTexture(unit, r.slot) or select(10, GetItemInfo(link)))
                r.icon:SetVertexColor(1, 1, 1)
                if itemName then
                    local c = ITEM_QUALITY_COLORS[quality or 1]
                    r.name:SetText(itemName)
                    r.name:SetTextColor(c.r, c.g, c.b)
                    r.ilvl:SetText(ilvl or "")
                else
                    r.name:SetText("|cff888888讀取中…|r")
                    r.ilvl:SetText("")
                end
                if r.enchantable and EnchantID(link) == 0 and NeedsEnchant(r.slot, link) then
                    r.noEnchant = true
                    missingEnchant = missingEnchant + 1
                end

                -- 寶石
                local gems, gemPending = Gems(link)
                if gemPending then missingGemInfo = true end
                for g, gb in ipairs(r.gems) do
                    local e = gems[g]
                    if e then
                        gb.tex:SetTexture(e.icon)
                        if e.empty then gb.tex:SetTexCoord(0, 1, 0, 1) else gb.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
                        gb.link = e.link
                        gb:Show()
                        if e.empty then missingGem = missingGem + 1 end
                    else
                        gb:Hide()
                    end
                end
                r.gemBox:SetWidth(math.max(1, math.min(#gems, 4) * 15))
            else
                for _, gb in ipairs(r.gems) do gb:Hide() end
                r.gemBox:SetWidth(1)
                r.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
                r.icon:SetVertexColor(0.5, 0.5, 0.5)
                r.name:SetText("|cff666666" .. r.slotName .. "|r")
                r.ilvl:SetText("")
            end
            if r.noEnchant then r.ench:Show() else r.ench:Hide() end
        end
        local gs, avg, missing = P.GearScore(unit)
        self.gs:SetText(gs)
        self.gs:SetTextColor(P.GSColor(gs))
        self.ilvl:SetText("平均裝等 " .. avg)
        local isMe = UnitIsUnit(unit, "player")
        local spec = Spec(not isMe)
        local _, cls = UnitClass(unit)
        local cc = cls and RAID_CLASS_COLORS[cls]
        self.spec:SetText((spec or "|cff888888（天賦讀取中）|r"))
        if cc then self.spec:SetTextColor(cc.r, cc.g, cc.b) end
        local warn = {}
        if missingEnchant > 0 then warn[#warn + 1] = "沒有附魔：" .. missingEnchant .. " 件" end
        if missingGem > 0 then warn[#warn + 1] = "空插槽：" .. missingGem .. " 個" end
        self.warn:SetText(table.concat(warn, "　"))
        -- 物品還沒快取：過一下再更新
        if (missing > 0 or missingGemInfo) and (self.retries or 0) < 10 then
            self.retries = (self.retries or 0) + 1
            local me = self
            local t = 0
            self:SetScript("OnUpdate", function(s, el)
                t = t + el
                if t > 1 then
                    s:SetScript("OnUpdate", nil)
                    me:Update(me.unit)
                end
            end)
        else
            self.retries = 0
        end
    end
    return f
end

-- 收起／展開按鈕（貼在視窗右上）
local function MakeToggle(host, panel, key)
    local b = P.Button(host, "", 64, 18, function(self)
        M.db[key] = not M.db[key]
        if M.db[key] then panel:Show() else panel:Hide() end
        self:Sync()
    end)
    function b:Sync()
        self.text:SetText(M.db[key] and "收起裝備" or "展開裝備")
        self:SetActive(M.db[key])
    end
    b.tip = "顯示／收起旁邊的裝備清單（GearScore、裝等、附魔）"
    b:Sync()
    return b
end

------------------------------------------------------------
-- 人物視窗
------------------------------------------------------------
local charPanel, charToggle
local function SetupCharacter()
    if charPanel then return end
    charPanel = MakePanel(CharacterFrame, "DUIPlusCharGear", -32, -13)
    charToggle = MakeToggle(CharacterFrame, charPanel, "showChar")
    charToggle:SetPoint("TOPRIGHT", CharacterFrame, "TOPRIGHT", -60, -16)
    charToggle:SetFrameLevel(CharacterFrame:GetFrameLevel() + 10)
    PaperDollFrame:HookScript("OnShow", function()
        if not P.IsEnabled("gear") then charPanel:Hide() charToggle:Hide() return end
        charToggle:Show()
        if M.db.showChar then charPanel:Show() else charPanel:Hide() end
        charPanel:Update("player")
    end)
    PaperDollFrame:HookScript("OnHide", function() charPanel:Hide() charToggle:Hide() end)
    charPanel:Hide()
    charToggle:Hide()
end

------------------------------------------------------------
-- 觀察視窗（Blizzard_InspectUI 是用到時才載入）
------------------------------------------------------------
local inspPanel, inspToggle
local function SetupInspect()
    if inspPanel or not InspectFrame then return end
    inspPanel = MakePanel(InspectFrame, "DUIPlusInspectGear", -32, -13)
    inspToggle = MakeToggle(InspectFrame, inspPanel, "showInspect")
    inspToggle:SetPoint("TOPRIGHT", InspectFrame, "TOPRIGHT", -60, -16)
    inspToggle:SetFrameLevel(InspectFrame:GetFrameLevel() + 10)
    local function Refresh()
        if not P.IsEnabled("gear") then inspPanel:Hide() inspToggle:Hide() return end
        inspToggle:Show()
        if M.db.showInspect then inspPanel:Show() else inspPanel:Hide() end
        inspPanel:Update(InspectFrame.unit)
    end
    InspectFrame:HookScript("OnShow", Refresh)
    InspectFrame:HookScript("OnHide", function() inspPanel:Hide() inspToggle:Hide() end)
    inspPanel.Refresh = Refresh
    inspPanel:Hide()
    inspToggle:Hide()
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_InspectUI" then SetupInspect() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or (event == "UNIT_INVENTORY_CHANGED" and arg1 == "player") then
        if charPanel and charPanel:IsShown() then charPanel:Update("player") end
    elseif event == "INSPECT_TALENT_READY" or event == "UNIT_INVENTORY_CHANGED" then
        if inspPanel and inspPanel:IsShown() and InspectFrame.unit then inspPanel:Update(InspectFrame.unit) end
    elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if charPanel and charPanel:IsShown() then charPanel:Update("player") end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if charPanel and charPanel:IsShown() then charPanel:Update("player") end
        if inspPanel and inspPanel:IsShown() and InspectFrame.unit then inspPanel:Update(InspectFrame.unit) end
    end
end)

function M:Enable()
    SetupCharacter()
    if IsAddOnLoaded("Blizzard_InspectUI") then SetupInspect() end
    for _, e in ipairs({ "ADDON_LOADED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "INSPECT_TALENT_READY",
        "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do
        ev:RegisterEvent(e)
    end
    pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED")
    if not self.mm then
        self.mm = P.MinimapButton("gear", "Interface\\Icons\\INV_Chest_Plate16", "裝備清單／GearScore",
            { "左鍵：打開人物視窗（旁邊就是裝備清單）" },
            function() ToggleCharacter("PaperDollFrame") end, 15)
    end
end

function M:Disable()
    ev:UnregisterAllEvents()
    ev:RegisterEvent("ADDON_LOADED")
    if charPanel then charPanel:Hide() charToggle:Hide() end
    if inspPanel then inspPanel:Hide() inspToggle:Hide() end
end

function M:OpenButton() ToggleCharacter("PaperDollFrame") end

------------------------------------------------------------
-- 物品來源：滑鼠指著裝備時，說明最底下加上「哪個副本、哪個首領（10/25/英雄）」或「哪種徽章、幾個」
--   資料來自 AtlasLoot（第一次用到時載入巫妖王、燃燒的遠征、經典、節慶資料並建索引）
------------------------------------------------------------
local srcIndex
local SIZE = { [""] = "", ["25Man"] = "25人", ["HEROIC"] = "英雄", ["25ManHEROIC"] = "25人英雄" }
local SUFFIXES = { "25ManHEROIC", "25Man", "HEROIC" }

local function Clean(s)
    s = tostring(s or "")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return s
end

local function FixCost(text)
    if AtlasLoot_FixText then
        local ok, r = pcall(AtlasLoot_FixText, text)
        if ok and r then return r end
    end
    return (text:gsub("#%w+#", ""))
end

local function BuildSourceIndex()
    srcIndex = {}
    if not IsAddOnLoaded("AtlasLoot") then
        if not select(4, GetAddOnInfo("AtlasLoot")) then return end
        pcall(LoadAddOn, "AtlasLoot")
    end
    for _, n in ipairs({ "AtlasLoot_WrathoftheLichKing", "AtlasLoot_BurningCrusade", "AtlasLoot_OriginalWoW", "AtlasLoot_WorldEvents" }) do
        if not IsAddOnLoaded(n) then pcall(LoadAddOn, n) end
    end
    if type(AtlasLoot_Data) ~= "table" then return end
    -- 掉落表 → 副本名稱（從 AtlasLoot 的副本首領排列 + Atlas 的地圖名稱）
    local inst = {}
    for _, lay in ipairs({ AtlasLootNewBossButtons, AtlasLootBossButtons }) do
        if type(lay) == "table" then
            for mapKey, list in pairs(lay) do
                local m = AtlasMaps and AtlasMaps[mapKey]
                local zone = m and m.ZoneName
                if type(zone) == "table" then zone = zone[1] end
                if zone and type(list) == "table" then
                    zone = Clean(zone)
                    for _, t in ipairs(list) do
                        if type(t) == "string" and t ~= "" and not inst[t] then inst[t] = zone end
                    end
                end
            end
        end
    end
    for tname, tbl in pairs(AtlasLoot_Data) do
        if type(tbl) == "table" then
            local base, suffix = tname, ""
            for _, sfx in ipairs(SUFFIXES) do
                if #tname > #sfx and tname:sub(-#sfx) == sfx then
                    base, suffix = tname:sub(1, -#sfx - 1), sfx
                    break
                end
            end
            local zone = inst[base] or inst[tname]
            local tn = AtlasLoot_TableNames and (AtlasLoot_TableNames[tname] or AtlasLoot_TableNames[base])
            local who = Clean(tn and tn[1] or tname)
            local size = SIZE[suffix] or ""
            if suffix == "" and AtlasLoot_Data[base .. "25Man"] then size = "10人" end
            if suffix == "HEROIC" and AtlasLoot_Data[base .. "25ManHEROIC"] then size = "10人英雄" end
            local label = (zone and (zone .. " - ") or "") .. who .. (size ~= "" and ("（" .. size .. "）") or "")
            for _, e in ipairs(tbl) do
                if type(e) == "table" and type(e[2]) == "number" and e[2] > 0 then
                    local cost = type(e[6]) == "string" and e[6]:find("#") and e[6]
                    -- 只收「副本首領掉落」和「要花徽章／點數買的」，不收套裝清單之類的整理表
                    if zone or cost then
                        local text = cost and (who .. "：" .. FixCost(cost)) or label
                        local list = srcIndex[e[2]]
                        if not list then
                            list = {}
                            srcIndex[e[2]] = list
                        end
                        local dup = false
                        for _, x in ipairs(list) do if x == text then dup = true break end end
                        if not dup and #list < 4 then list[#list + 1] = text end
                    end
                end
            end
        end
    end
end

-- 物品等級：3.3.5 原生提示沒有，裝備才顯示（包包、箭袋、彈藥、消耗品不顯示）
--   不綁「裝備清單」模組開關：關掉裝備清單，提示一樣有裝等
local function AddItemLevel(tt)
    if M.db and M.db.showTooltipIlvl == false then return end
    local _, link = tt:GetItem()
    if not link then return end
    local _, _, _, ilvl, _, _, _, _, equipLoc = GetItemInfo(link)
    if not ilvl or ilvl <= 1 or not equipLoc or equipLoc == "" or equipLoc == "INVTYPE_BAG"
        or equipLoc == "INVTYPE_AMMO" or equipLoc == "INVTYPE_QUIVER" then return end
    tt:AddLine("物品等級 " .. ilvl, 1, 0.82, 0)
    tt:Show()
end

local function AddSource(tt)
    if not P.IsEnabled("gear") or M.db.showSource == false then return end
    local _, link = tt:GetItem()
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then return end
    if not srcIndex then BuildSourceIndex() end
    local list = srcIndex and srcIndex[id]
    local ench = EnchantText(link)
    if not list and not ench then return end
    tt:AddLine(" ")
    -- 附魔獨立一段，放在來源上面
    if ench then
        tt:AddLine("附魔：", 1, 0.82, 0)
        tt:AddLine("  " .. ench, 0.3, 1, 0.3, true)
    end
    if list then
        if ench then tt:AddLine(" ") end
        tt:AddLine("來源：", 1, 0.82, 0)
        for _, s in ipairs(list) do tt:AddLine("  " .. s, 0.55, 0.8, 1, true) end
    end
    tt:Show()
end
for _, name in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "ShoppingTooltip3" }) do
    local tt = _G[name]
    if tt then
        tt:HookScript("OnTooltipSetItem", AddItemLevel)
        tt:HookScript("OnTooltipSetItem", AddSource)
    end
end

------------------------------------------------------------
-- 耐久度：人物視窗每個裝備圖示的下方顯示百分比（綠＞50%、黃 25～50%、紅＜25%、壞掉＝0% 紅字）
--   沒有耐久度的裝備（項鍊、戒指、飾品、披風…）不顯示
------------------------------------------------------------
do
local DUR_SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands", "Waist", "Legs", "Feet",
    "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }
local texts = {}
local function DurText(name)
    if texts[name] then return texts[name] end
    local btn = _G["Character" .. name .. "Slot"]
    if not btn then return end
    local fs = btn:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    fs:SetPoint("BOTTOM", btn, "BOTTOM", 0, 2)
    texts[name] = fs
    return fs
end
local function UpdateDurability()
    for _, name in ipairs(DUR_SLOTS) do
        local fs = DurText(name)
        if fs then
            local id = GetInventorySlotInfo(name .. "Slot")
            local cur, max = GetInventoryItemDurability(id)
            if cur and max and max > 0 then
                local pct = cur / max
                if pct > 0.5 then fs:SetTextColor(0.3, 1, 0.3)
                elseif pct > 0.25 then fs:SetTextColor(1, 0.85, 0.1)
                else fs:SetTextColor(1, 0.2, 0.2) end
                fs:SetText(math.floor(pct * 100 + 0.5) .. "%")
                fs:Show()
            else
                fs:Hide()
            end
        end
    end
end
M.UpdateDurability = UpdateDurability
local dev = CreateFrame("Frame")
dev:RegisterEvent("PLAYER_ENTERING_WORLD")
dev:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
dev:RegisterEvent("UNIT_INVENTORY_CHANGED")
dev:RegisterEvent("MERCHANT_CLOSED")
dev:SetScript("OnEvent", function(self, event, unit)
    if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
    if PaperDollFrame and PaperDollFrame:IsShown() then UpdateDurability() else self.dirty = true end
end)
if PaperDollFrame then
    PaperDollFrame:HookScript("OnShow", function() UpdateDurability() end)
end
end -- 耐久度結束
