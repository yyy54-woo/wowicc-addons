------------------------------------------------------------
-- 浮動世界地圖（參考 ElvUI 的 smallerWorldMap）：
--   開地圖時用遊戲內建的「縮小版」地圖，變成一個可以拖曳、縮放的視窗（不會全螢幕蓋住、不擋走路和轉視角）
--   地圖左下角顯示「玩家座標」和「游標座標」；小地圖下方也顯示自己的座標
--   移動中可以讓地圖半透明；位置、大小、透明度都會記住
--   指令：/dmap（說明）　/dmap scale 0.9　/dmap alpha 0.7　/dmap reset　/dmap coords
------------------------------------------------------------
local P = DUIPlus
local T = P.T

do
local WM = P.RegisterModule("worldmap", "浮動地圖",
    "世界地圖變成可移動的浮動視窗（不全螢幕），顯示玩家／游標座標；小地圖也顯示座標。/dmap", {
        defaults = { scale = 1, moveAlpha = 0.6, fadeMoving = true, miniCoords = true },
    })

local hooked, coords, header, miniText
local blobWasVisible, blobNewScale

-- 戰鬥中任務區域塗色（Blob）會出錯：戰鬥開始先拿開、結束再放回（照 ElvUI）
local function BlobHide() blobWasVisible = nil end
local function BlobShow() blobWasVisible = true end
local function RegenDisabled()
    if not WorldMapBlobFrame then return end
    blobWasVisible = WorldMapFrame:IsShown() and WorldMapBlobFrame:IsShown()
    WorldMapBlobFrame:SetParent(nil)
    WorldMapBlobFrame:ClearAllPoints()
    WorldMapBlobFrame:SetPoint("TOP", UIParent, "BOTTOM")
    WorldMapBlobFrame:Hide()
    WorldMapBlobFrame.Hide = BlobHide
    WorldMapBlobFrame.Show = BlobShow
    WorldMapBlobFrame.SetFrameLevel = function() end
    WorldMapBlobFrame.SetScale = function() end
    blobNewScale = nil
end
local function RegenEnabled()
    if not WorldMapBlobFrame then return end
    WorldMapBlobFrame.SetFrameLevel = nil
    WorldMapBlobFrame.SetScale = nil
    WorldMapBlobFrame.Hide = nil
    WorldMapBlobFrame.Show = nil
    local lvl = WorldMapDetailFrame:GetFrameLevel() + 1
    WorldMapBlobFrame:SetParent(WorldMapFrame)
    WorldMapBlobFrame:ClearAllPoints()
    WorldMapBlobFrame:SetPoint("TOPLEFT", WorldMapDetailFrame)
    WorldMapBlobFrame:SetScale(blobNewScale or (WORLDMAP_SETTINGS and WORLDMAP_SETTINGS.size) or 1)
    WorldMapBlobFrame:SetFrameLevel(lvl)
    WorldMapBlobFrame:SetFrameLevel(lvl)
    if blobWasVisible then WorldMapBlobFrame:Show() end
    if WORLDMAP_SETTINGS and WORLDMAP_SETTINGS.selectedQuest then
        WorldMapBlobFrame:DrawQuestBlob(WORLDMAP_SETTINGS.selectedQuest.questId, false)
        if blobWasVisible and WorldMapBlobFrame_CalculateHitTranslations then
            WorldMapBlobFrame_CalculateHitTranslations()
            if not WORLDMAP_SETTINGS.selectedQuest.completed then
                WorldMapBlobFrame:DrawQuestBlob(WORLDMAP_SETTINGS.selectedQuest.questId, true)
            end
        end
    end
end

local function IsMini() return WORLDMAP_SETTINGS and WORLDMAP_WINDOWED_SIZE and WORLDMAP_SETTINGS.size == WORLDMAP_WINDOWED_SIZE end

-- 放到記住的位置（縮小版）；全螢幕版放中間
local function Place()
    if InCombatLockdown() and WorldMapFrame:IsProtected() then return end
    WorldMapFrame:ClearAllPoints()
    local pos = WM.db.pos
    if IsMini() and pos then
        WorldMapFrame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        WorldMapFrame:SetPoint("CENTER", UIParent, "CENTER", 0, IsMini() and 60 or 0)
    end
    WorldMapFrame:SetScale(IsMini() and (WM.db.scale or 1) or 1)
end

