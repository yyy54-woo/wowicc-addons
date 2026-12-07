------------------------------------------------------------
-- 聊天快捷：聊天頻道按鈕＋表情面板
--   聊天框上方一排圓形按鈕：說、隊、團、公、官、私、喊、警、戰 → 點一下打開輸入框並切到那個頻道
--   私：有選取玩家目標時直接密那個人
--   「表情」：團隊標記（大家都看得到圖示）、顏文字、動作（/揮手、/跳舞…）
--   按住 Shift 拖曳任何一顆按鈕＝移動整排
------------------------------------------------------------
local P = DUIPlus
local T = P.T

do
local CB = P.RegisterModule("chatbar", "聊天快捷",
    "聊天框上方一排圓形按鈕（說、隊、團、公、私、喊…）點一下切頻道；還有表情面板。", {
        defaults = {},
    })

local CHANNELS = {
    { "說", "/s ", "SAY", "說（附近的人）" },
    { "隊", "/p ", "PARTY", "隊伍" },
    { "團", "/ra ", "RAID", "團隊" },
    { "公", "/g ", "GUILD", "公會" },
    { "官", "/o ", "OFFICER", "公會幹部" },
    { "私", "/w ", "WHISPER", "密語（有選取玩家時直接密他）" },
    { "喊", "/y ", "YELL", "大喊" },
    { "警", "/rw ", "RAID_WARNING", "團隊警告（要團長／助理）" },
    { "戰", "/bg ", "BATTLEGROUND", "戰場" },
}

-- 表情面板的內容
local MARKS = {
    { "{rt1}", "星星" }, { "{rt2}", "圓圈" }, { "{rt3}", "菱形" }, { "{rt4}", "三角" },
    { "{rt5}", "月亮" }, { "{rt6}", "方塊" }, { "{rt7}", "叉叉" }, { "{rt8}", "骷髏" },
}
local KAOMOJI = {
    "(^_^)", "(^o^)/", "(T_T)", "(>_<)", "(=^.^=)", "(*^▽^*)", "(≧▽≦)", "(￣▽￣)",
    "(・ω・)", "(°∀°)b", "(⊙_⊙)", "(¬_¬)", "(~_~)", "m(_ _)m", "<(_ _)>", "Orz",
    "(╯°□°)╯︵┻━┻", "┬─┬ノ(°_°ノ)", "XD", ":D", ";)", "<3", "GG", "+1",
}
local EMOTES = {
    { "揮手", "WAVE" }, { "打招呼", "HELLO" }, { "再見", "BYE" }, { "大笑", "LAUGH" }, { "跳舞", "DANCE" },
    { "歡呼", "CHEER" }, { "鼓掌", "APPLAUD" }, { "感謝", "THANK" }, { "鞠躬", "BOW" }, { "哭", "CRY" },
    { "擁抱", "HUG" }, { "親吻", "KISS" }, { "臉紅", "BLUSH" }, { "害羞", "SHY" }, { "點頭", "NOD" },
    { "搖頭", "NO" }, { "生氣", "ANGRY" }, { "嘆氣", "SIGH" }, { "疑惑", "CONFUSED" }, { "無聊", "BORED" },
    { "勝利", "VICTORY" }, { "嘲諷", "TAUNT" }, { "坐下", "SIT" }, { "睡覺", "SLEEP" }, { "準備好了", "READY" },
    { "雞叫", "CHICKEN" }, { "指", "POINT" }, { "敬禮", "SALUTE" },
}

local bar, panel, copyFrame

