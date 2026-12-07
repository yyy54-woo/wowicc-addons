------------------------------------------------------------
-- 滑鼠提示加強（從 DragonUI 的 tooltip 模組拆出來，不需要 DragonUI）
--   外觀：外框依職業／敵友變色、玩家名字職業色、「目標：某某」、血條變細＋職業色、提示跟著滑鼠
--   資訊：指到玩家時顯示天賦、GearScore（GearScoreLite 公式）、平均裝等、公會階級
--     其他玩家的天賦／裝備要「觀察」才拿得到 → 指到時自動觀察（觀察距離內），結果記 5 分鐘
--   有開 ElvUI 的滑鼠提示時：外觀部分交給 ElvUI（不重複改），資訊部分照常
------------------------------------------------------------
local P = DUIPlus

local M = P.RegisterModule("tooltip", "滑鼠提示",
    "職業色外框／名字、目標的目標、血條；指到玩家顯示天賦、GearScore、平均裝等、公會階級。/ptip", {
        defaults = {
            border = true, name = true, tot = true, health = true, cursor = false,
            spec = true, gs = true, ilvl = true, guildRank = true,
        },
    })

local function On() return M.db and P.IsEnabled("tooltip") end

-- ElvUI 的滑鼠提示有開：外觀交給它
local function ElvTooltip()
    local E = ElvUI and ElvUI[1]
    return E and E.private and E.private.tooltip and E.private.tooltip.enable ~= false
end
local function Style(key) return On() and M.db[key] and not ElvTooltip() end

local function ClassColor(unit)
    if not UnitIsPlayer(unit) then return nil end
    local _, cls = UnitClass(unit)
    local c = cls and RAID_CLASS_COLORS[cls]
    return c
end

------------------------------------------------------------
-- 外觀
------------------------------------------------------------
local function BorderColor(unit)
    local c = ClassColor(unit)
    if c then return c.r, c.g, c.b end
    if UnitIsTapped(unit) and not UnitIsTappedByPlayer(unit) then return 0.6, 0.6, 0.6 end
    local r = UnitReaction(unit, "player")
    if not r then return 0.6, 0.6, 0.6 end
    if r >= 5 then return 0.2, 0.8, 0.2 end
    if r == 4 then return 1, 1, 0 end
    return 1, 0.2, 0.2
end

-- 血條：變細、放進提示框底部、職業色（遊戲每次更新數值都會改回綠色，所以記住顏色再蓋回去）
local BAR_H, BAR_PAD = 6, 8
local barColor, barStyled
local function StyleBar()
    if barStyled then return end
    local bar = GameTooltipStatusBar
    if not bar then return end
    barStyled = true
    bar:SetHeight(BAR_H)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", GameTooltip, "BOTTOMLEFT", 9, BAR_PAD)
    bar:SetPoint("BOTTOMRIGHT", GameTooltip, "BOTTOMRIGHT", -9, BAR_PAD)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bg:SetVertexColor(0.15, 0.15, 0.15, 0.8)
end

-- 遊戲排版完才能加高（下一個畫面再加），血條才會在框裡面
local function RoomForBar(tt)
    if tt.plusBarPending or not GameTooltipStatusBar:IsShown() then return end
    tt.plusBarPending = true
    local orig = tt:GetScript("OnUpdate")
    tt:SetScript("OnUpdate", function(self, ...)
        self:SetScript("OnUpdate", orig)
        self.plusBarPending = nil
        local extra = ((self:NumLines() or 0) <= 1) and 4 or 0
        self:SetHeight(self:GetHeight() + BAR_H + BAR_PAD - 5 + extra)
        if orig then orig(self, ...) end
    end)
end

local function AddTargetLine(tt, unit)
    local tu = unit .. "target"
    if unit == "player" or not UnitExists(tu) then return end
    local name = UnitName(tu)
    if not name then return end
    local c = ClassColor(tu)
    local hex = c and format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or "|cffffffff"
    if UnitIsUnit(tu, "player") then name, hex = "你", "|cffff4040" end
    tt:AddLine("目標：" .. hex .. name .. "|r", 0.7, 0.7, 0.7)
end

