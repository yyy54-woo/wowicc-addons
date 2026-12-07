------------------------------------------------------------
-- Plus 核心：Plus 系列插件（Plus_Gear、Plus_RaidFrames…）共用的外觀、小地圖按鈕、模組開關、設定存檔
--   不需要 DragonUI；有裝 DragonUI 的話會用它的職業圖示
--   外觀：深色平面＋藍色強調（#1784d1）
--   每個模組都有自己的小地圖按鈕（可隱藏）和開關；統一在「插件總覽」（Plus_Hub，/plus）管理
--   模組寫在各自的插件裡（P.RegisterModule）；那個插件載入完（ADDON_LOADED）就初始化它的模組
------------------------------------------------------------
local ADDON, P = ...
DUIPlus = P

P.modules = {}
P.order = {}

-- 主題顏色（深色平面＋藍色強調）
local T = {
    bg = { 0.06, 0.06, 0.08, 0.96 },
    border = { 0.20, 0.20, 0.22, 1 },
    title = { 0.08, 0.08, 0.10, 1 },
    tab = { 0.12, 0.12, 0.14, 1 },
    hover = { 0.20, 0.20, 0.24, 1 },
    accent = { 0.09, 0.52, 0.82, 1 },
    content = { 0.09, 0.09, 0.11, 1 },
    dim = { 0.55, 0.55, 0.55, 1 },
}
P.T = T
P.TEX = "Interface\\AddOns\\DragonUI\\"   -- DragonUI 的素材資料夾（只在有裝 DragonUI 時用）
P.FLAT = "Interface\\ChatFrame\\ChatFrameBackground"

function P.HasDragonUI()
    return IsAddOnLoaded and IsAddOnLoaded("DragonUI") and true or false
end

-- 職業圖示：有 DragonUI 用它的圓形圖示；沒有就用遊戲內建的（要裁切）
--   回傳 材質, 左, 右, 上, 下
function P.ClassIcon(cls)
    if not cls then return end
    if P.HasDragonUI() then return P.TEX .. "Textures\\ClassIcons\\" .. cls, 0, 1, 0, 1 end
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
    if not c then return end
    return "Interface\\WorldStateFrame\\Icons-Classes", c[1], c[2], c[3], c[4]
end

local BD = {
    bgFile = P.FLAT, edgeFile = P.FLAT, tile = false, edgeSize = 1,
    insets = { left = 0, right = 0, top = 0, bottom = 0 },
}

function P.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff1784d1[Plus]|r " .. msg)
end

-- 平面外框
function P.Skin(f, bg, border)
    f:SetBackdrop(BD)
    f:SetBackdropColor(unpack(bg or T.bg))
    f:SetBackdropBorderColor(unpack(border or T.border))
end

function P.Text(parent, size, r, g, b, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size or 12, flags or "")
    fs:SetShadowOffset(1, -1)
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetJustifyH("LEFT")
    return fs
end

