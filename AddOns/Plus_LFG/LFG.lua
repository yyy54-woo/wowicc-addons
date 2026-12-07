------------------------------------------------------------
-- 隨機副本排隊狀態（參考 DisplayDungeon）：常駐一個小框，可拖曳、可隱藏
--   顯示：排的副本、還缺幾個坦／補／輸出、已經等了多久、預估時間
--   點一下打開地城搜尋器；沒在排隊時自動收起（可選）
--   下方按鈕＝小地圖「眼睛」右鍵選單的功能：離開佇列、接受／拒絕、傳進／傳出副本、離開隊伍、地城搜尋器
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("lfg", "隨機副本狀態",
    "常駐顯示隨機副本（RDF）排隊情況：缺幾個坦補輸出、等了多久。", {
        defaults = { show = true, hideIdle = true },
    })

local f
local ROLE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local COORD = {
    tank = { 0, 19 / 64, 22 / 64, 41 / 64 },
    heal = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    dps = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}

local function Clock(sec)
    if not sec or sec < 0 then return "--:--" end
    sec = math.floor(sec)
    return format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function Build()
    f = CreateFrame("Button", "DUIPlusLFG", UIParent)
    f:SetWidth(220)
    f:SetHeight(92)
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    P.Skin(f)
    local line = f:CreateTexture(nil, "OVERLAY")
    line:SetTexture(P.FLAT)
    line:SetVertexColor(unpack(T.accent))
    line:SetPoint("TOPLEFT", 1, -1)
    line:SetPoint("TOPRIGHT", -1, -1)
    line:SetHeight(2)
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local p, _, rp, x, y = s:GetPoint()
        M.db.pos = { p, rp, x, y }
    end)
    f:SetScript("OnClick", function(s, button)
        if button == "RightButton" then
            M.db.show = false
            M:Update()
            P.Print("隨機副本狀態已隱藏（點小地圖按鈕再打開）。")
        elseif ToggleLFDParentFrame then
            ToggleLFDParentFrame()
        end
    end)
    f:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
        GameTooltip:SetText("隨機副本狀態")
        GameTooltip:AddLine("左鍵：打開地城搜尋器　下方按鈕：眼睛選單的功能", 1, 1, 1)
        GameTooltip:AddLine("右鍵：隱藏　拖曳：移動", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.title = P.Text(f, 12, 1, 0.82, 0)
    f.title:SetPoint("TOPLEFT", 8, -7)
    f.title:SetWidth(204)
    f.time = P.Text(f, 11, 0.8, 0.8, 0.8)
    f.time:SetPoint("BOTTOMLEFT", 8, 32)
    f.roles = {}
    for i, key in ipairs({ "tank", "heal", "dps" }) do
        local ic = f:CreateTexture(nil, "ARTWORK")
        ic:SetWidth(18)
        ic:SetHeight(18)
        ic:SetTexture(ROLE)
        ic:SetTexCoord(unpack(COORD[key]))
        ic:SetPoint("TOPLEFT", 8 + (i - 1) * 64, -24)
        local tx = P.Text(f, 12, 1, 1, 1)
        tx:SetPoint("LEFT", ic, "RIGHT", 4, 0)
        f.roles[key] = { icon = ic, text = tx }
    end
    -- 眼睛的功能按鈕（依目前狀態換）
    f.btns = {}
    for i = 1, 3 do
        local b = P.Button(f, "", 66, 20)
        b:SetPoint("BOTTOMLEFT", 6 + (i - 1) * 70, 6)
        b:Hide()
        f.btns[i] = b
    end
    if M.db.pos then
        f:ClearAllPoints()
        f:SetPoint(M.db.pos[1], UIParent, M.db.pos[2], M.db.pos[3], M.db.pos[4])
    end
    -- 每秒更新等待時間
    local acc = 0
    f:SetScript("OnUpdate", function(s, el)
        acc = acc + el
        if acc < 1 then return end
        acc = 0
        M:UpdateTime()
    end)
end

-- 設定按鈕：{ { "文字", 函式, 說明 }, ... }
local function SetButtons(list)
    for i, b in ipairs(f.btns) do
        local d = list and list[i]
        if d then
            b.text:SetText(d[1])
            b:SetScript("OnClick", d[2])
            b.tip = d[3]
            b:SetActive(d[4])
            b:Show()
        else
            b:Hide()
        end
    end
end
local function OpenLFD() if ToggleLFDParentFrame then ToggleLFDParentFrame() end end
local BTN_FINDER = { "搜尋器", OpenLFD, "打開地城搜尋器" }
local BTN_LEAVEQ = { "離開佇列", function() LeaveLFG() end, "離開隨機副本佇列" }
local BTN_LEAVEP = { "離開隊伍", function() LeaveParty() end, "離開目前的隊伍（會有逃兵減益）" }
local function TeleportBtn()
    local inside = IsInLFGDungeon and IsInLFGDungeon()
    return { inside and "傳出副本" or "傳進副本", function() LFGTeleport(IsInLFGDungeon()) end,
        inside and "傳送回進副本前的位置" or "傳送回隨機副本裡", true }
end

local stats = {}
function M:Update()
    if not f then return end
    if not P.IsEnabled("lfg") or not M.db.show then f:Hide() return end
    local mode = GetLFGMode and GetLFGMode()
    local hasData, leaderNeeds, tankNeeds, healerNeeds, dpsNeeds, instanceType, instanceName, averageWait, tankWait,
        healerWait, damageWait, myWait, queuedTime = GetLFGQueueStats()
    stats.queued = (mode == "queued")
    stats.queuedTime, stats.myWait, stats.avg = queuedTime, myWait, averageWait
    if mode == "queued" then
        f.title:SetText("排隊中：" .. (instanceName or "隨機地城"))
        if hasData then
            -- 「需要」幾個（0＝已滿）：已有 = 總數 − 缺的
            local function Set(key, need, total)
                local r = f.roles[key]
                r.text:SetText(format("%d/%d", total - (need or 0), total))
                if (need or 0) == 0 then r.text:SetTextColor(0.3, 1, 0.3) else r.text:SetTextColor(1, 1, 1) end
            end
            Set("tank", tankNeeds, 1)
            Set("heal", healerNeeds, 1)
            Set("dps", dpsNeeds, 3)
        else
            for _, r in pairs(f.roles) do r.text:SetText("?") r.text:SetTextColor(0.7, 0.7, 0.7) end
        end
        SetButtons({ BTN_LEAVEQ, BTN_FINDER })
        f:Show()
    elseif mode == "proposal" then
        f.title:SetText("|cff33ff33找到隊伍了！請確認進入|r")
        SetButtons({
            { "進入", function() AcceptProposal() end, "接受，進入副本", true },
            { "拒絕", function() RejectProposal() end, "拒絕這次的隊伍" },
            BTN_FINDER,
        })
        f:Show()
    elseif mode == "rolecheck" then
        f.title:SetText("角色確認中…")
        SetButtons({
            { "選角色", function() if LFDRoleCheckPopup then LFDRoleCheckPopup:Show() end end, "打開角色確認視窗", true },
            BTN_LEAVEQ,
        })
        f:Show()
    elseif mode == "lfgparty" or mode == "abandonedInDungeon" then
        f.title:SetText(mode == "abandonedInDungeon" and "隨機副本（隊伍已解散）" or "隨機副本隊伍中")
        for _, r in pairs(f.roles) do r.text:SetText("") end
        -- 在隨機副本隊伍裡一定顯示（才按得到傳送）
        SetButtons({ TeleportBtn(), BTN_LEAVEP, BTN_FINDER })
        f:Show()
    else
        f.title:SetText("|cff888888沒有在排隨機副本|r")
        for _, r in pairs(f.roles) do r.text:SetText("") end
        SetButtons({ { "排隊", OpenLFD, "打開地城搜尋器排隨機副本", true } })
        if M.db.hideIdle then f:Hide() else f:Show() end
    end
    self:UpdateTime()
end

function M:UpdateTime()
    if not f or not f:IsShown() then return end
    if stats.queued and stats.queuedTime then
        local waited = GetTime() - stats.queuedTime
        local est = (stats.myWait and stats.myWait > 0) and stats.myWait or stats.avg
        f.time:SetText(format("已等 %s　預估 %s", Clock(waited), (est and est > 0) and Clock(est) or "--:--"))
    else
        f.time:SetText("")
    end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function() M:Update() end)