-- 座標
local t = 0
local function UpdateCoords(self, el)
    t = t + el
    if t < 0.05 then return end
    t = 0
    local x, y = GetPlayerMapPosition("player")
    if x and (x ~= 0 or y ~= 0) then
        self.player:SetFormattedText("玩家：%.1f, %.1f", x * 100, y * 100)
    else
        self.player:SetText("玩家：--")
    end
    if WorldMapDetailFrame:IsMouseOver() then
        local cx, cy = GetCursorPosition()
        local s = WorldMapDetailFrame:GetEffectiveScale()
        local w, h = WorldMapDetailFrame:GetWidth(), WorldMapDetailFrame:GetHeight()
        local mx, my = WorldMapDetailFrame:GetCenter()
        local ax = (cx / s - (mx - w / 2)) / w
        local ay = (my + h / 2 - cy / s) / h
        if ax >= 0 and ay >= 0 and ax <= 1 and ay <= 1 then
            self.mouse:SetFormattedText("游標：%.1f, %.1f", ax * 100, ay * 100)
        else
            self.mouse:SetText("")
        end
    else
        self.mouse:SetText("")
    end
    -- 移動中半透明（滑鼠在地圖上時不透明）
    if WM.db.fadeMoving and GetUnitSpeed("player") ~= 0 and not WorldMapFrame:IsMouseOver() then
        WorldMapFrame:SetAlpha(WM.db.moveAlpha or 0.6)
    else
        WorldMapFrame:SetAlpha(1)
    end
end

local function Setup()
    if hooked then return end
    hooked = true
    -- 縮小版地圖當預設
    SetCVar("miniWorldMap", "1")
    -- 不要黑色全螢幕背景、不擋鍵盤滑鼠（照 ElvUI）
    if BlackoutWorld then BlackoutWorld:SetTexture(nil) end
    WorldMapFrame:SetParent(UIParent)
    WorldMapFrame:EnableKeyboard(false)
    WorldMapFrame:EnableMouse(false)
    WorldMapFrame:SetMovable(true)
    WorldMapFrame:SetClampedToScreen(true)
    WorldMapFrame:SetFrameStrata("HIGH")
    -- 不讓遊戲的視窗管理把地圖擺回固定位置；Esc 一樣可以關
    UIPanelWindows["WorldMapFrame"] = nil
    tinsert(UISpecialFrames, "WorldMapFrame")
    if WorldMapDetailFrame then
        hooksecurefunc(WorldMapDetailFrame, "SetScale", function(_, s) blobNewScale = s end)
    end
    if DropDownList1 then
        DropDownList1:HookScript("OnShow", function(self)
            if self:GetScale() ~= UIParent:GetScale() then self:SetScale(UIParent:GetScale()) end
        end)
    end
    WorldMapFrame:HookScript("OnShow", function()
        if not IsMini() and WorldMap_ToggleSizeDown and not InCombatLockdown() then WorldMap_ToggleSizeDown() end
        Place()
    end)
    if WorldMap_ToggleSizeDown then hooksecurefunc("WorldMap_ToggleSizeDown", Place) end
    if WorldMap_ToggleSizeUp then hooksecurefunc("WorldMap_ToggleSizeUp", Place) end

    -- 上方拖曳列（拖曳移動；Ctrl＋滾輪縮放）
    header = CreateFrame("Button", "DUIPlusMapHeader", WorldMapFrame)
    header:SetHeight(22)
    header:SetPoint("BOTTOMLEFT", WorldMapDetailFrame, "TOPLEFT", 0, 0)
    header:SetPoint("BOTTOMRIGHT", WorldMapDetailFrame, "TOPRIGHT", -24, 0)
    header:SetFrameLevel(WorldMapDetailFrame:GetFrameLevel() + 50)
    header:RegisterForDrag("LeftButton")
    header:EnableMouseWheel(true)
    header.text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header.text:SetPoint("LEFT", 6, 0)
    header.text:SetText("|cff888888拖曳這裡移動地圖　Ctrl＋滾輪縮放|r")
    header:SetScript("OnDragStart", function() if IsMini() then WorldMapFrame:StartMoving() end end)
    header:SetScript("OnDragStop", function()
        WorldMapFrame:StopMovingOrSizing()
        local p, _, rp, x, y = WorldMapFrame:GetPoint()
        WM.db.pos = { p, rp, x, y }
    end)
    header:SetScript("OnMouseWheel", function(_, d)
        if not IsControlKeyDown() or not IsMini() then return end
        WM.db.scale = math.max(0.5, math.min(1.6, (WM.db.scale or 1) + d * 0.05))
        WorldMapFrame:SetScale(WM.db.scale)
    end)

    -- 座標
    coords = CreateFrame("Frame", "DUIPlusMapCoords", WorldMapFrame)
    coords:SetFrameLevel((WORLDMAP_POI_FRAMELEVEL or 100) + 100)
    coords:SetFrameStrata(WorldMapDetailFrame:GetFrameStrata())
    coords.player = coords:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    coords.player:SetTextColor(1, 1, 0)
    coords.player:SetPoint("BOTTOMLEFT", WorldMapDetailFrame, "BOTTOMLEFT", 5, 5)
    coords.mouse = coords:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    coords.mouse:SetTextColor(1, 1, 0)
    coords.mouse:SetPoint("BOTTOMLEFT", coords.player, "TOPLEFT", 0, 4)
    coords:SetScript("OnUpdate", UpdateCoords)