------------------------------------------------------------
-- 聊天紀錄：每個聊天視窗收到的訊息都記一份（聊天框本身的字不能選取複製）
------------------------------------------------------------
local chatLog = {}
local function CleanChat(s)
    s = tostring(s or "")
    s = s:gsub("|H.-|h(.-)|h", "%1")          -- 連結（物品、玩家、技能）只留文字
    s = s:gsub("|T.-|t", "")                  -- 圖示（團隊標記等）
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return s
end
local function HookChatFrame(cf)
    if not cf or cf.duiCopyHooked then return end
    cf.duiCopyHooked = true
    chatLog[cf] = {}
    hooksecurefunc(cf, "AddMessage", function(self, msg)
        local log = chatLog[self]
        log[#log + 1] = date("%H:%M:%S") .. " " .. CleanChat(msg)
        if #log > 500 then table.remove(log, 1) end
    end)
end
for i = 1, NUM_CHAT_WINDOWS or 10 do HookChatFrame(_G["ChatFrame" .. i]) end

-- 把目前選中的聊天分頁變成文字視窗：Ctrl+A 全選、Ctrl+C 複製
local function ShowChatCopy()
    local cf = SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME
    if not copyFrame then
        local f = CreateFrame("Frame", "DUIPlusChatCopy", UIParent)
        f:SetWidth(640)
        f:SetHeight(420)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        P.Skin(f)
        tinsert(UISpecialFrames, "DUIPlusChatCopy")
        f.title = P.Text(f, 12, 0.4, 0.75, 1)
        f.title:SetPoint("TOPLEFT", 10, -10)
        local close = P.Button(f, "X", 22, 22, function() f:Hide() end)
        close:SetPoint("TOPRIGHT", -6, -6)
        local sf = CreateFrame("ScrollFrame", "DUIPlusChatCopyScroll", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 10, -34)
        sf:SetPoint("BOTTOMRIGHT", -30, 38)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(596)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnTextChanged", function(self, user) if user then f.Refresh() end end) -- 只能看不能改
        sf:SetScrollChild(eb)
        local sel = P.Button(f, "全選", 90, 22, function() eb:SetFocus() eb:HighlightText() end)
        sel:SetPoint("BOTTOMLEFT", 10, 8)
        local tip = P.Text(f, 11, 0.7, 0.7, 0.7)
        tip:SetPoint("LEFT", sel, "RIGHT", 10, 0)
        tip:SetText("全選後按 Ctrl+C 複製；Esc 關閉")
        f.Refresh = function()
            local c = f.cf
            local lines = chatLog[c]
            if not lines or #lines == 0 then
                -- 沒有紀錄（例如剛載入）：改抓聊天框上看得到的字
                lines = {}
                for _, r in ipairs({ c:GetRegions() }) do
                    if r:GetObjectType() == "FontString" and r:IsShown() and r:GetText() then
                        lines[#lines + 1] = CleanChat(r:GetText())
                    end
                end
            end
            eb:SetText(table.concat(lines, "\n"))
            sf:UpdateScrollChildRect()
            sf:SetVerticalScroll(sf:GetVerticalScrollRange())
        end
        f.eb = eb
        copyFrame = f
    end
    HookChatFrame(cf)
    copyFrame.cf = cf
    local tab = _G[cf:GetName() .. "Tab"]
    copyFrame.title:SetText("聊天紀錄：" .. ((tab and tab:GetText()) or cf:GetName()))
    copyFrame:Show()
    copyFrame.Refresh()
    copyFrame.eb:SetFocus()
    copyFrame.eb:HighlightText()
end

-- 把文字放進聊天輸入框（輸入框開著就插在游標位置，沒開就打開）
--   用插件插入的字不經過輸入法轉換，簡體字、顏文字都不會變「?」
local function InsertText(text)
    local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if eb then
        eb:Insert(text)
    else
        ChatFrame_OpenChat(text, DEFAULT_CHAT_FRAME)
    end
end

local function OpenChannel(cmd)
    if cmd == "/w " and UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        cmd = "/w " .. GetUnitName("target", true):gsub(" ", "") .. " "
    end
    local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if eb then
        -- 已經在打字：換頻道但保留打到一半的字
        local cur = eb:GetText() or ""
        if cur:find("^/") then cur = cur:gsub("^/%S+%s*", "") end
        eb:SetText(cmd .. cur)
        ChatEdit_ParseText(eb, 0)
    else
        ChatFrame_OpenChat(cmd, DEFAULT_CHAT_FRAME)
    end
end

local function SavePos()
    local p, _, rp, x, y = bar:GetPoint()
    CB.db.pos = { p, rp, x, y }
end

local function RoundButton(parent, label, r, g, b)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetWidth(24)
    btn:SetHeight(24)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", -2, 2)
    bg:SetVertexColor(0.1, 0.1, 0.12, 0.9)
    local ring = btn:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetWidth(41)
    ring:SetHeight(41)
    ring:SetPoint("TOPLEFT", -1, 1)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints()
    btn.text = btn:CreateFontString(nil, "OVERLAY")
    btn.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    btn.text:SetPoint("CENTER", 0, 0)
    btn.text:SetText(label)
    btn.text:SetTextColor(r or 1, g or 1, b or 1)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function() if IsShiftKeyDown() then bar:StartMoving() end end)
    btn:SetScript("OnDragStop", function() bar:StopMovingOrSizing() SavePos() end)
    return btn
end

------------------------------------------------------------
-- 表情面板
------------------------------------------------------------
local function BuildPanel()
    panel = CreateFrame("Frame", "DUIPlusEmotePanel", UIParent)
    panel:SetWidth(330)
    panel:SetHeight(250)
    panel:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 4)
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    P.Skin(panel)
    panel:Hide()
    tinsert(UISpecialFrames, "DUIPlusEmotePanel")
    local tabs, pages = {}, {}
    local function ShowPage(i)
        for k, pg in ipairs(pages) do
            if k == i then pg:Show() else pg:Hide() end
            tabs[k]:SetActive(k == i)
        end
    end
    for i, name in ipairs({ "團隊標記", "顏文字", "動作" }) do
        local t = P.Button(panel, name, 90, 22, function() ShowPage(i) end)
        t:SetPoint("TOPLEFT", 8 + (i - 1) * 94, -8)
        tabs[i] = t
        local pg = CreateFrame("Frame", nil, panel)
        pg:SetPoint("TOPLEFT", 8, -38)
        pg:SetPoint("BOTTOMRIGHT", -8, 8)
        pages[i] = pg
    end
    local close = P.Button(panel, "X", 22, 22, function() panel:Hide() end)
    close:SetPoint("TOPRIGHT", -6, -8)

    -- 團隊標記：每個人都看得到圖示
    local tip = P.Text(pages[1], 11, 0.7, 0.7, 0.7)
    tip:SetPoint("BOTTOMLEFT", 0, 0)
    tip:SetText("團隊標記在聊天裡會顯示成圖示，所有人都看得到。")
    for i, m in ipairs(MARKS) do
        local b = CreateFrame("Button", nil, pages[1])
        b:SetWidth(34)
        b:SetHeight(34)
        b:SetPoint("TOPLEFT", ((i - 1) % 8) * 38, -math.floor((i - 1) / 8) * 38)
        local tex = b:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        SetRaidTargetIconTexture(tex, i)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnClick", function() InsertText(m[1]) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(m[2] .. "  |cff888888" .. m[1] .. "|r")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    -- 顏文字：插件直接插入，不會變「?」
    for i, k in ipairs(KAOMOJI) do
        local b = P.Button(pages[2], k, 101, 22, function() InsertText(k .. " ") end)
        b:SetPoint("TOPLEFT", ((i - 1) % 3) * 104, -math.floor((i - 1) / 3) * 24)
        b.text:SetFont(STANDARD_TEXT_FONT, 11, "")
    end

    -- 動作：直接做表情動作（對目前的目標）
    for i, e in ipairs(EMOTES) do
        local b = P.Button(pages[3], e[1], 60, 22, function() DoEmote(e[2], "target") end)
        b:SetPoint("TOPLEFT", ((i - 1) % 5) * 63, -math.floor((i - 1) / 5) * 24)
        b.tip = "做動作：" .. e[1] .. "（有選取目標時對目標做）"
    end
    ShowPage(1)