function M:Enable()
    if not f then Build() end
    for _, e in ipairs({ "LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE", "LFG_PROPOSAL_SHOW", "LFG_PROPOSAL_FAILED",
        "LFG_PROPOSAL_SUCCEEDED", "LFG_ROLE_CHECK_SHOW", "LFG_ROLE_CHECK_UPDATE", "PARTY_MEMBERS_CHANGED",
        "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "LFG_BOOT_PROPOSAL_UPDATE" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    if not self.mm then
        self.mm = P.MinimapButton("lfg", "Interface\\Icons\\INV_Misc_GroupLooking", "隨機副本狀態",
            { "左鍵：顯示／隱藏排隊狀態框", "（沒在排隊時會自動收起，可在設定改）" }, function()
                M.db.show = not M.db.show
                if M.db.show and not M.db.hideIdle then f:Show() end
                M:Update()
                P.Print(M.db.show and "隨機副本狀態：顯示" or "隨機副本狀態：隱藏")
            end, 225)
    end
    self:Update()
end

function M:Disable()
    ev:UnregisterAllEvents()
    if f then f:Hide() end
end

function M:OpenButton()
    M.db.hideIdle = not M.db.hideIdle
    M.db.show = true
    M:Update()
    P.Print(M.db.hideIdle and "沒在排隊時自動收起" or "沒在排隊時也一直顯示")
end