end

-- 小地圖下方的座標
local miniFrame = CreateFrame("Frame")
local mt = 0
miniFrame:SetScript("OnUpdate", function(self, el)
    mt = mt + el
    if mt < 0.2 then return end
    mt = 0
    if not miniText then return end
    if not WorldMapFrame:IsShown() then SetMapToCurrentZone() end
    local x, y = GetPlayerMapPosition("player")
    if x and (x ~= 0 or y ~= 0) then
        miniText:SetFormattedText("%.1f, %.1f", x * 100, y * 100)
    else
        miniText:SetText("")
    end
end)

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_DISABLED" then RegenDisabled()
    elseif event == "PLAYER_REGEN_ENABLED" then RegenEnabled() end
end)

function WM:Enable()
    Setup()
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    if WM.db.miniCoords then
        if not miniText then
            miniText = Minimap:CreateFontString(nil, "OVERLAY")
            miniText:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            miniText:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, 6)
            miniText:SetTextColor(1, 0.9, 0.4)
        end
        miniText:Show()
        miniFrame:Show()
    end
    if not self.mm then
        self.mm = P.MinimapButton("worldmap", "Interface\\Icons\\INV_Misc_Map_01", "浮動地圖",
            { "左鍵：打開／關閉地圖（跟 M 一樣）", "地圖上方拖曳＝移動，Ctrl＋滾輪＝縮放", "指令：/dmap" }, function()
                ToggleFrame(WorldMapFrame)
            end, 285)
    end
end

function WM:Disable()
    ev:UnregisterAllEvents()
    miniFrame:Hide()
    if miniText then miniText:Hide() end
    P.Print("浮動地圖已關閉；要完全恢復原本的全螢幕地圖請 /reload。")
end

function WM:OpenButton() ToggleFrame(WorldMapFrame) end

SLASH_DUIPLUSMAP1 = "/dmap"
SlashCmdList.DUIPLUSMAP = function(msg)
    msg = strtrim(msg or "")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "scale" and tonumber(arg) then
        WM.db.scale = math.max(0.5, math.min(1.6, tonumber(arg)))
        if WorldMapFrame:IsShown() then Place() end
        P.Print("地圖大小：" .. WM.db.scale)
    elseif cmd == "alpha" and tonumber(arg) then
        WM.db.moveAlpha = math.max(0.1, math.min(1, tonumber(arg)))
        P.Print("移動時透明度：" .. WM.db.moveAlpha)
    elseif cmd == "fade" then
        WM.db.fadeMoving = not WM.db.fadeMoving
        P.Print("移動時半透明：" .. (WM.db.fadeMoving and "開" or "關"))
    elseif cmd == "coords" then
        WM.db.miniCoords = not WM.db.miniCoords
        P.Print("小地圖座標：" .. (WM.db.miniCoords and "開" or "關") .. "（/reload 後生效）")
    elseif cmd == "reset" then
        WM.db.pos, WM.db.scale = nil, 1
        if WorldMapFrame:IsShown() then Place() end
        P.Print("地圖位置和大小已重設。")
    else
        P.Print("浮動地圖：地圖上方拖曳＝移動、Ctrl＋滾輪＝縮放。指令：/dmap scale 0.9　/dmap alpha 0.6　/dmap fade（移動時半透明開關）　/dmap coords（小地圖座標開關）　/dmap reset")
    end
end
end -- 浮動地圖結束