------------------------------------------------------------
-- 資訊：天賦、GearScore、平均裝等、公會階級
------------------------------------------------------------
local SLOT_WEIGHT = {
    INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2.000, INVTYPE_WEAPONMAINHAND = 1.0,
    INVTYPE_WEAPONOFFHAND = 1.0, INVTYPE_RANGED = 0.3164, INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164,
    INVTYPE_SHIELD = 1.0, INVTYPE_WEAPON = 1.0, INVTYPE_HOLDABLE = 1.0, INVTYPE_HEAD = 1.0, INVTYPE_NECK = 0.5625,
    INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1.0, INVTYPE_ROBE = 1.0, INVTYPE_WAIST = 0.75, INVTYPE_LEGS = 1.0,
    INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75, INVTYPE_FINGER = 0.5625,
    INVTYPE_CLOAK = 0.5625, INVTYPE_BODY = 0,
}
local FORM_A = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73, 1.0 } }        -- 裝等 > 120
local FORM_B = { [4] = { 26, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8, 2.0 }, [1] = { 0, 2.25 } } -- 裝等 <= 120

-- 單件分數；物品還沒快取時回傳 nil
local function ItemScore(link)
    local _, _, rarity, ilvl, _, _, _, _, equipLoc = GetItemInfo(link)
    if not rarity then return nil end
    local slotMod = SLOT_WEIGHT[equipLoc]
    if not slotMod then return 0, ilvl end
    local q = 1
    if rarity == 5 then
        q, rarity = 1.3, 4
    elseif rarity == 0 or rarity == 1 then
        q, rarity = 0.005, 2
    elseif rarity == 7 then
        rarity, ilvl = 3, 187.05
    end
    local f = ((ilvl > 120) and FORM_A or FORM_B)[rarity]
    if not f then return 0, ilvl end
    local s = math.floor(((ilvl - f[1]) / f[2]) * slotMod * 1.8618 * q)
    if s < 0 then s = 0 end
    if ilvl == 187.05 then ilvl = 0 end
    return s, ilvl
end

-- GS、平均裝等、還沒讀到的件數、讀到的件數
local function GearScore(unit)
    local _, cls = UnitClass(unit)
    local total, count, lvl, missing = 0, 0, 0, 0
    local titan = 1
    local main, off = GetInventoryItemLink(unit, 16), GetInventoryItemLink(unit, 17)
    if main and off then
        local l1 = select(9, GetItemInfo(main))
        local l2 = select(9, GetItemInfo(off))
        if l1 == "INVTYPE_2HWEAPON" or l2 == "INVTYPE_2HWEAPON" then titan = 0.5 end  -- 泰坦之握
    end
    for slot = 1, 18 do
        if slot ~= 4 then  -- 襯衣不算
            local link = GetInventoryItemLink(unit, slot)
            if link then
                local s, il = ItemScore(link)
                if not s then
                    missing = missing + 1
                else
                    if cls == "HUNTER" then
                        if slot == 16 or slot == 17 then s = s * 0.3164 elseif slot == 18 then s = s * 5.3224 end
                    end
                    if slot == 16 or slot == 17 then s = s * titan end
                    total = total + s
                    count = count + 1
                    lvl = lvl + (il or 0)
                end
            end
        end
    end
    return math.floor(total), (count > 0) and math.floor(lvl / count) or 0, missing, count
end

local function GSColor(gs)
    if gs >= 6000 then return "|cffff8000" end
    if gs >= 5000 then return "|cffa335ee" end
    if gs >= 4000 then return "|cff0070dd" end
    if gs >= 3000 then return "|cff1eff00" end
    return "|cffffffff"
end