-- 平面按鈕（滑過變亮、點下有藍色強調）
function P.Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w or 100)
    b:SetHeight(h or 22)
    P.Skin(b, T.tab, T.border)
    b.text = P.Text(b, 12)
    b.text:SetPoint("CENTER")
    b.text:SetJustifyH("CENTER")
    b.text:SetText(text or "")
    b:SetScript("OnEnter", function(self)
        self:SetBackdropColor(unpack(T.hover))
        self:SetBackdropBorderColor(unpack(T.accent))
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropColor(unpack(self.active and T.accent or T.tab))
        self:SetBackdropBorderColor(unpack(T.border))
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", onClick)
    function b:SetActive(v)
        self.active = v
        self:SetBackdropColor(unpack(v and T.accent or T.tab))
    end
    return b
end

-- 平面勾選框
function P.Check(parent, text, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    b:SetWidth(200)
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetWidth(14)
    b.box:SetHeight(14)
    b.box:SetPoint("LEFT", 2, 0)
    P.Skin(b.box, T.content, T.border)
    b.mark = b.box:CreateTexture(nil, "OVERLAY")
    b.mark:SetTexture(P.FLAT)
    b.mark:SetVertexColor(unpack(T.accent))
    b.mark:SetPoint("TOPLEFT", 3, -3)
    b.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    b.text = P.Text(b, 12)
    b.text:SetPoint("LEFT", b.box, "RIGHT", 6, 0)
    b.text:SetText(text)
    b:SetWidth(b.text:GetStringWidth() + 26)
    function b:Refresh()
        if get() then self.mark:Show() else self.mark:Hide() end
    end
    b:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
    end)
    b:Refresh()
    return b
end

-- 平面滑桿：標題＋數值，拖曳改值
local sliderN = 0
function P.Slider(parent, label, minV, maxV, step, get, set, fmt)
    sliderN = sliderN + 1
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetWidth(200)
    holder:SetHeight(36)
    holder.label = P.Text(holder, 12)
    holder.label:SetPoint("TOPLEFT", 0, 0)
    local s = CreateFrame("Slider", "DUIPlusSlider" .. sliderN, holder)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(10)
    s:SetPoint("TOPLEFT", 0, -18)
    s:SetPoint("TOPRIGHT", 0, -18)
    P.Skin(s, T.content, T.border)
    s:SetThumbTexture(P.FLAT)
    local th = s:GetThumbTexture()
    th:SetVertexColor(unpack(T.accent))
    th:SetWidth(10)
    th:SetHeight(14)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    fmt = fmt or "%d"
    local function Label(v) holder.label:SetText(label .. "：|cff1784d1" .. format(fmt, v) .. "|r") end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        Label(v)
        if not self.syncing then set(v) end
    end)
    function holder:Refresh()
        s.syncing = true
        s:SetValue(get())
        Label(get())
        s.syncing = false
    end
    holder.slider = s
    holder:Refresh()
    return holder
end