end

local function Build()
    bar = CreateFrame("Frame", "DUIPlusChatBar", UIParent)
    bar:SetHeight(24)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    -- 最前面的「拖」：按住拖曳＝移動整排（不用按 Shift）
    local drag = RoundButton(bar, "拖", 0.75, 0.75, 0.75)
    drag:SetPoint("LEFT", 0, 0)
    drag:SetScript("OnDragStart", function() bar:StartMoving() end)
    drag:SetScript("OnDragStop", function() bar:StopMovingOrSizing() SavePos() end)
    drag:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("移動")
        GameTooltip:AddLine("按住拖曳：移動整排聊天快捷", 1, 1, 1)
        GameTooltip:AddLine("（其他按鈕按住 Shift 拖曳也可以）", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    drag:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local x = 28
    for _, c in ipairs(CHANNELS) do
        local info = ChatTypeInfo and ChatTypeInfo[c[3]]
        local btn = RoundButton(bar, c[1], info and info.r, info and info.g, info and info.b)
        btn:SetPoint("LEFT", x, 0)
        x = x + 26
        local cmd, desc = c[2], c[4]
        btn:SetScript("OnClick", function() OpenChannel(cmd) end)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(desc)
            GameTooltip:AddLine("點一下：切到這個頻道（" .. cmd .. "）", 1, 1, 1)
            GameTooltip:AddLine("按住 Shift 拖曳：移動整排", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local emo = RoundButton(bar, "表", 1, 0.82, 0)
    emo:SetPoint("LEFT", x + 4, 0)
    x = x + 30
    emo:SetScript("OnClick", function()
        if not panel then BuildPanel() end
        if panel:IsShown() then panel:Hide() else panel:Show() end
    end)
    emo:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("表情")
        GameTooltip:AddLine("團隊標記、顏文字、動作", 1, 1, 1)
        GameTooltip:Show()
    end)
    emo:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local cp = RoundButton(bar, "複", 0.6, 1, 0.6)
    cp:SetPoint("LEFT", x + 4, 0)
    x = x + 30
    cp:SetScript("OnClick", function()
        if copyFrame and copyFrame:IsShown() then copyFrame:Hide() else ShowChatCopy() end
    end)
    cp:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("複製聊天")
        GameTooltip:AddLine("把目前選中的聊天分頁變成文字視窗，可以全選複製", 1, 1, 1)
        GameTooltip:Show()
    end)
    cp:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- 「R」：點一下直接重新載入介面（/reload）
    local rl = RoundButton(bar, "R", 1, 0.4, 0.4)
    rl:SetPoint("LEFT", x + 4, 0)
    x = x + 30
    rl:SetScript("OnClick", function() ReloadUI() end)
    rl:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("重新載入介面")
        GameTooltip:AddLine("點一下：直接 /reload", 1, 1, 1)
        GameTooltip:Show()
    end)
    rl:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bar:SetWidth(x)
    bar:ClearAllPoints()
    if CB.db.pos then
        bar:SetPoint(CB.db.pos[1], UIParent, CB.db.pos[2], CB.db.pos[3], CB.db.pos[4])
    else
        bar:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 28)
    end
end

function CB:Enable()
    if not bar then Build() end
    bar:Show()
end

function CB:Disable()
    if bar then bar:Hide() end
    if panel then panel:Hide() end
end

function CB:OpenButton()
    if not bar then Build() end
    CB.db.pos = nil
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 28)
    P.Print("聊天頻道按鈕已放回聊天框上方。")
end

end -- 聊天頻道按鈕結束