-- 主天賦名稱（三系點數）
local function Spec(inspect)
    local group = GetActiveTalentGroup and GetActiveTalentGroup(inspect) or nil
    local best, bestPts, pts = nil, 0, {}
    for i = 1, (GetNumTalentTabs(inspect) or 3) do
        local name, _, p = GetTalentTabInfo(i, inspect, nil, group)
        pts[#pts + 1] = p or 0
        if (p or 0) > bestPts then best, bestPts = name, p end
    end
    if not best then return nil end
    return best .. " |cffaaaaaa(" .. table.concat(pts, "/") .. ")|r"
end

local cache = {}       -- [GUID] = { spec, gs, ilvl, t }
local pending          -- { guid, unit, t, tries }
local lastNotify = 0

local function AddGuildRank(tt, unit)
    local gname, rank = GetGuildInfo(unit)
    if not gname or not rank then return end
    for i = 2, tt:NumLines() do
        local fs = _G["GameTooltipTextLeft" .. i]
        local text = fs and fs:GetText()
        if text and text:find(gname, 1, true) then
            if not text:find(rank, 1, true) then fs:SetText(text .. " |cffaaaaaa- " .. rank .. "|r") end
            return
        end
    end
    tt:AddLine("<" .. gname .. "> |cffaaaaaa" .. rank .. "|r", 0.25, 1, 0.25)
end

local function RequestInspect(unit, guid)
    if InspectFrame and InspectFrame:IsShown() then return "busy" end
    if not CanInspect(unit) then return "no" end
    if not CheckInteractDistance(unit, 1) then return "far" end
    if GetTime() - lastNotify < 1.2 then return "wait" end
    lastNotify = GetTime()
    pending = { guid = guid, unit = unit, t = GetTime(), tries = 0 }
    NotifyInspect(unit)
    return "sent"
end

local function WantInspect() return M.db.spec or M.db.gs or M.db.ilvl end

local function AddInfo(tt, data, status)
    if not WantInspect() then return end
    if not data then
        local msg = (status == "no") and "無法觀察（敵對陣營或不能觀察）"
            or (status == "far") and "靠近一點才讀得到天賦／裝備" or "讀取天賦／裝備中…"
        tt:AddLine(msg, 0.5, 0.5, 0.5)
        return
    end
    if M.db.spec and data.spec then tt:AddDoubleLine("天賦", data.spec, 1, 0.82, 0, 1, 1, 1) end
    if (M.db.gs or M.db.ilvl) and data.gs and data.gs > 0 then
        local right = ""
        if M.db.gs then right = GSColor(data.gs) .. data.gs .. "|r" end
        if M.db.ilvl and data.ilvl and data.ilvl > 0 then
            right = right .. (right ~= "" and "  " or "") .. "|cffaaaaaa裝等 " .. data.ilvl .. "|r"
        end
        tt:AddDoubleLine(M.db.gs and "GearScore" or "平均裝等", right, 1, 0.82, 0, 1, 1, 1)
    end
end

-- 觀察資料回來：算天賦和 GS，存起來；提示還在顯示這個人就重新整理
local function Finish()
    local p = pending
    if not p or UnitGUID(p.unit) ~= p.guid then pending = nil return end
    local gs, il, missing, count = GearScore(p.unit)
    -- 裝備資料常常比天賦晚到：缺的話等一下再算（最多 4 次）
    if (missing > 0 or count == 0) and p.tries < 4 then
        p.tries = p.tries + 1
        p.retryAt = GetTime() + 0.5
        return
    end
    cache[p.guid] = { spec = Spec(true), gs = gs, ilvl = il, t = GetTime() }
    pending = nil
    local _, u = GameTooltip:GetUnit()
    if u and UnitGUID(u) == p.guid and GameTooltip:IsShown() then GameTooltip:SetUnit(u) end
end

------------------------------------------------------------
-- 掛到 GameTooltip（只掛一次，關掉時各段自己檢查）
------------------------------------------------------------
local hooked
local function Hook()
    if hooked then return end
    hooked = true

    hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tt, parent)
        if tt == GameTooltip and Style("cursor") then tt:SetOwner(parent, "ANCHOR_CURSOR") end
    end)

    GameTooltip:HookScript("OnTooltipSetUnit", function(self)
        if not On() then return end
        local _, unit = self:GetUnit()
        if not unit or not UnitExists(unit) then return end
        local isPlayer = UnitIsPlayer(unit)

        if Style("border") then self:SetBackdropBorderColor(BorderColor(unit)) end
        if Style("tot") then AddTargetLine(self, unit) end

        if isPlayer then
            if M.db.guildRank then AddGuildRank(self, unit) end
            -- ElvUI 按住 Shift 時自己會顯示天賦／裝等，不重複
            if not (ElvTooltip() and IsShiftKeyDown()) and WantInspect() then
                local data, status
                if UnitIsUnit(unit, "player") then
                    local gs, il = GearScore("player")
                    data = { spec = Spec(false), gs = gs, ilvl = il }
                else
                    local guid = UnitGUID(unit)
                    data = cache[guid]
                    if not data or GetTime() - data.t > 300 then
                        status = RequestInspect(unit, guid)
                        if data then status = nil end  -- 舊資料先顯示，同時更新
                    end
                end
                AddInfo(self, data, status)
            end
        end

        barColor = nil
        if Style("health") then
            StyleBar()
            local c = ClassColor(unit)
            barColor = c and { c.r, c.g, c.b } or { 0.2, 0.8, 0.2 }
            GameTooltipStatusBar:SetStatusBarColor(barColor[1], barColor[2], barColor[3])
        end
        self:Show()   -- 加了行要重排
        -- Show() 會把文字顏色重設，名字顏色放在後面
        if Style("name") and isPlayer then
            local c = ClassColor(unit)
            if c then GameTooltipTextLeft1:SetTextColor(c.r, c.g, c.b) end
        end
        if Style("health") then RoomForBar(self) end
    end)

    GameTooltipStatusBar:HookScript("OnValueChanged", function(self)
        if barColor and Style("health") then self:SetStatusBarColor(barColor[1], barColor[2], barColor[3]) end
    end)

    GameTooltip:HookScript("OnTooltipCleared", function(self)
        barColor = nil
        if Style("border") then self:SetBackdropBorderColor(1, 1, 1) end
    end)

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("INSPECT_TALENT_READY")
    ev:SetScript("OnEvent", function()
        if pending then pending.ready = true Finish() end
    end)
    local acc = 0
    ev:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.25 then return end
        acc = 0
        if pending then
            if pending.ready and pending.retryAt and GetTime() >= pending.retryAt then
                pending.retryAt = nil
                Finish()
            elseif GetTime() - pending.t > 4 then
                pending = nil  -- 觀察沒回應（太遠、對方下線…）
            end
            return
        end
        -- 還在讀取中的提示：太遠或節流沒送出的，重新試
        if On() and WantInspect() and GameTooltip:IsShown() then
            local _, u = GameTooltip:GetUnit()
            if u and UnitIsPlayer(u) and not UnitIsUnit(u, "player") then
                local g = UnitGUID(u)
                if g and not cache[g] then RequestInspect(u, g) end
            end
        end
    end)