-- 選項按鈕：標題＋目前的選項，點一下換下一個
--   options = { { 值, "顯示文字" }, ... }
function P.Choice(parent, label, options, get, set)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetWidth(200)
    holder:SetHeight(22)
    holder.label = P.Text(holder, 12)
    holder.label:SetPoint("LEFT", 0, 0)
    holder.label:SetText(label)
    local b = P.Button(holder, "", 120, 20, function()
        local cur, idx = get(), 1
        for i, o in ipairs(options) do if o[1] == cur then idx = i end end
        set(options[idx % #options + 1][1])
        holder:Refresh()
    end)
    b:SetPoint("RIGHT", 0, 0)
    b.tip = "點一下換下一個"
    function holder:Refresh()
        local cur = get()
        for _, o in ipairs(options) do if o[1] == cur then b.text:SetText(o[2]) end end
    end
    holder.button = b
    holder:Refresh()
    return holder
end

-- 深色平面視窗：標題列＋藍色線＋關閉鈕，可拖曳，ESC 關閉，位置會記住
function P.Window(name, title, w, h)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetWidth(w)
    f:SetHeight(h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    P.Skin(f)
    f:Hide()
    tinsert(UISpecialFrames, name)

    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(30)
    P.Skin(bar, T.title, { 0, 0, 0, 0 })
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local p, _, rp, x, y = f:GetPoint()
        P.db.windows[name] = { p, rp, x, y }
    end)
    f.bar = bar

    local accent = bar:CreateTexture(nil, "OVERLAY")
    accent:SetTexture(P.FLAT)
    accent:SetVertexColor(unpack(T.accent))
    accent:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    accent:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
    accent:SetHeight(2)

    f.title = P.Text(bar, 14, 0.09 * 1.6, 0.52 * 1.6, 0.82 * 1.2)
    f.title:SetPoint("LEFT", 10, 0)
    f.title:SetText(title)

    local close = P.Button(bar, "X", 24, 22, function() f:Hide() end)
    close:SetPoint("RIGHT", -4, 0)
    close.text:SetFont(STANDARD_TEXT_FONT, 13, "")
    f.close = close

    -- 內容區
    f.content = CreateFrame("Frame", nil, f)
    f.content:SetPoint("TOPLEFT", 8, -40)
    f.content:SetPoint("BOTTOMRIGHT", -8, 8)

    f:SetScript("OnShow", function(self)
        local s = P.db and P.db.windows[name]
        if s and not self.placed then
            self:ClearAllPoints()
            self:SetPoint(s[1], UIParent, s[2], s[3], s[4])
        end
        self.placed = true
        if self.OnShowHook then self:OnShowHook() end
    end)
    return f
end

------------------------------------------------------------
-- 小地圖按鈕（每個模組一個；拖曳沿著小地圖移動，可在設定隱藏）
------------------------------------------------------------
local mmButtons = {}
local function PlaceMinimap(b)
    local s = P.db.minimap[b.key]
    local a = math.rad(s.angle)
    local r = (Minimap:GetWidth() or 140) / 2 + 10
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

function P.MinimapButton(key, icon, title, lines, onClick, defaultAngle)
    local b = CreateFrame("Button", "DUIPlusMinimap_" .. key, Minimap)
    b.key, b.defaultAngle = key, defaultAngle or 0
    b:SetWidth(31)
    b:SetHeight(31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetWidth(20)
    bg:SetHeight(20)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("TOPLEFT", 7, -5)
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetWidth(17)
    ic:SetHeight(17)
    ic:SetTexture(icon)
    ic:SetPoint("TOPLEFT", 7, -6)
    b.icon = ic
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            P.db.minimap[key].angle = math.deg(math.atan2(py / s - my, px / s - mx))
            PlaceMinimap(self)
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then P.ToggleSettings() else onClick(self) end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(title)
        for _, l in ipairs(lines or {}) do GameTooltip:AddLine(l, 1, 1, 1) end
        GameTooltip:AddLine("右鍵：插件總覽（啟用、小地圖按鈕、設定）", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("拖曳：移動按鈕", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    mmButtons[key] = b
    return b
end

function P.UpdateMinimap(key)
    local b = mmButtons[key]
    if not b or not P.db then return end
    P.db.minimap[key] = P.db.minimap[key] or { angle = b.defaultAngle }
    local s = P.db.minimap[key]
    -- 一次性：舊版好幾個按鈕預設位置疊在一起（BUFF 監控蓋住拾取交易紀錄…），沒拖過的搬到新的預設位置
    local OLD = { chat = 165, lfg = 195, auramon = 200, worldmap = 230, skin = 225 }
    if not s.spreadV1 then
        if OLD[key] and s.angle == OLD[key] then s.angle = b.defaultAngle end
        s.spreadV1 = true
    end
    if s.hide or not P.IsEnabled(key) then b:Hide() else b:Show() end
    PlaceMinimap(b)
end

------------------------------------------------------------
-- 模組：P.RegisterModule("key", "名稱", "說明", { Enable = fn, Disable = fn, ... })
------------------------------------------------------------
function P.RegisterModule(key, label, desc, mod)
    mod.key, mod.label, mod.desc = key, label, desc
    P.modules[key] = mod
    P.order[#P.order + 1] = key
    return mod
end

function P.IsEnabled(key)
    if not P.db then return false end
    local v = P.db.enabled[key]
    if v == nil then
        -- 沒設定過：實驗功能預設關，其他預設開
        return not (P.modules[key] and P.modules[key].defaultOff)
    end
    return v
end

function P.SetEnabled(key, v)
    P.db.enabled[key] = v and true or false
    local m = P.modules[key]
    if m then
        if v and m.Enable then m:Enable() end
        if not v and m.Disable then m:Disable() end
    end
    P.UpdateMinimap(key)
end

------------------------------------------------------------
-- 設定視窗（/duip）：每個模組的開關、小地圖按鈕
------------------------------------------------------------
local settings
function P.ToggleSettings()
    -- 有裝插件總覽（Plus_Hub）就開它；沒有才用下面這個簡單清單
    if PlusHub and PlusHub.Toggle then PlusHub.Toggle() return end
    if not settings then
        settings = P.Window("DUIPlusSettings", "Plus 設定", 460, 120 + #P.order * 54)
        local y = 0
        for _, key in ipairs(P.order) do
            local m = P.modules[key]
            local row = CreateFrame("Frame", nil, settings.content)
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("RIGHT")
            row:SetHeight(48)
            P.Skin(row, T.content, T.border)
            local name = P.Text(row, 13, 1, 0.82, 0)
            name:SetPoint("TOPLEFT", 8, -6)
            name:SetText(m.label)
            local desc = P.Text(row, 11, 0.7, 0.7, 0.7)
            desc:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
            desc:SetWidth(250)
            desc:SetText(m.desc)
            local on = P.Check(row, "啟用", function() return P.IsEnabled(key) end, function(v) P.SetEnabled(key, v) end)
            on:SetPoint("TOPRIGHT", -110, -6)
            local mm = P.Check(row, "小地圖按鈕", function()
                return not (P.db.minimap[key] and P.db.minimap[key].hide)
            end, function(v)
                P.db.minimap[key] = P.db.minimap[key] or {}
                P.db.minimap[key].hide = not v
                P.UpdateMinimap(key)
            end)
            mm:SetPoint("TOPRIGHT", -8, -6)
            if m.OpenButton then
                local open = P.Button(row, "打開", 60, 18, function() m:OpenButton() end)
                open:SetPoint("BOTTOMRIGHT", -8, 5)
            end
            y = y + 54
        end
        local note = P.Text(settings.content, 11, 0.6, 0.6, 0.6)
        note:SetPoint("TOPLEFT", 0, -y - 4)
        note:SetWidth(440)
        note:SetText("指令：/plus 或 /duip 打開這個設定（裝了 Plus_Hub 會打開插件總覽）。小地圖按鈕：左鍵＝打開那個功能，右鍵＝這個設定，拖曳＝移動。")
    end
    if settings:IsShown() then settings:Hide() else settings:Show() end
end

SLASH_DUIPLUS1 = "/plus"
SLASH_DUIPLUS2 = "/duip"
SlashCmdList.DUIPLUS = function() P.ToggleSettings() end

------------------------------------------------------------
-- 下拉選單不要超出螢幕（所有插件、遊戲本身的下拉選單都適用）
--   遊戲的下拉選單（DropDownList1、2…）每次打開後檢查剛打開的那一層：
--   超出螢幕就移回來；比螢幕高（或子選單兩邊都放不下）就等比例縮小（最小一半）
--   子選單一定放在上一層的旁邊（右邊放不下放左邊），不會蓋住上一層
--   用 hooksecurefunc 跟在遊戲的 ToggleDropDownMenu 後面，不取代遊戲的函式（不會汙染）
--   遊戲每次打開都會自己重設縮放，所以不用還原
------------------------------------------------------------
local function FitDropDown(level)
    local f = _G["DropDownList" .. level]
    if not (f and f:IsShown() and f:GetLeft()) then return end
    f:SetClampedToScreen(false)
    local ue = UIParent:GetEffectiveScale()
    local W, H = GetScreenWidth() * ue, GetScreenHeight() * ue
    local m = 8 * ue
    local e = f:GetEffectiveScale()
    local w, h = f:GetWidth() * e, f:GetHeight() * e
    if w <= 0 or h <= 0 then return end
    local left, top = f:GetLeft() * e, f:GetTop() * e
    local parent = level > 1 and _G["DropDownList" .. (level - 1)]
    if parent and not (parent:IsShown() and parent:GetLeft()) then parent = nil end
    local pL, pR, side, roomW
    if parent then
        local pe = parent:GetEffectiveScale()
        pL, pR = parent:GetLeft() * pe, parent:GetRight() * pe
        local roomR, roomL = W - pR - m, pL - m
        if w <= roomR then side, roomW = "R", roomR
        elseif w <= roomL then side, roomW = "L", roomL
        elseif roomR >= roomL then side, roomW = "R", roomR
        else side, roomW = "L", roomL end
    else
        roomW = W - 2 * m
    end
    local s = math.min(1, roomW / w, (H - 2 * m) / h)
    if s < 0.5 then s = 0.5 end
    local overlap = parent and left < pR - 2 and left + w > pL + 2
    local off = left < 0 or left + w > W or top > H or top - h < 0
    if s >= 1 and not overlap and not off then return end
    if s < 1 then f:SetScale(f:GetScale() * s) end
    local w2, h2 = w * s, h * s
    local x
    if parent then
        x = (side == "R") and pR or (pL - w2)
    else
        x = math.max(m, math.min(left, W - m - w2))
    end
    local t = math.min(top, H - m)
    if t - h2 < m then t = h2 + m end
    local e2 = f:GetEffectiveScale()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / e2, t / e2)
end
if ToggleDropDownMenu then
    hooksecurefunc("ToggleDropDownMenu", function(level) FitDropDown(level or 1) end)
end

------------------------------------------------------------
-- 戰鬥紀錄卡住修復（3.3.5 的老問題）：遊戲的戰鬥紀錄有時會卡住、不再送事件，
--   所有靠它的插件（戰鬥紀錄、SeqCast 觸發／警示、浮動戰鬥文字）會一起失效，重載也不一定好
--   偵測：你在戰鬥中、剛施放成功技能，卻好幾秒沒有任何戰鬥紀錄事件 → 清空戰鬥紀錄（CombatLogClearEntries）讓它恢復
--   另外換地圖（讀取畫面）時也清一次
------------------------------------------------------------
do
    local lastLog, lastCast, lastFix, told = GetTime(), 0, 0, 0
    local function Fix(why)
        if not CombatLogClearEntries then return end
        CombatLogClearEntries()
        lastFix = GetTime()
        lastLog = GetTime()
        if why and GetTime() - told > 300 then
            told = GetTime()
            P.Print("偵測到遊戲的戰鬥紀錄卡住了（" .. why .. "），已自動修復。")
        end
    end
    P.FixCombatLog = Fix
    local f = CreateFrame("Frame")
    f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", function(_, event, unit)
        if event == "COMBAT_LOG_EVENT_UNFILTERED" then
            lastLog = GetTime()
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if unit == "player" then lastCast = GetTime() end
        else
            Fix(nil)
        end
    end)
    local acc = 0
    f:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 1 then return end
        acc = 0
        local now = GetTime()
        -- 剛施放成功（3 秒內）、在戰鬥中，卻 4 秒以上沒有任何戰鬥紀錄事件 → 卡住了
        if now - lastCast < 3 and now - lastLog > 4 and now - lastFix > 10 and UnitAffectingCombat("player") then
            Fix("施法後沒有戰鬥紀錄")
        end
    end)
end

------------------------------------------------------------
-- GearScore（GearScoreLite 公式）＋平均裝等：給裝備欄、觀察用
------------------------------------------------------------
do
    local SLOT_WEIGHT = {
        INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2.000, INVTYPE_WEAPONMAINHAND = 1.0,
        INVTYPE_WEAPONOFFHAND = 1.0, INVTYPE_RANGED = 0.3164, INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164,
        INVTYPE_SHIELD = 1.0, INVTYPE_WEAPON = 1.0, INVTYPE_HOLDABLE = 1.0, INVTYPE_HEAD = 1.0, INVTYPE_NECK = 0.5625,
        INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1.0, INVTYPE_ROBE = 1.0, INVTYPE_WAIST = 0.75, INVTYPE_LEGS = 1.0,
        INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75, INVTYPE_FINGER = 0.5625,
        INVTYPE_CLOAK = 0.5625, INVTYPE_BODY = 0,
    }
    local FORM_A = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73, 1.0 } }
    local FORM_B = { [4] = { 26, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8, 2.0 }, [1] = { 0, 2.25 } }

    function P.ItemScore(link)
        local _, _, rarity, ilvl, _, _, _, _, equipLoc = GetItemInfo(link)
        if not rarity then return nil end
        local slotMod = SLOT_WEIGHT[equipLoc]
        if not slotMod then return 0, ilvl, equipLoc end
        local q = 1
        if rarity == 5 then
            q, rarity = 1.3, 4
        elseif rarity == 0 or rarity == 1 then
            q, rarity = 0.005, 2
        elseif rarity == 7 then
            rarity, ilvl = 3, 187.05
        end
        local f = ((ilvl > 120) and FORM_A or FORM_B)[rarity]
        if not f then return 0, ilvl, equipLoc end
        local s = math.floor(((ilvl - f[1]) / f[2]) * slotMod * 1.8618 * q)
        if s < 0 then s = 0 end
        return s, (ilvl == 187.05) and 0 or ilvl, equipLoc
    end

    -- 回傳 GS、平均裝等、還沒讀到的件數
    function P.GearScore(unit)
        local _, cls = UnitClass(unit)
        local total, count, lvl, missing = 0, 0, 0, 0
        local titan = 1
        local main, off = GetInventoryItemLink(unit, 16), GetInventoryItemLink(unit, 17)
        if main and off then
            local l1 = select(9, GetItemInfo(main))
            local l2 = select(9, GetItemInfo(off))
            if l1 == "INVTYPE_2HWEAPON" or l2 == "INVTYPE_2HWEAPON" then titan = 0.5 end
        end
        for slot = 1, 18 do
            if slot ~= 4 then
                local link = GetInventoryItemLink(unit, slot)
                if link then
                    local s, il = P.ItemScore(link)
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
        return math.floor(total), (count > 0) and math.floor(lvl / count) or 0, missing
    end

    function P.GSColor(gs)
        if gs >= 6000 then return 1, 0.5, 0 end
        if gs >= 5000 then return 0.64, 0.21, 0.93 end
        if gs >= 4000 then return 0, 0.44, 0.87 end
        if gs >= 3000 then return 0.12, 1, 0 end
        return 1, 1, 1
    end
end

------------------------------------------------------------
-- 啟動：核心載入時建立存檔；之後每個插件載入完，就初始化它註冊的模組（記下是哪個插件的）
--   登入後才載入的插件（隨需載入）：初始化後直接啟用
------------------------------------------------------------
local inited, loggedIn = {}, false
-- 啟用一個模組：出錯只影響它自己（錯誤照樣顯示），排在後面的模組照常啟用
local function SafeEnable(m)
    if not m.Enable then return end
    local ok, err = pcall(m.Enable, m)
    if not ok then
        local h = geterrorhandler and geterrorhandler()
        if h then h(err) else P.Print("|cffff4040" .. tostring(m.label or m.key) .. " 啟用失敗：|r" .. tostring(err)) end
    end
end
P.SafeEnable = SafeEnable
local function InitModule(key, addonName)
    local m = P.modules[key]
    inited[key] = true
    m.addon = m.addon or addonName
    P.db[key] = P.db[key] or {}
    if m.defaults then
        for k, v in pairs(m.defaults) do
            if P.db[key][k] == nil then P.db[key][k] = v end
        end
    end
    m.db = P.db[key]
    if m.Init then
        local ok, err = pcall(m.Init, m)   -- 一個模組初始化出錯，不影響其他模組
        if not ok then
            local h = geterrorhandler and geterrorhandler()
            if h then h(err) end
        end
    end
end
local function InitPending(addonName)
    if not P.db then return end
    for _, key in ipairs(P.order) do
        if not inited[key] then
            InitModule(key, addonName)
            if loggedIn then
                local m = P.modules[key]
                if P.IsEnabled(key) then SafeEnable(m) end
                P.UpdateMinimap(key)
            end
        end
    end
end
P.IsInited = function(key) return inited[key] and true or false end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            DUIPlusDB = DUIPlusDB or {}
            P.db = DUIPlusDB
            P.db.enabled = P.db.enabled or {}
            P.db.minimap = P.db.minimap or {}
            P.db.windows = P.db.windows or {}
        end
        InitPending(arg1)
    elseif event == "PLAYER_LOGIN" then
        InitPending(nil)
        loggedIn = true
        for _, key in ipairs(P.order) do
            local m = P.modules[key]
            if P.IsEnabled(key) then SafeEnable(m) end
            P.UpdateMinimap(key)
        end
    end
end)