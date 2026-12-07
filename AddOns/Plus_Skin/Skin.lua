------------------------------------------------------------
-- 介面換膚（實驗）：遊戲內建視窗換成巨龍 UI 的深色平面風格
--   拿掉舊的外框、四角、頭像圖，改成深色背景＋標題下的藍線（視窗內容、按鈕、分頁不動）
--   預設關閉；關掉後 /reload 就恢復原本的樣子
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("skin", "介面換膚（實驗）",
    "人物、法術書、任務、商人、郵件、天賦等內建視窗換成巨龍 UI 的深色風格。關掉後 /reload 恢復。", {})

-- 視窗「看得到的範圍」（遊戲的視窗圖外圍有透明邊）：左、上、右、下 的內縮
local FRAMES = {
    CharacterFrame = { 12, -12, -34, 74 },
    SpellBookFrame = { 12, -12, -34, 74 },
    FriendsFrame = { 12, -12, -34, 74 },
    QuestLogFrame = { 12, -12, -2, 8 },
    MerchantFrame = { 12, -12, -34, 60 },
    MailFrame = { 12, -12, -34, 74 },
    OpenMailFrame = { 12, -12, -34, 74 },
    BankFrame = { 12, -12, -24, 62 },
    GossipFrame = { 12, -18, -34, 66 },
    QuestFrame = { 12, -18, -34, 66 },
    TradeFrame = { 12, -12, -34, 30 },
    PVPParentFrame = { 12, -12, -34, 74 },
    LFDParentFrame = { 12, -12, -34, 74 },
    DressUpFrame = { 12, -12, -34, 74 },
    TaxiFrame = { 12, -12, -34, 74 },
    PetStableFrame = { 12, -12, -34, 74 },
    TabardFrame = { 12, -12, -34, 74 },
    ItemTextFrame = { 12, -12, -34, 74 },
    -- 隨需載入的視窗
    PlayerTalentFrame = { 12, -12, -34, 74 },
    MacroFrame = { 12, -12, -34, 74 },
    TradeSkillFrame = { 12, -12, -34, 74 },
    ClassTrainerFrame = { 12, -12, -34, 74 },
    InspectFrame = { 12, -12, -34, 74 },
    GuildBankFrame = { 6, -6, -6, 6 },
    AuctionFrame = { 12, -12, -2, 10 },
    KeyBindingFrame = { 0, 0, 0, 0 },
}

-- 舊外框的圖：名稱或圖檔路徑符合這些的就藏起來
local ART = { "TopLeft", "TopRight", "BotLeft", "BotRight", "BottomLeft", "BottomRight", "Portrait",
    "%-Top$", "%-Bottom$", "%-Left$", "%-Right$", "General%-", "Frame%-Background", "UI%-Panel" }

local function IsArt(region)
    if region:GetObjectType() ~= "Texture" then return false end
    local name = region:GetName() or ""
    local tex = region:GetTexture() or ""
    if type(tex) ~= "string" then tex = "" end
    for _, pat in ipairs(ART) do
        if name:find(pat) or tex:find(pat) then return true end
    end
    return false
end

local skinned = {}
local function SkinFrame(name)
    local f = _G[name]
    if not f or skinned[f] then return end
    skinned[f] = true
    local ins = FRAMES[name]
    -- 舊外框藏起來
    for _, r in ipairs({ f:GetRegions() }) do
        if IsArt(r) then
            r:SetAlpha(0)
            if r.SetTexture then hooksecurefunc(r, "Show", function(s) s:SetAlpha(0) end) end
        end
    end
    -- 新背景（放在視窗最底層）
    local bg = CreateFrame("Frame", nil, f)
    bg:SetPoint("TOPLEFT", ins[1], ins[2])
    bg:SetPoint("BOTTOMRIGHT", ins[3], ins[4])
    bg:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    P.Skin(bg)
    local bar = bg:CreateTexture(nil, "BORDER")
    bar:SetTexture(P.FLAT)
    bar:SetVertexColor(unpack(T.title))
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(24)
    local line = bg:CreateTexture(nil, "ARTWORK")
    line:SetTexture(P.FLAT)
    line:SetVertexColor(unpack(T.accent))
    line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
    line:SetHeight(2)
    -- 背景不能蓋到內容：內容的圖層一律在背景之上
    f:HookScript("OnShow", function() bg:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1)) end)
end

local function SkinAll()
    for name in pairs(FRAMES) do SkinFrame(name) end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function() if P.IsEnabled("skin") then SkinAll() end end)

function M:Enable()
    SkinAll()
    ev:RegisterEvent("ADDON_LOADED") -- 天賦、巨集、專業等隨需載入的視窗
    if not self.mm then
        self.mm = P.MinimapButton("skin", "Interface\\Icons\\INV_Misc_Paint_01", "介面換膚（實驗）",
            { "左鍵：打開人物視窗看看效果", "關掉換膚：右鍵 → 取消「啟用」→ /reload" },
            function() ToggleCharacter("PaperDollFrame") end, 355)
    end
end

function M:Disable()
    ev:UnregisterAllEvents()
    P.Print("介面換膚已關閉，輸入 /reload 恢復原本的樣子。")
end

-- 預設關閉（實驗功能）
M.defaultOff = true