end

function M:Enable() Hook() end
function M:Disable()
    barColor = nil
    if GameTooltip:IsShown() then GameTooltip:Hide() end
end

------------------------------------------------------------
-- 設定視窗（/ptip、插件總覽的「設定」）
------------------------------------------------------------
local win
function M:OpenSettings()
    if not win then
        win = P.Window("DUIPlusTooltip", "滑鼠提示", 360, 400)
        local c = win.content
        local y = 0
        win.checks = {}
        local function Chk(label, key)
            local get, set
            if key then
                get = function() return M.db[key] end
                set = function(v) M.db[key] = v end
            else
                get = function() return P.IsEnabled("tooltip") end
                set = function(v) P.SetEnabled("tooltip", v) end
            end
            local cb = P.Check(c, label, get, set)
            cb:SetPoint("TOPLEFT", 0, -y)
            y = y + 24
            win.checks[#win.checks + 1] = cb
        end
        local function Head(text)
            local t = P.Text(c, 12, 1, 0.82, 0)
            t:SetPoint("TOPLEFT", 0, -y - 4)
            t:SetText(text)
            y = y + 22
        end
        Chk("啟用")
        Head("外觀")
        Chk("外框依職業／敵友變色", "border")
        Chk("玩家名字用職業色", "name")
        Chk("顯示「目標：某某」", "tot")
        Chk("血條變細、用職業色", "health")
        Chk("提示跟著滑鼠", "cursor")
        Head("指到玩家時顯示")
        Chk("天賦（例如：暗影 13/0/58）", "spec")
        Chk("GearScore（依分數變色）", "gs")
        Chk("平均裝等", "ilvl")
        Chk("公會階級", "guildRank")
        win.info = P.Text(c, 11, 0.6, 0.6, 0.6)
        win.info:SetPoint("TOPLEFT", 0, -y - 4)
        win.info:SetWidth(320)
        win.info:SetJustifyH("LEFT")
        win.OnShowHook = function()
            for _, cb in ipairs(win.checks) do cb:Refresh() end
            win.info:SetText("其他玩家的天賦／裝備要在觀察距離內（約 28 碼）才讀得到，結果記 5 分鐘；敵對陣營看不到。"
                .. (ElvTooltip() and "\n|cffffd100目前有開 ElvUI 的滑鼠提示：外觀那幾項交給 ElvUI，這裡只加資訊。|r" or ""))
        end
    end
    if win:IsShown() then win:Hide() else win:Show() end
end
function M:OpenButton() self:OpenSettings() end

SLASH_DUIPLUSTOOLTIP1 = "/ptip"
SlashCmdList.DUIPLUSTOOLTIP = function(msg)
    if (msg or ""):lower() == "toggle" then
        P.SetEnabled("tooltip", not P.IsEnabled("tooltip"))
        P.Print("滑鼠提示：" .. (P.IsEnabled("tooltip") and "開" or "關"))
        return
    end
    M:OpenSettings()
end
