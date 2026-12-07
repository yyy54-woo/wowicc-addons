-- SeqCast 主介面（只使用暴雪原版素材與模板）
-- 分頁：序列 / 警示 / DBM / 紀錄，另有小地圖按鈕與「介面選項」入口
local ADDON, ns = ...
local Print = ns.Print

local Ed = {}
ns.Editor = Ed

------------------------------------------------------------
-- 小工具
------------------------------------------------------------
local uid = 0
local function NextName(kind)
    uid = uid + 1
    return "SeqCastUI" .. kind .. uid
end

local PANEL_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function Panel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetBackdrop(PANEL_BACKDROP)
    p:SetBackdropColor(0, 0, 0, 0.55)
    p:SetBackdropBorderColor(0.6, 0.6, 0.6)
    return p
end

local function Label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", NextName("Button"), parent, "UIPanelButtonTemplate")
    b:SetWidth(width)
    b:SetHeight(22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Input(parent, width)
    local e = CreateFrame("EditBox", NextName("Input"), parent, "InputBoxTemplate")
    e:SetWidth(width)
    e:SetHeight(20)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    return e
end

local function Check(parent, text, tip, get, set)
    local name = NextName("Check")
    local cb = CreateFrame("CheckButton", name, parent, "OptionsCheckButtonTemplate")
    _G[name .. "Text"]:SetText(text)
    cb.tooltipText = text
    cb.tooltipRequirement = tip
    cb:SetScript("OnClick", function(self)
        PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
        set(self:GetChecked() and true or false)
    end)
    cb.Refresh = function(self) self:SetChecked(get()) end
    return cb
end

local function Slider(parent, text, minV, maxV, step, fmt, width, get, set)
    local name = NextName("Slider")
    local s = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    s:SetWidth(width)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    _G[name .. "Low"]:SetText(minV)
    _G[name .. "High"]:SetText(maxV)
    local function SetLabel(v) _G[name .. "Text"]:SetText(text .. "：" .. format(fmt, v)) end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        SetLabel(v)
        if not self.updating then set(v) end
    end)
    s.Refresh = function(self)
        self.updating = true
        self:SetValue(get())
        SetLabel(get())
        self.updating = false
    end
    return s
end

-- 捲動清單（FauxScrollFrame）
local function List(parent, numRows, rowH, width, hasIcon, render, onClick, onEnter)
    local box = Panel(parent)
    box:SetWidth(width)
    box:SetHeight(numRows * rowH + 12)
    box.items = {}
    box.rows = {}
    local sf = CreateFrame("ScrollFrame", NextName("Scroll"), box, "FauxScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -28, 6)
    for i = 1, numRows do
        local r = CreateFrame("Button", nil, box)
        r:SetHeight(rowH)
        r:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -6 - (i - 1) * rowH)
        r:SetPoint("RIGHT", box, "RIGHT", -28, 0)
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.sel:SetTexture(1, 0.82, 0, 0.25)
        r.sel:Hide()
        r.right = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.right:SetPoint("RIGHT", -4, 0)
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.text:SetJustifyH("LEFT")
        r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        if hasIcon then
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetWidth(rowH - 2)
            r.icon:SetHeight(rowH - 2)
            r.icon:SetPoint("LEFT", 2, 0)
            r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            r.text:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
        else
            r.text:SetPoint("LEFT", 4, 0)
        end
        r:SetScript("OnClick", function(self)
            if self.item ~= nil then onClick(self.item, self) end
        end)
        if onEnter then
            r:SetScript("OnEnter", function(self) if self.item ~= nil then onEnter(self.item, self) end end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        box.rows[i] = r
    end
    function box:Update()
        local items = self.items
        FauxScrollFrame_Update(sf, #items, numRows, rowH)
        local offset = FauxScrollFrame_GetOffset(sf)
        for i = 1, numRows do
            local r = self.rows[i]
            local item = items[i + offset]
            r.item = item
            if item ~= nil then
                render(r, item)
                r:Show()
            else
                r:Hide()
            end
        end
    end
    sf:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, rowH, function() box:Update() end)
    end)
    -- 捲到某一項（看不到時才捲，捲到中間）
    function box:ScrollTo(item)
        for i, it in ipairs(self.items) do
            if it == item then
                local off = FauxScrollFrame_GetOffset(sf)
                if i <= off or i > off + numRows then
                    local n = math.max(0, math.min(i - 1 - math.floor(numRows / 2), #self.items - numRows))
                    FauxScrollFrame_SetOffset(sf, n)
                    local bar = _G[sf:GetName() .. "ScrollBar"]
                    if bar then bar:SetValue(n * rowH) end
                end
                self:Update()
                return
            end
        end
    end
    return box
end

local function SpellLabel(key)
    local id = tonumber(key)
    if id then
        return (GetSpellInfo(id) or "?") .. " |cff888888(ID " .. id .. ")|r", id
    end
    return key
end

local function SpellIcon(id, name)
    local _, _, tex = GetSpellInfo(id or name or "")
    return tex or "Interface\\Icons\\INV_Misc_QuestionMark"
end

------------------------------------------------------------
-- 主視窗
------------------------------------------------------------
local E = CreateFrame("Frame", "SeqCastEditor", UIParent)
E:SetWidth(700)
E:SetHeight(500)
E:SetPoint("CENTER")
E:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
E:SetFrameStrata("HIGH")
E:SetToplevel(true)
E:SetClampedToScreen(true)
E:SetMovable(true)
E:EnableMouse(true)
E:RegisterForDrag("LeftButton")
E:SetScript("OnDragStart", E.StartMoving)
E:SetScript("OnDragStop", E.StopMovingOrSizing)
E:SetScript("OnShow", function() PlaySound("igCharacterInfoOpen") end)
E:SetScript("OnHide", function()
    PlaySound("igCharacterInfoClose")
    -- 有還沒儲存的修改：問要不要儲存（不儲存＝放棄修改，下次打開是原本的內容）
    if Ed.ConfirmLeave then Ed.ConfirmLeave(Ed.ReloadSaved) end
    -- 關閉視窗時放掉所有輸入框的鍵盤焦點，Enter 才能打開聊天框
    local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if f and f.ClearFocus then f:ClearFocus() end
end)
E:Hide()
tinsert(UISpecialFrames, "SeqCastEditor") -- ESC 關閉

local headerTex = E:CreateTexture(nil, "ARTWORK")
headerTex:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
headerTex:SetWidth(320)
headerTex:SetHeight(64)
headerTex:SetPoint("TOP", 0, 12)
local titleText = Label(E, "SeqCast 序列施法")
titleText:SetPoint("TOP", headerTex, "TOP", 0, -14)

local closeBtn = CreateFrame("Button", "SeqCastEditorClose", E, "UIPanelCloseButton")
closeBtn:SetPoint("TOPRIGHT", -6, -6)

-- 分頁
local pages, tabs = {}, {}
local function AddPage(label)
    local i = #pages + 1
    local p = CreateFrame("Frame", nil, E)
    p:SetPoint("TOPLEFT", 20, -36)
    p:SetPoint("BOTTOMRIGHT", -20, 18)
    p:Hide()
    pages[i] = p
    local t = CreateFrame("Button", "SeqCastEditorTab" .. i, E, "CharacterFrameTabButtonTemplate")
    t:SetID(i)
    t:SetText(label)
    PanelTemplates_TabResize(t, 0)
    if i == 1 then
        t:SetPoint("TOPLEFT", E, "BOTTOMLEFT", 14, 10)
    else
        t:SetPoint("LEFT", tabs[i - 1], "RIGHT", -15, 0)
    end
    t:SetScript("OnClick", function(self)
        PlaySound("igCharacterInfoTab")
        Ed.ShowPage(self:GetID())
    end)
    tabs[i] = t
    return p
end

function Ed.ShowPage(i)
    E.currentPage = i
    PanelTemplates_SetTab(E, i)
    for k, p in ipairs(pages) do
        if k == i then
            p:Show()
            if p.Refresh then p:Refresh() end
        else
            p:Hide()
        end
    end
end

------------------------------------------------------------
-- 分頁 1：序列
------------------------------------------------------------
local P1 = AddPage("序列")
local selected

local nameBox, eb, seqList

-- 清單項目：字串＝序列（巨集名稱）；{ group = "MAGE:2" }＝「職業－天賦」分組標題（點一下展開／收合）
seqList = List(P1, 20, 19, 170, false,
    function(r, item)
        if type(item) == "table" then
            local collapsed = SeqCastDB.collapsed[item.group]
            local color = item.active and "|cff00ff00" or (item.mine and "|cffffd200" or "|cffaaaaaa")
            local glabel = (item.group == "@extras") and "按鍵面板額外列" or ns.GroupLabel(item.group)
            r.text:SetText((collapsed and "|cff888888[+]|r " or "|cff888888[-]|r ") ..
                color .. glabel .. "|r")
            r.right:SetText(item.count)
            r.sel:Hide()
            return
        end
        -- 額外列（守護、圖騰、姿態、聖印）：點一下打開設定
        if item:sub(1, 1) == "@" then
            local K = ns.Keys
            local off = SeqCastDB.panelExtras and SeqCastDB.panelExtras[item] == false
            r.text:SetText("   " .. (K and K.ExtraLabel(item) or item))
            local pn = SeqCastDB.panelAssign and SeqCastDB.panelAssign[item] or 1
            r.right:SetText(off and "|cff888888隱藏|r" or ("第" .. pn .. "框"))
            r.sel:Hide()
            return
        end
        -- 顯示名稱給人看；滑鼠指著可看巨集名稱
        r.text:SetText("   " .. ns.SequenceLabel(item))
        local data = SeqCastDB.seqs[item]
        r.right:SetText(data and data.key and ns.KeyText(data.key) or "")
        if item == selected then r.sel:Show() else r.sel:Hide() end
    end,
    function(item)
        if type(item) == "table" then
            SeqCastDB.collapsed[item.group] = not SeqCastDB.collapsed[item.group]
            Ed.RefreshSeqList()
        elseif item:sub(1, 1) == "@" then
            Ed.OpenExtraDialog(item)
        else
            Ed.Select(item)
        end
    end)
seqList:SetPoint("TOPLEFT", 0, -4)

-- 顯示名稱（給人看，可用中文）＋ 巨集名稱（給按鍵／ /click 用，只能英文）
local labelL = Label(P1, "顯示名稱：")
labelL:SetPoint("TOPLEFT", 184, -10)
local labelBox = Input(P1, 150)
labelBox:SetPoint("LEFT", labelL, "RIGHT", 10, 0)
labelBox:SetMaxLetters(30)

local nameLabel = Label(P1, "巨集名稱：", "GameFontNormalSmall")
nameLabel:SetPoint("LEFT", labelBox, "RIGHT", 12, 0)
nameBox = Input(P1, 110)
nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 8, 0)
nameBox:SetMaxLetters(24)
nameBox:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("巨集名稱")
    GameTooltip:AddLine("給按鍵和 /click 用的內部名稱，只能用英文字母、數字、底線。", 1, 1, 1, true)
    GameTooltip:AddLine("平常看到的是「顯示名稱」，可以用中文。", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
nameBox:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- 分組（職業＋天賦）按鈕
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local groupMenuFrame = CreateFrame("Frame", "SeqCastGroupMenu", UIParent, "UIDropDownMenuTemplate")
local bGroup = Button(P1, "分組", 150, function(self)
    if not selected then
        Print("請先儲存序列。新序列會自動放在目前職業、目前天賦的分組。")
        return
    end
    local function pick(c, spec)
        ns.SetSequenceClass(selected, c)
        if c ~= "" then ns.SetSequenceSpec(selected, spec) end
        Ed.UpdateGroupButton()
        Ed.RefreshSeqList()
    end
    local my = ns.MyClass()
    local menu = { { text = "移到分組：" .. ns.ClassLabel(my), isTitle = true, notCheckable = true } }
    for i = 1, (GetNumTalentTabs() or 0) do
        local spec = i
        menu[#menu + 1] = { text = ns.ClassLabel(my) .. "－" .. ns.SpecLabel(my, i), notCheckable = true,
            func = function() pick(my, spec) end }
    end
    menu[#menu + 1] = { text = ns.ClassLabel(my) .. "－所有天賦共用", notCheckable = true,
        func = function() pick(my, nil) end }
    menu[#menu + 1] = { text = "其他職業", isTitle = true, notCheckable = true }
    for _, c in ipairs(CLASSES) do
        if c ~= my then
            menu[#menu + 1] = { text = ns.ClassLabel(c), notCheckable = true, func = function() pick(c, nil) end }
        end
    end
    menu[#menu + 1] = { text = "通用（所有職業都顯示）", notCheckable = true, func = function() pick("", nil) end }
    EasyMenu(menu, groupMenuFrame, self, 0, 0, "MENU")
end)
bGroup:SetPoint("TOPRIGHT", P1, "TOPRIGHT", -125, -28)

-- 用途按鈕：決定這個序列在「按鍵配置」裡用哪顆鍵
local bRole = Button(P1, "用途", 104, function(self)
    if not selected then
        Print("請先儲存序列。")
        return
    end
    local menu = { { text = "這個序列的用途（按鍵配置依用途套用）", isTitle = true, notCheckable = true } }
    for _, r in ipairs(ns.ROLES) do
        local role = r.key
        local k = SeqCastDB.keyProfile[role]
        menu[#menu + 1] = {
            text = r.label .. (k and ("  |cff00ff00[" .. ns.KeyText(k) .. "]|r") or ""),
            notCheckable = true,
            func = function()
                ns.SetSequenceRole(selected, role)
                Ed.UpdateGroupButton()
                Ed.RefreshHint()
            end,
        }
    end
    menu[#menu + 1] = { text = "（不指定）", notCheckable = true, func = function()
        ns.SetSequenceRole(selected, "")
        Ed.UpdateGroupButton()
    end }
    EasyMenu(menu, groupMenuFrame, self, 0, 0, "MENU")
end)
bRole:SetPoint("RIGHT", bGroup, "LEFT", -4, 0)

function Ed.UpdateGroupButton()
    local d = selected and SeqCastDB.seqs[selected]
    local key = d and ns.GroupKey(d) or (ns.MyClass() .. ":" .. (ns.CurrentSpec() or 0))
    bGroup:SetText(ns.GroupLabel(key))
    local role = d and d.role
    bRole:SetText(role and ns.RoleLabel(role):gsub("（.*）", "") or "用途：未指定")
    if Ed.bSeqMode then
        Ed.bSeqMode:SetText((d and d.mode == "seq") and "換技能：放出才換" or "換技能：每按一下換")
    end
    if Ed.cbPanel then Ed.cbPanel:SetChecked(d == nil or d.panel ~= false) end
    if Ed.cbKb then Ed.cbKb:SetChecked(d and d.kbTray) end
    if Ed.UpdateIconButton then Ed.UpdateIconButton(d) end
end

local clickHint = Label(P1, "", "GameFontHighlightSmall")
clickHint:SetPoint("TOPLEFT", labelL, "BOTTOMLEFT", 0, -12)

local textBg = Panel(P1)
textBg:SetPoint("TOPLEFT", 180, -50)
textBg:SetPoint("BOTTOMRIGHT", 0, 64)

local scroll = CreateFrame("ScrollFrame", "SeqCastEditorScroll", textBg, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 8, -8)
scroll:SetPoint("BOTTOMRIGHT", -28, 8)

local ebFocused = false
eb = CreateFrame("EditBox", "SeqCastEditorText", scroll)
eb:SetMultiLine(true)
eb:SetAutoFocus(false)
eb:SetFontObject(ChatFontNormal)
eb:SetWidth(440)
eb:SetHeight(300)
eb:SetScript("OnEscapePressed", eb.ClearFocus)
eb:SetScript("OnEditFocusGained", function() ebFocused = true end)
eb:SetScript("OnEditFocusLost", function() ebFocused = false end)
eb:SetScript("OnTextChanged", function(self) ScrollingEdit_OnTextChanged(self, scroll) end)
eb:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged)
eb:SetScript("OnUpdate", function(self, elapsed) ScrollingEdit_OnUpdate(self, elapsed, scroll) end)
scroll:SetScrollChild(eb)
textBg:EnableMouse(true)
textBg:SetScript("OnMouseDown", function() if textBg:IsShown() then eb:SetFocus() end end)

-- 編輯框有焦點時，Shift+點擊法術書/物品會插入名稱
hooksecurefunc("ChatEdit_InsertLink", function(link)
    if ebFocused and E:IsShown() and type(link) == "string" then
        local name = link:match("%[(.-)%]")
        if name then eb:Insert(name) end
    end
end)

local seqHelp = Label(P1, "每行＝一個步驟（每按一次執行下一步），或用 @pre / @step / @post 分段；@confirm＝這一步要放出去才算（沒放出去下一輪補放）。\n" ..
    "游標在編輯框內時，Shift+點擊法術書的技能可直接插入技能名稱。", "GameFontHighlightSmall")
seqHelp:SetPoint("TOPLEFT", textBg, "BOTTOMLEFT", 2, -6)
seqHelp:SetWidth(300)

local function UpdateHint()
    local n = ns.trim(nameBox:GetText() or "")
    local data = SeqCastDB and SeqCastDB.seqs[n]
    if data and data.key then
        clickHint:SetText("按鍵：|cff00ff00" .. ns.KeyText(data.key) .. "|r")
    elseif data then
        clickHint:SetText("|cffff8000尚未綁定按鍵|r")
    else
        clickHint:SetText("")
    end
end
Ed.RefreshHint = function()
    UpdateHint()
    if seqList then seqList:Update() end
end
nameBox:SetScript("OnTextChanged", UpdateHint)
-- 按 Enter：文字模式跳到編輯框；積木模式（編輯框是隱藏的）就直接結束輸入，避免焦點卡在看不見的框裡
-- 名稱欄按 Enter ＝ 儲存並套用
nameBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    Ed.Save()
end)
labelBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if ns.trim(nameBox:GetText() or "") ~= "" then Ed.Save() end
end)

StaticPopupDialogs["SEQCAST_DELETE"] = {
    text = "確定刪除序列「%s」？",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data)
        ns.DeleteSequence(data)
        Print("已刪除：" .. data)
        -- 已經刪掉了：直接清空編輯區，不要再問「要不要儲存」（按儲存會把剛刪的序列存回來）
        Ed.New(true)
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["SEQCAST_DELETE_ALL"] = {
    text = "確定刪除這個帳號的「全部」序列（共 %s 個）？\n\n所有職業、所有天賦的序列和它們的按鍵綁定、亮燈條件都會刪掉，無法復原。\n（想留備份：先到「配置檔」分頁存一份或匯出）",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        local n = ns.DeleteAllSequences()
        if n and n > 0 then Print(format("已刪除全部序列（%d 個）。", n)) end
        Ed.New(true)
        Ed.RefreshSeqList()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    showAlert = 1,
}

-- 插入條件／指令 選單（原版下拉選單）
local menuFrame = CreateFrame("Frame", "SeqCastInsertMenu", UIParent, "UIDropDownMenuTemplate")
local CONDS = {
    { "戰鬥中", "[combat]" }, { "非戰鬥", "[nocombat]" },
    { "目標敵對且活著", "[harm,nodead]" }, { "目標友方", "[help]" },
    { "按住 Shift", "[mod:shift]" }, { "按住 Ctrl", "[mod:ctrl]" }, { "按住 Alt", "[mod:alt]" },
    { "姿態/形態 1", "[stance:1]" }, { "姿態/形態 2", "[stance:2]" }, { "姿態/形態 3", "[stance:3]" },
    { "沒在引導", "[nochanneling]" }, { "潛行中", "[stealth]" }, { "騎乘中", "[mounted]" },
    { "有寵物", "[pet]" }, { "第 1 套天賦", "[spec:1]" }, { "第 2 套天賦", "[spec:2]" },
    { "對專注目標", "[@focus,harm,nodead]" }, { "對滑鼠指向", "[@mouseover,harm,nodead]" },
    { "對自己", "[@player]" }, { "在隊伍/團隊", "[group]" },
}
local CMDS = { "/startattack", "/cast ", "/use 13", "/use 14", "/stopcasting", "/petattack", "/targetenemy [noharm][dead]" }

local function ShowInsertMenu(anchor)
    local function insert(text)
        eb:SetFocus()
        eb:Insert(text)
    end
    local menu = { { text = "插入條件", isTitle = true, notCheckable = true } }
    for _, c in ipairs(CONDS) do
        local v = c[2]
        menu[#menu + 1] = { text = c[1] .. "  |cff888888" .. v .. "|r", notCheckable = true, func = function() insert(v) end }
    end
    menu[#menu + 1] = { text = "插入指令", isTitle = true, notCheckable = true }
    for _, v in ipairs(CMDS) do
        menu[#menu + 1] = { text = v, notCheckable = true, func = function() insert(v) end }
    end
    menu[#menu + 1] = { text = "插入分段", isTitle = true, notCheckable = true }
    for _, v in ipairs({ "@pre", "@step", "@post" }) do
        menu[#menu + 1] = { text = v, notCheckable = true, func = function() insert("\n" .. v .. "\n") end }
    end
    EasyMenu(menu, menuFrame, anchor, 0, 0, "MENU")
end

StaticPopupDialogs["SEQCAST_OVERWRITE"] = {
    text = "已有序列「%s」，要用範本覆蓋嗎？",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data)
        if ns.ImportTemplate(data, true) == "ok" then Ed.Select(data) end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

function Ed.Import(key)
    local res = ns.ImportTemplate(key)
    if res == "exists" then
        local dlg = StaticPopup_Show("SEQCAST_OVERWRITE", key)
        if dlg then dlg.data = key end
    elseif res == "ok" then
        local t = ns.FindTemplate(key)
        local k = t and t.key or key
        if SeqCastDB.seqs[k] then Ed.Select(k) else Ed.RefreshSeqList() end
    end
end

-- 一次匯入一整組（職業通用／某個天賦的全部技能）；已經有的不覆蓋
function Ed.ImportGroup(g)
    local n, skip = 0, 0
    for _, key in ipairs(g.keys) do
        if SeqCastDB.seqs[key] then
            skip = skip + 1
        elseif ns.ImportTemplate(key, false, true) == "ok" then
            n = n + 1
        end
    end
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
    Ed.RefreshSeqList()
    Print(format("已匯入「%s」%d 個技能%s。", g.name, n, skip > 0 and format("（%d 個已經有了，沒有覆蓋）", skip) or ""))
end

-- 字串只留前 n 個字（中文算一個字），太長加「…」
local function ShortText(s, n)
    local out, i = {}, 0
    for ch in (s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        i = i + 1
        if i > n then return table.concat(out) .. "…" end
        out[i] = ch
    end
    return s
end

local function ShowTemplateMenu(anchor)
    local myClass = ns.MyClass()
    local groupsByClass = ns.TEMPLATE_GROUPS or {}
    -- 一組技能 → 子選單（太多時分頁，選單一層最多放 30 個左右）
    local function groupMenu(g)
        local list = {
            { text = "全部匯入（" .. #g.keys .. " 個）", notCheckable = true,
                func = function() CloseDropDownMenus(); Ed.ImportGroup(g) end },
        }
        for _, key in ipairs(g.keys) do
            local t = ns.FindTemplate(key)
            if t then
                local icon = (t.spellId and select(3, GetSpellInfo(t.spellId))) or t.icon
                    or (t.iconItem and GetItemIcon and GetItemIcon(t.iconItem)) or t.iconFallback
                list[#list + 1] = {
                    -- 一整列的範本名稱很長（列出整列技能），選單裡縮短，完整內容看滑鼠提示
                    text = (t.extraRow and ShortText(t.title, 16) or t.title) .. (SeqCastDB.seqs[key] and " |cff888888（已有）|r" or ""),
                    icon = icon,
                    notCheckable = true,
                    tooltipTitle = t.title,
                    tooltipText = t.desc,
                    func = function() CloseDropDownMenus(); Ed.Import(key) end,
                }
            end
        end
        return list
    end
    local function classItems(class)
        local out = {}
        for _, g in ipairs(groupsByClass[class] or {}) do
            local list = groupMenu(g)
            local PER = 28
            if #list - 1 <= PER then
                out[#out + 1] = { text = g.name .. "（" .. #g.keys .. "）", notCheckable = true, hasArrow = true, menuList = list }
            else
                local page = 0
                for i = 2, #list, PER do
                    page = page + 1
                    local sub = { list[1] }
                    for j = i, math.min(i + PER - 1, #list) do sub[#sub + 1] = list[j] end
                    out[#out + 1] = { text = g.name .. " " .. page, notCheckable = true, hasArrow = true, menuList = sub }
                end
            end
        end
        return out
    end
    local menu = {}
    local gen = ns.TEMPLATE_GENERAL
    if groupsByClass[myClass] then
        menu[#menu + 1] = { text = "匯入範本：" .. ns.ClassLabel(myClass), isTitle = true, notCheckable = true }
        if gen then
            menu[#menu + 1] = { text = gen.name .. "（" .. #gen.keys .. "）", notCheckable = true, hasArrow = true, menuList = groupMenu(gen) }
        end
        for _, it in ipairs(classItems(myClass)) do menu[#menu + 1] = it end
    end
    menu[#menu + 1] = { text = "其他職業", isTitle = true, notCheckable = true }
    local order = {}
    for c in pairs(groupsByClass) do if c ~= myClass then order[#order + 1] = c end end
    table.sort(order, function(a, b) return ns.ClassLabel(a) < ns.ClassLabel(b) end)
    for _, c in ipairs(order) do
        menu[#menu + 1] = { text = ns.ClassLabel(c), notCheckable = true, hasArrow = true, menuList = classItems(c) }
    end
    EasyMenu(menu, menuFrame, anchor, 0, 0, "MENU")
end

local bNew = Button(P1, "新增", 60, function() Ed.New() end)
bNew:SetPoint("BOTTOMLEFT", 180, 0)
local bSave = Button(P1, "儲存並套用", 90, function() Ed.Save() end)
bSave:SetPoint("LEFT", bNew, "RIGHT", 5, 0)
local bDel = Button(P1, "刪除", 60, function()
    if selected then
        local dlg = StaticPopup_Show("SEQCAST_DELETE", selected)
        if dlg then dlg.data = selected end
    end
end)
bDel:SetPoint("LEFT", bSave, "RIGHT", 5, 0)
-- 刪除這個帳號的全部序列（序列清單下方）
local bDelAll = Button(P1, "|cffff6060刪除全部序列|r", 170, function()
    local n = 0
    for _ in pairs(SeqCastDB.seqs) do n = n + 1 end
    if n == 0 then Print("沒有任何序列。") return end
    StaticPopup_Show("SEQCAST_DELETE_ALL", n)
end)
bDelAll:SetPoint("BOTTOMLEFT", 0, 0)
-- 綁定按鍵：左鍵開始偵測（再按鍵盤按鍵或滑鼠中鍵/側鍵），右鍵解除綁定
local bMacro
local capturing = false
local MOUSE_KEYS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function StopCapture()
    capturing = false
    bMacro:EnableKeyboard(false)
    bMacro:SetScript("OnKeyDown", nil)
    bMacro:SetText("綁定按鍵")
end

bMacro = Button(P1, "綁定按鍵", 80, function(self, mouse)
    if capturing then
        StopCapture()
        if MOUSE_KEYS[mouse] then
            ns.BindSequenceKey(selected, MOUSE_KEYS[mouse])
            Ed.RefreshHint()
        end
        return
    end
    if not selected then
        Print("請先儲存序列。")
        return
    end
    if InCombatLockdown() then
        Print("戰鬥中無法綁定按鍵。")
        return
    end
    if mouse == "RightButton" then
        ns.BindSequenceKey(selected, nil)
        Ed.RefreshHint()
        return
    end
    capturing = true
    self:SetText("請按按鍵...")
    self:EnableKeyboard(true)
    self:SetScript("OnKeyDown", function(btn, key)
        if key:find("SHIFT") or key:find("CTRL") or key:find("ALT") or key == "UNKNOWN" then return end
        StopCapture()
        if key == "ESCAPE" then return end
        ns.BindSequenceKey(selected, key)
        Ed.RefreshHint()
    end)
end)
bMacro:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
-- 視窗關掉時，正在等按鍵的狀態要取消，不然鍵盤會一直被它攔住
E:HookScript("OnHide", function() if capturing then StopCapture() end end)
bMacro:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("綁定按鍵")
    GameTooltip:AddLine("左鍵：開始偵測，接著按鍵盤按鍵或滑鼠中鍵/側鍵（ESC 取消）", 1, 1, 1, true)
    GameTooltip:AddLine("右鍵：解除綁定", 1, 1, 1, true)
    GameTooltip:AddLine("會同時綁定 Shift/Ctrl/Alt 組合。3.3.5a 快捷列上的巨集無法觸發序列，請用這個。", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
bMacro:SetScript("OnLeave", function() GameTooltip:Hide() end)
bMacro:SetPoint("LEFT", bDel, "RIGHT", 5, 0)
local bInsert = Button(P1, "插入條件...", 90, function(self) ShowInsertMenu(self) end)
bInsert:SetPoint("LEFT", bMacro, "RIGHT", 5, 0)
local bTemplate = Button(P1, "範本...", 70, function(self) ShowTemplateMenu(self) end)
bTemplate:SetPoint("LEFT", bInsert, "RIGHT", 5, 0)

------------------------------------------------------------
-- 簡易編輯（積木模式）：不用寫程式，一行一個動作，看得懂的中文說明
--   每一段（@pre / @step / @post）是一個區塊，可以整段刪除
--   每一行可以修改、上下移動、刪除；點「加一行」用選單挑動作和條件
--   所有修改都會同步回文字（eb），「儲存並套用」照常使用
------------------------------------------------------------
local blocks = {}

-- 區塊種類：顯示名稱、說明（積木模式用）
local KIND_INFO = {
    pre = { "每次按都先做（@pre）", "不管輪到哪一步，每次按都會先執行這一段。\n|cffff6060注意：只放一定成功、不佔公共冷卻的東西（/startattack、選目標）。有冷卻的技能放在這裡，冷卻中那一行會把整下吃掉，後面的步驟都不會放。|r" },
    prestep = { "每次按先做-輪流（@prestep）", "每一步前面都加一行，但每按一下換下一行（這一段裡的行輪流用）。\n|cffff6060注意：放出去的技能會佔掉這一下（後面的步驟不會放）；冷卻中也會把這一下吃掉。|r" },
    preconfirm = { "每次按先做-放出才換（@preconfirm）", "每一步前面都先試這一段的技能，放出去了才換下一個。\n|cffff6060注意：這一段的技能冷卻中時，整下會被吃掉（後面的步驟不會放）。只適合沒有冷卻、不佔公共冷卻的技能。|r" },
    step = { "步驟（@step）", "每按一次快捷鍵就輪到下一個步驟；技能放不出來（冷卻中）也會跳過。" },
    confirm = { "確認步驟（@confirm）", "這一步的技能要真的放出去才算數：沒放出去不會被跳過，下一輪輪到時再補放。" },
    post = { "每次按最後做（@post）", "不管輪到哪一步，每次按最後都會執行這一段。" },
    poststep = { "每次按最後做-輪流（@poststep）", "每一步後面都加一行，但每按一下換下一行（這一段裡的行輪流用）。\n|cffff6060注意：前面的步驟放了技能時，這裡要不佔公共冷卻才放得出來（例如飾品）。|r" },
    postconfirm = { "每次按最後做-放出才換（@postconfirm）", "每一步後面都試這一段的技能，放出去了才換下一個。\n|cffff6060注意：前面的步驟放了技能時，這裡要不佔公共冷卻才放得出來（例如飾品）。|r" },
}
local KIND_ALIAS = { ["確認"] = "confirm", ["前置輪流"] = "prestep", ["前置確認"] = "preconfirm",
    ["後置輪流"] = "poststep", ["後置確認"] = "postconfirm" }
local KIND_ORDER = { pre = 1, prestep = 1, preconfirm = 1, step = 2, confirm = 2, post = 3, poststep = 3, postconfirm = 3 }

-- 選單：要加（或改成）哪一種區塊
local kindMenuFrame = CreateFrame("Frame", "SeqCastKindMenu", UIParent, "UIDropDownMenuTemplate")
function Ed.KindMenu(anchor, fn, isNew)
    local menu = { { text = isNew and "要新增哪一種？" or "改成哪一種？", isTitle = true, notCheckable = true } }
    for _, k in ipairs({ "step", "confirm", "pre", "prestep", "preconfirm", "post", "poststep", "postconfirm" }) do
        local info = KIND_INFO[k]
        menu[#menu + 1] = { text = info[1], notCheckable = true, tooltipTitle = info[1], tooltipText = info[2],
            func = function() fn(k) end }
    end
    menu[#menu + 1] = { text = "取消", notCheckable = true }
    EasyMenu(menu, kindMenuFrame, anchor, 0, 0, "MENU")
end

local function TextToBlocks(text)
    text = (text or ""):gsub("\r", "")
    local out = {}
    if text:find("@step") or text:find("@pre") or text:find("@post") or text:find("@confirm") or text:find("@確認")
        or text:find("@前置") or text:find("@後置") then
        local cur
        for line in (text .. "\n"):gmatch("(.-)\n") do
            local h = line:match("^%s*@(%S+)%s*$")
            -- @reset 條件（放出才換的重置條件）：整個序列一個，另外記著（存回去時放最前面）
            local rv = line:match("^%s*@reset%s+(%S+)%s*$") or line:match("^%s*@重置%s+(%S+)%s*$")
            if rv then
                out.reset = rv
            elseif h then
                h = KIND_ALIAS[h] or h:lower()
                if KIND_INFO[h] then
                    cur = { kind = h, lines = {} }
                    out[#out + 1] = cur
                else
                    cur = nil
                end
            elseif cur and ns.trim(line) ~= "" then
                table.insert(cur.lines, ns.trim(line))
            end
        end
    else
        for line in (text .. "\n"):gmatch("(.-)\n") do
            line = ns.trim(line)
            if line ~= "" then out[#out + 1] = { kind = "step", lines = { line } } end
        end
    end
    -- 固定順序：前置（@pre／@prestep／@preconfirm）→ 步驟（@step／@confirm 照原本順序）→ @post
    local sorted = {}
    for g = 1, 3 do
        for _, b in ipairs(out) do
            if KIND_ORDER[b.kind] == g then sorted[#sorted + 1] = b end
        end
    end
    sorted.reset = out.reset
    return sorted
end

local function BlocksToText(bs)
    local out = {}
    if bs.reset then out[1] = "@reset " .. bs.reset end
    for _, b in ipairs(bs) do
        out[#out + 1] = "@" .. b.kind
        for _, l in ipairs(b.lines) do out[#out + 1] = l end
    end
    return table.concat(out, "\n")
end

-- 巨集條件 → 中文
local TOK = {
    combat = "戰鬥中", nocombat = "非戰鬥", harm = "目標是敵人", noharm = "目標不是敵人",
    help = "目標是友方", nohelp = "目標不是友方", dead = "目標已死亡", nodead = "目標活著",
    exists = "有目標", noexists = "沒有目標", channeling = "正在引導", nochanneling = "沒在引導",
    pet = "有寵物", nopet = "沒有寵物", mounted = "騎乘中", nomounted = "沒騎乘",
    stealth = "潛行中", nostealth = "沒潛行", group = "在隊伍中", nomod = "沒按修飾鍵",
    nomodifier = "沒按修飾鍵", mod = "按住修飾鍵", modifier = "按住修飾鍵",
    flying = "飛行中", swimming = "游泳中", indoors = "室內", outdoors = "戶外",
}
local UNITS_ZH = {
    focus = "對專注目標", mouseover = "對滑鼠指向", player = "對自己", target = "對目前目標",
    pet = "對寵物", targettarget = "對目標的目標", last = "對上次施放的目標",
}

local function ModNames(s)
    s = s:gsub("shift", "Shift"):gsub("ctrl", "Ctrl"):gsub("alt", "Alt"):gsub("/", " 或 ")
    return s
end

local function CondText(c)
    local parts = {}
    for tok in (c .. ","):gmatch("([^,]*),") do
        tok = ns.trim(tok)
        if tok ~= "" then
            local unit = tok:match("^@(.+)$") or tok:match("^target=(.+)$")
            local t
            if unit then
                t = UNITS_ZH[unit] or ("對 " .. unit)
            elseif tok:match("^mod:") or tok:match("^modifier:") then
                t = "按住 " .. ModNames(tok:match(":(.+)$"))
            elseif tok:match("^nomod:") or tok:match("^nomodifier:") then
                t = "沒按 " .. ModNames(tok:match(":(.+)$"))
            elseif tok:match("^stance:") or tok:match("^form:") then
                t = "姿態/形態 " .. tok:match(":(.+)$")
            elseif tok:match("^spec:") then
                t = "第 " .. tok:match(":(.+)$") .. " 套天賦"
            elseif tok:match("^equipped:") then
                t = "裝備 " .. tok:match(":(.+)$")
            else
                t = TOK[tok] or tok
            end
            parts[#parts + 1] = t
        end
    end
    return table.concat(parts, "、")
end

local function ResetText(r)
    local parts = {}
    for p in (r .. "/"):gmatch("([^/]*)/") do
        if p == "target" then parts[#parts + 1] = "換目標"
        elseif p == "combat" then parts[#parts + 1] = "脫離戰鬥"
        elseif tonumber(p) then parts[#parts + 1] = p .. " 秒沒按"
        elseif p ~= "" then parts[#parts + 1] = p end
    end
    return table.concat(parts, "或")
end

-- 一行巨集 → 看得懂的中文
local function Describe(line)
    if ns.NormalizeSlash then line = ns.NormalizeSlash(line) end
    local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
    if not cmd then return line end
    cmd = cmd:lower()
    local function clauses(fn)
        local parts = {}
        for clause in (args .. ";"):gmatch("([^;]*);") do
            local conds = {}
            for c in clause:gmatch("%[(.-)%]") do
                conds[#conds + 1] = (c == "" and "任何情況" or CondText(c))
            end
            local what = fn(ns.trim((clause:gsub("%b[]", "")))) or ""
            if what ~= "" or #conds > 0 then
                parts[#parts + 1] = (#conds > 0 and ("|cffaaaaff" .. table.concat(conds, " 或 ") .. "|r：") or "") .. what
            end
        end
        return table.concat(parts, "；否則 ")
    end
    if cmd == "cast" then
        return clauses(function(b) return b ~= "" and ("施放 |cffffd200" .. b:gsub("^!", "") .. "|r") or "" end)
    elseif cmd == "use" then
        return clauses(function(b)
            if b == "13" then return "使用飾品 1（上）" end
            if b == "14" then return "使用飾品 2（下）" end
            if b == "10" then return "使用裝備：手（手套）" end
            if b == "15" then return "使用裝備：披風" end
            if b == "8" then return "使用裝備：靴子" end
            local id = b:match("^item:(%d+)")
            if id then return "使用 |cffffd200" .. (GetItemInfo(tonumber(id)) or ("物品 " .. id)) .. "|r" end
            return b ~= "" and ("使用 |cffffd200" .. b .. "|r") or ""
        end)
    elseif cmd == "castsequence" then
        return clauses(function(b)
            local reset = b:match("reset=(%S+)")
            local list = b:gsub("reset=%S+%s*", "")
            return "依序施放：|cffffd200" .. list:gsub("%s*,%s*", " → ") .. "|r" ..
                (reset and ("（" .. ResetText(reset) .. "時從頭開始）") or "")
        end)
    elseif cmd == "stopmacro" then
        return clauses(function() return "停在這裡，不做後面的動作" end)
    elseif cmd == "targetenemy" then
        return clauses(function() return "自動選最近的敵人" end)
    elseif cmd == "startattack" then
        return clauses(function() return "開始普通攻擊" end)
    elseif cmd == "stopcasting" then
        return "中斷自己正在施放的法術"
    elseif cmd == "petattack" then
        return clauses(function() return "寵物攻擊" end)
    elseif cmd == "script" or cmd == "run" then
        return "執行腳本（進階）"
    end
    return line
end

-- 一行巨集的代表圖示
local function LineIcon(line)
    if ns.NormalizeSlash then line = ns.NormalizeSlash(line) end
    local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
    if not cmd then return end
    cmd = cmd:lower()
    for clause in ((args or "") .. ";"):gmatch("([^;]*);") do
        local b = ns.trim((clause:gsub("%b[]", ""))):gsub("reset=%S+%s*", "")
        b = ns.trim((b:match("^([^,]*)") or ""):gsub("^!", ""))
        if b ~= "" then
            if cmd == "use" then
                if tonumber(b) then return GetInventoryItemTexture("player", tonumber(b)) end
                local id = b:match("^item:(%d+)")
                if id then return GetItemIcon(tonumber(id)) end
            end
            local _, _, tex = GetSpellInfo(b)
            if tex then return tex end
        end
    end
end

-- 積木區
local blockBg = Panel(P1)
blockBg:SetPoint("TOPLEFT", 180, -50)
blockBg:SetPoint("BOTTOMRIGHT", 0, 64)
blockBg:Hide()

local BROWS, BROW_H = 14, 22
local blockSF = CreateFrame("ScrollFrame", "SeqCastBlockScroll", blockBg, "FauxScrollFrameTemplate")
blockSF:SetPoint("TOPLEFT", 6, -6)
blockSF:SetPoint("BOTTOMRIGHT", -28, 6)
local bitems = {}
local brows = {}

local function SmallButton(parent, text, width)
    local b = CreateFrame("Button", NextName("SmallBtn"), parent, "UIPanelButtonTemplate")
    b:SetWidth(width)
    b:SetHeight(18)
    b:SetText(text)
    return b
end

local Commit, OpenLineDialog, RenderBlocks

-- 拖曳換位置：拖一行到別的行（插在那一行的位置）或區塊標題（放進那一段的最前面）；
--   拖區塊標題到同一類的另一段＝整段搬過去
local dragGhost = CreateFrame("Frame", nil, UIParent)
dragGhost:SetFrameStrata("TOOLTIP")
dragGhost:SetWidth(260)
dragGhost:SetHeight(20)
dragGhost:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
dragGhost:SetBackdropColor(0.1, 0.2, 0.4, 0.9)
dragGhost.text = dragGhost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
dragGhost.text:SetPoint("LEFT", 6, 0)
dragGhost.text:SetPoint("RIGHT", -6, 0)
dragGhost:Hide()
dragGhost:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / s + 14, y / s)
end)
local dragFrom

local function DropRow(src, target)
    -- 放到哪一列：可能是列本身，也可能是列上的小按鈕
    while target and not target.item and target.GetParent do target = target:GetParent() end
    local dst = target and target.item
    if not (src and dst) or dst == src or dst.type == "foot" then return end
    if src.type == "line" then
        local line = table.remove(blocks[src.bi].lines, src.li)
        if not line then return end
        if dst.type == "line" then
            local li = dst.li
            if dst.bi == src.bi and src.li < dst.li then li = li - 1 end
            table.insert(blocks[dst.bi].lines, li, line)
        else
            table.insert(blocks[dst.bi].lines, 1, line)
        end
    elseif src.type == "head" then
        local a = blocks[src.bi]
        local to = dst.bi
        if KIND_ORDER[a.kind] ~= KIND_ORDER[blocks[to].kind] then
            Print("只能跟同一類的區塊換位置（前置跟前置、步驟跟步驟、後置跟後置）。")
            return
        end
        table.remove(blocks, src.bi)
        table.insert(blocks, to, a)
    end
    Commit()
end

for i = 1, BROWS do
    local r = CreateFrame("Button", nil, blockBg)
    r:SetHeight(BROW_H)
    r:SetPoint("TOPLEFT", blockBg, "TOPLEFT", 6, -6 - (i - 1) * BROW_H)
    r:SetPoint("RIGHT", blockBg, "RIGHT", -28, 0)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", function(self)
        local it = self.item
        if not it or it.type == "foot" then return end
        dragFrom = it
        dragGhost.text:SetText(it.type == "line" and Describe(blocks[it.bi].lines[it.li]) or ("整段：" .. (self.text:GetText() or "")))
        dragGhost:Show()
        self:SetAlpha(0.4)
    end)
    r:SetScript("OnDragStop", function(self)
        self:SetAlpha(1)
        dragGhost:Hide()
        local src = dragFrom
        dragFrom = nil
        DropRow(src, GetMouseFocus())
    end)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetWidth(18)
    r.icon:SetHeight(18)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.b3 = SmallButton(r, "刪", 30)
    r.b3:SetPoint("RIGHT", -2, 0)
    r.b2 = SmallButton(r, "下", 30)
    r.b2:SetPoint("RIGHT", r.b3, "LEFT", -2, 0)
    r.b1 = SmallButton(r, "上", 30)
    r.b1:SetPoint("RIGHT", r.b2, "LEFT", -2, 0)
    -- 整段上下移（只在區塊標題列出現）
    r.b5 = SmallButton(r, "下", 30)
    r.b5:SetPoint("RIGHT", r.b1, "LEFT", -2, 0)
    r.b4 = SmallButton(r, "上", 30)
    r.b4:SetPoint("RIGHT", r.b5, "LEFT", -2, 0)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.text:SetPoint("RIGHT", r.b4, "LEFT", -4, 0)
    r.text:SetJustifyH("LEFT")
    r:SetScript("OnClick", function(self)
        local it = self.item
        if it and it.type == "line" then OpenLineDialog(it.bi, it.li) end
        if it and it.type == "head" and Ed.KindMenu then
            Ed.KindMenu(self, function(kind)
                blocks[it.bi].kind = kind
                -- 改種類後重新排（前置一定在前面、@post 在最後）
                blocks = TextToBlocks(BlocksToText(blocks))
                Commit()
            end)
        end
    end)
    r:SetScript("OnEnter", function(self)
        local it = self.item
        if not it then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if it.type == "line" then
            GameTooltip:SetText("點一下修改這一行")
            GameTooltip:AddLine("原始巨集：" .. blocks[it.bi].lines[it.li], 0.7, 0.7, 0.7, true)
        elseif it.type == "head" then
            local info = KIND_INFO[blocks[it.bi].kind] or KIND_INFO.step
            GameTooltip:SetText(info[1])
            GameTooltip:AddLine(info[2], 1, 1, 1, true)
            GameTooltip:AddLine("點這一列：改成別的種類", 0.4, 0.8, 1)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    brows[i] = r
end

local function BuildItems()
    wipe(bitems)
    local stepNo = 0
    local hasPre, hasPost = false, false
    for bi, b in ipairs(blocks) do
        if b.kind == "step" or b.kind == "confirm" then stepNo = stepNo + 1 end
        if b.kind == "pre" then hasPre = true end
        if b.kind == "post" then hasPost = true end
        bitems[#bitems + 1] = { type = "head", bi = bi, no = stepNo }
        for li in ipairs(b.lines) do bitems[#bitems + 1] = { type = "line", bi = bi, li = li } end
    end
    bitems[#bitems + 1] = { type = "foot", hasPre = hasPre, hasPost = hasPost }
end

function RenderBlocks()
    FauxScrollFrame_Update(blockSF, #bitems, BROWS, BROW_H)
    local offset = FauxScrollFrame_GetOffset(blockSF)
    for i = 1, BROWS do
        local r = brows[i]
        local it = bitems[i + offset]
        r.item = it
        if not it then
            r:Hide()
        else
            r:Show()
            r.b1:Show(); r.b2:Show(); r.b3:Show()
            r.b1:SetWidth(30); r.b2:SetWidth(30); r.b3:SetWidth(30)
            r.b4:Hide(); r.b5:Hide()
            if it.type == "head" then
                local b = blocks[it.bi]
                -- 整段上下對調（只跟同一類對調：前置跟前置、步驟跟步驟、後置跟後置）
                local function Swap(dir)
                    local j = it.bi + dir
                    local x, y = blocks[it.bi], blocks[j]
                    if y and KIND_ORDER[x.kind] == KIND_ORDER[y.kind] then
                        blocks[it.bi], blocks[j] = y, x
                        Commit()
                    end
                end
                r.b4:SetText("上"); r.b5:SetText("下")
                r.b4:SetScript("OnClick", function() Swap(-1) end)
                r.b5:SetScript("OnClick", function() Swap(1) end)
                r.b4:Show(); r.b5:Show()
                r.bg:SetTexture(0.2, 0.3, 0.6, 0.45)
                r.icon:Hide()
                local label = (KIND_INFO[b.kind] or KIND_INFO.step)[1]
                if b.kind == "step" or b.kind == "confirm" then label = format("第 %d 步-", it.no) .. label end
                if b.kind == "confirm" or b.kind == "preconfirm" or b.kind == "postconfirm" then
                    r.bg:SetTexture(0.55, 0.35, 0.1, 0.45)   -- 放出才換：橘色
                elseif b.kind == "prestep" or b.kind == "poststep" then
                    r.bg:SetTexture(0.2, 0.5, 0.3, 0.45)     -- 輪流：綠色
                end
                r.text:SetText("|cffffd200" .. label .. "|r")
                if b.kind == "step" or b.kind == "confirm" then
                    -- 複製這一步：在它後面多一個一模一樣的步驟（用來調整技能在輪轉裡出現的次數）
                    r.b1:SetText("複製"); r.b1:SetWidth(40)
                    r.b1:SetScript("OnClick", function()
                        local copy = { kind = blocks[it.bi].kind, lines = {} }
                        for li, l in ipairs(blocks[it.bi].lines) do copy.lines[li] = l end
                        table.insert(blocks, it.bi + 1, copy)
                        Commit()
                    end)
                else
                    r.b1:Hide()
                end
                r.b2:SetText("加一行"); r.b2:SetWidth(54)
                r.b3:SetText("刪整段"); r.b3:SetWidth(54)
                r.b2:SetScript("OnClick", function() OpenLineDialog(it.bi, nil) end)
                r.b3:SetScript("OnClick", function()
                    table.remove(blocks, it.bi)
                    Commit()
                end)
            elseif it.type == "line" then
                local line = blocks[it.bi].lines[it.li]
                r.bg:SetTexture(0, 0, 0, 0)
                local tex = LineIcon(line)
                if tex then r.icon:SetTexture(tex); r.icon:Show() else r.icon:Hide() end
                r.text:SetText(Describe(line))
                r.b1:SetText("上"); r.b2:SetText("下"); r.b3:SetText("刪")
                r.b1:SetScript("OnClick", function()
                    local ls = blocks[it.bi].lines
                    if it.li > 1 then ls[it.li], ls[it.li - 1] = ls[it.li - 1], ls[it.li]; Commit() end
                end)
                r.b2:SetScript("OnClick", function()
                    local ls = blocks[it.bi].lines
                    if it.li < #ls then ls[it.li], ls[it.li + 1] = ls[it.li + 1], ls[it.li]; Commit() end
                end)
                r.b3:SetScript("OnClick", function()
                    table.remove(blocks[it.bi].lines, it.li)
                    Commit()
                end)
            else -- foot：新增區塊（先問要哪一種 @）
                r.bg:SetTexture(0, 0, 0, 0)
                r.icon:Hide()
                r.text:SetText("|cff888888點右邊「＋新增」選擇要加哪一種|r")
                r.b1:Hide(); r.b2:Hide()
                r.b3:SetText("＋新增…"); r.b3:SetWidth(84)
                r.b3:SetScript("OnClick", function(self)
                    Ed.KindMenu(self, function(kind)
                        -- 前置和 @post 每種只有一段：已經有就直接加一行進去
                        if kind ~= "step" and kind ~= "confirm" then
                            for bi, b in ipairs(blocks) do
                                if b.kind == kind then OpenLineDialog(bi, nil) return end
                            end
                        end
                        local pos
                        if KIND_ORDER[kind] == 1 then
                            pos = 1
                            for bi, b in ipairs(blocks) do if KIND_ORDER[b.kind] == 1 then pos = bi + 1 end end
                        elseif KIND_ORDER[kind] == 3 then
                            pos = #blocks + 1
                        else
                            pos = #blocks + 1
                            for bi, b in ipairs(blocks) do if b.kind == "post" then pos = bi break end end
                        end
                        table.insert(blocks, pos, { kind = kind, lines = {} })
                        Commit()
                        OpenLineDialog(pos, nil)
                    end, true)
                end)
            end
        end
    end
end
blockSF:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, BROW_H, RenderBlocks)
end)

-- 修改後寫回文字框，並在「儲存」按鈕加上 * 提醒
function Commit()
    eb:SetText(BlocksToText(blocks))
    bSave:SetText("儲存並套用 *")
    BuildItems()
    RenderBlocks()
end

function Ed.BlockLoad()
    blocks = TextToBlocks(eb:GetText())
    BuildItems()
    RenderBlocks()
end

------------------------------------------------------------
-- 「加一行／修改」對話框：用選單挑動作與條件，自動產生巨集
------------------------------------------------------------
local ACTIONS = {
    { key = "cast", label = "施放技能", spell = true },
    { key = "use13", label = "使用飾品 1（上）" },
    { key = "use14", label = "使用飾品 2（下）" },
    { key = "use10", label = "使用裝備：手（手套）" },
    { key = "use15", label = "使用裝備：披風" },
    { key = "use8", label = "使用裝備：靴子" },
    { key = "startattack", label = "開始普通攻擊" },
    { key = "target", label = "沒目標時自動選敵人" },
    { key = "stopchan", label = "引導中不打斷（放在最前面）" },
    { key = "stopcast", label = "中斷自己正在施放的法術" },
    { key = "petattack", label = "寵物攻擊" },
    { key = "castsequence", label = "連續施法（好幾個技能依序，放出才換下一個）" },
    { key = "castrandom", label = "隨機施法（好幾個技能隨機放一個）" },
    { key = "custom", label = "自訂（直接寫巨集文字）" },
}
-- 一行放好幾個技能的動作
local MULTI = { castsequence = true, castrandom = true }
-- 連續施法的「什麼時候回到第一個」
local RESETS = {
    { "不重置（一直依序）", nil }, { "換目標時", "target" }, { "脫離戰鬥時", "combat" },
    { "換目標或脫離戰鬥", "target/combat" }, { "3 秒沒按", "3" }, { "5 秒沒按", "5" }, { "10 秒沒按", "10" },
    { "20 秒沒按", "20" }, { "30 秒沒按", "30" }, { "按住 Shift 時", "shift" }, { "按住 Alt 時", "alt" }, { "按住 Ctrl 時", "ctrl" },
}
local function ResetLabel(r)
    for _, x in ipairs(RESETS) do if x[2] == r then return x[1] end end
    return r and ("reset=" .. r) or "不重置"
end
-- 「A，B、C」→「A, B, C」
local function SpellListText(s)
    local out = {}
    for sp in ((s or ""):gsub("，", ","):gsub("、", ",") .. ","):gmatch("([^,]*),") do
        sp = ns.trim(sp)
        if sp ~= "" then out[#out + 1] = sp end
    end
    return table.concat(out, ", ")
end
-- 條件組（「什麼時候」）：每一組 [a,b,c] 裡的條件全部成立才算；多組時由上往下，第一組符合的就用
local CG = {}
CG.CATS = {
    { label = "對誰放（擇一）", excl = true,
        { "目前目標（不選也是對目標）", "@target" },
        { "滑鼠指向的單位", "@mouseover" }, { "專注目標", "@focus" }, { "自己", "@player" },
        { "目標的目標", "@targettarget" }, { "寵物", "@pet" },
        { "上次施放的目標（大地之盾、信標）", "@last" } },
    { label = "目標狀態",
        { "是敵人", "harm" }, { "是友方", "help" }, { "活著", "nodead" }, { "已死亡", "dead" },
        { "存在", "exists" }, { "不存在", "noexists" } },
    { label = "我的狀態",
        { "戰鬥中", "combat" }, { "非戰鬥", "nocombat" }, { "正在引導", "channeling" }, { "沒在引導", "nochanneling" },
        { "潛行中", "stealth" }, { "騎乘中", "mounted" }, { "有寵物", "pet" }, { "沒有寵物", "nopet" }, { "在隊伍中", "group" } },
    { label = "按鍵",
        { "按住 Shift", "mod:shift" }, { "按住 Alt", "mod:alt" }, { "按住 Ctrl", "mod:ctrl" }, { "沒按修飾鍵", "nomod" },
        { "右鍵點擊（點面板圖示時）", "button:2" } },
    { label = "姿態／天賦",
        { "姿態/形態 1", "stance:1" }, { "姿態/形態 2", "stance:2" }, { "姿態/形態 3", "stance:3" },
        { "第 1 套天賦", "spec:1" }, { "第 2 套天賦", "spec:2" } },
}
-- 互相矛盾的條件：勾一個就拿掉另一個
CG.OPP = {
    harm = "help", help = "harm", nodead = "dead", dead = "nodead", exists = "noexists", noexists = "exists",
    combat = "nocombat", nocombat = "combat", channeling = "nochanneling", nochanneling = "channeling",
    pet = "nopet", nopet = "pet",
}
CG.PRESETS = {
    { "沒有條件（一定做）", {} },
    { "目標是活著的敵人", { { "harm", "nodead" } } },
    { "治療：滑鼠指向 ＞ 目標 ＞ 自己", { { "@mouseover", "help", "nodead" }, { "help", "nodead" }, { "@player" } } },
    { "打斷：專注目標 ＞ 目標", { { "@focus", "harm", "nodead" }, { "harm", "nodead" } } },
    { "滑鼠指向的敵人 ＞ 目標", { { "@mouseover", "harm", "nodead" }, { "harm", "nodead" } } },
    { "戰鬥中才做", { { "combat" } } },
    { "沒按修飾鍵 且 目標是敵人", { { "nomod", "harm" } } },
    { "上次的目標；Shift＋按＝換人並記住；右鍵點＝這次對目前目標（不記住）", { { "button:2", "help", "nodead" },
        { "mod:shift", "@mouseover", "help", "nodead" }, { "mod:shift", "help", "nodead" }, { "@last", "help", "nodead" }, { "help", "nodead" } } },
}

function CG.FromCond(c)
    local groups = {}
    for inner in (c or ""):gmatch("%[(.-)%]") do
        local g = {}
        for tok in (inner .. ","):gmatch("([^,]*),") do
            tok = ns.trim(tok)
            if tok ~= "" then g[#g + 1] = tok end
        end
        groups[#groups + 1] = g
    end
    return groups
end

function CG.ToCond(groups)
    local out = {}
    for _, g in ipairs(groups or {}) do out[#out + 1] = "[" .. table.concat(g, ",") .. "]" end
    return table.concat(out)
end

function CG.Copy(groups)
    local out = {}
    for i, g in ipairs(groups) do
        out[i] = {}
        for j, t in ipairs(g) do out[i][j] = t end
    end
    return out
end

function CG.Has(g, tok)
    for _, t in ipairs(g) do if t == tok then return true end end
end

local function RemoveTok(g, tok)
    for i = #g, 1, -1 do if g[i] == tok then table.remove(g, i) end end
end

function CG.Toggle(g, tok, excl)
    if CG.Has(g, tok) then
        RemoveTok(g, tok)
        return
    end
    for _, t in ipairs(excl or {}) do RemoveTok(g, t) end
    if CG.OPP[tok] then RemoveTok(g, CG.OPP[tok]) end
    -- 「對誰放」固定放在最前面（巨集語法習慣）
    if tok:sub(1, 1) == "@" then table.insert(g, 1, tok) else g[#g + 1] = tok end
end

local function BuildLine(act, cond, spell, reset)
    local c = cond ~= "" and (cond .. " ") or ""
    if act == "cast" then return "/cast " .. c .. (spell or "")
    elseif act == "castsequence" then
        return "/castsequence " .. c .. (reset and ("reset=" .. reset .. " ") or "") .. SpellListText(spell)
    elseif act == "castrandom" then return "/castrandom " .. c .. SpellListText(spell)
    elseif act == "use13" then return "/use " .. c .. "13"
    elseif act == "use14" then return "/use " .. c .. "14"
    elseif act == "use10" then return "/use " .. c .. "10"
    elseif act == "use15" then return "/use " .. c .. "15"
    elseif act == "use8" then return "/use " .. c .. "8"
    elseif act == "startattack" then return "/startattack" .. (cond ~= "" and (" " .. cond) or "")
    elseif act == "target" then return "/targetenemy [noharm][dead]"
    elseif act == "stopchan" then return "/stopmacro [channeling]"
    elseif act == "stopcast" then return "/stopcasting"
    elseif act == "petattack" then return "/petattack" .. (cond ~= "" and (" " .. cond) or "")
    end
end

local function ParseSimple(line)
    -- 連續施法／隨機施法：/castsequence [條件] reset=x A, B, C
    line = ns.NormalizeSlash and ns.NormalizeSlash(line) or line
    local mcmd, mrest = line:match("^/(castsequence)%s+(.*)$")
    if not mcmd then mcmd, mrest = line:match("^/(castrandom)%s+(.*)$") end
    if mcmd then
        local conds = {}
        for br in mrest:gmatch("%b[]") do conds[#conds + 1] = br end
        local cond = table.concat(conds)
        local body = ns.trim((mrest:gsub("%b[]", "")))
        local reset = body:match("^reset=(%S+)")
        body = ns.trim((body:gsub("^reset=%S+", "")))
        return mcmd, cond, body, reset
    end
    -- 可以有好幾組條件：/cast [a][b,c] 技能
    local c, s = line:match("^/cast%s+(%[.*%])%s*([^;%[%]]+)$")
    if not c then
        s = line:match("^/cast%s+([^;%[%]]+)$")
        c = ""
    end
    if s then return "cast", c, ns.trim(s) end
    local c2, slot = line:match("^/use%s+(%[.*%])%s*(%d+)$")
    if not c2 then
        slot = line:match("^/use%s+(%d+)$")
        c2 = ""
    end
    -- 飾品 13／14、手 10、披風 15、靴子 8
    if slot == "13" or slot == "14" or slot == "10" or slot == "15" or slot == "8" then return "use" .. slot, c2 end
    if line == "/targetenemy [noharm][dead]" then return "target", "" end
    if line == "/stopmacro [channeling]" then return "stopchan", "" end
    if line == "/stopcasting" then return "stopcast", "" end
    local c3 = line:match("^/startattack%s*(.*)$")
    if c3 then return "startattack", ns.trim(c3) end
    local c4 = line:match("^/petattack%s*(.*)$")
    if c4 then return "petattack", ns.trim(c4) end
    return "custom", ""
end

local dlg = CreateFrame("Frame", "SeqCastLineDialog", E)
dlg:SetWidth(460)
dlg:SetHeight(390)
dlg:SetPoint("CENTER", E, "CENTER", 0, 0)
dlg:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
dlg:SetFrameStrata("DIALOG")
dlg:SetToplevel(true)
dlg:EnableMouse(true)
dlg:Hide()

local dTitle = Label(dlg, "加一行", "GameFontNormalLarge")
dTitle:SetPoint("TOP", 0, -18)

local dActL = Label(dlg, "要做什麼：", "GameFontHighlight")
dActL:SetPoint("TOPLEFT", 24, -50)
local dActB = Button(dlg, "", 230, nil)
dActB:SetPoint("LEFT", dActL, "RIGHT", 10, 0)

local dSpellL = Label(dlg, "技能名稱：", "GameFontHighlight")
dSpellL:SetPoint("TOPLEFT", 24, -82)
local dSpell = Input(dlg, 200)
dSpell:SetPoint("LEFT", dSpellL, "RIGHT", 16, 0)
local dSpellTip = Label(dlg, "游標在框內時，Shift+點法術書", "GameFontDisableSmall")
dSpellTip:SetPoint("TOPLEFT", dSpell, "BOTTOMLEFT", -4, -2)
-- 連續施法：什麼時候回到第一個技能
local dResetB = Button(dlg, "", 120, nil)
dResetB:SetPoint("LEFT", dSpell, "RIGHT", 8, 0)
dResetB:Hide()

local dCondL = Label(dlg, "什麼時候（由上往下，第一組符合的就用）：", "GameFontHighlight")
dCondL:SetPoint("TOPLEFT", 24, -124)
local dQuick = Button(dlg, "快速套用...", 96, nil)
dQuick:SetPoint("TOPRIGHT", dlg, "TOPRIGHT", -22, -118)

-- 條件組列表（最多 4 組）：每列＝ 1. 說明 [改][上][下][刪]
CG.rows = {}
for i = 1, 4 do
    local row = CreateFrame("Button", nil, dlg)
    row:SetHeight(22)
    row:SetPoint("TOPLEFT", dlg, "TOPLEFT", 26, -146 - (i - 1) * 24)
    row:SetPoint("RIGHT", dlg, "RIGHT", -22, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 4, 0)
    row.text:SetPoint("RIGHT", -134, 0)
    row.text:SetJustifyH("LEFT")
    row.del = SmallButton(row, "刪", 30)
    row.del:SetPoint("RIGHT", 0, 0)
    row.down = SmallButton(row, "下", 30)
    row.down:SetPoint("RIGHT", row.del, "LEFT", -2, 0)
    row.up = SmallButton(row, "上", 30)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
    row.edit = SmallButton(row, "改", 30)
    row.edit:SetPoint("RIGHT", row.up, "LEFT", -2, 0)
    row.index = i
    CG.rows[i] = row
end
local dAddGroup = Button(dlg, "＋新增一組條件", 130, nil)
dAddGroup:SetPoint("TOPLEFT", dlg, "TOPLEFT", 26, -146 - 4 * 24 - 2)
local dGroupTip = Label(dlg, "同一組裡的條件要「全部成立」；按「改」勾選條件（可複選）。", "GameFontDisableSmall")
dGroupTip:SetPoint("LEFT", dAddGroup, "RIGHT", 8, 0)

local dRawL = Label(dlg, "巨集文字：", "GameFontDisable")
dRawL:SetPoint("TOPLEFT", 24, -282)
local dRaw = Input(dlg, 320)
dRaw:SetPoint("LEFT", dRawL, "RIGHT", 16, 0)

local dDesc = Label(dlg, "", "GameFontHighlightSmall")
dDesc:SetPoint("TOPLEFT", 24, -306)
dDesc:SetWidth(410)

local dOK = Button(dlg, "確定", 90, nil)
dOK:SetPoint("BOTTOMRIGHT", dlg, "BOTTOM", -6, 18)
local dCancel = Button(dlg, "取消", 90, function() dlg:Hide() end)
dCancel:SetPoint("BOTTOMLEFT", dlg, "BOTTOM", 6, 18)

local dState = {}
local dSpellFocused = false
dSpell:SetScript("OnEditFocusGained", function() dSpellFocused = true end)
dSpell:SetScript("OnEditFocusLost", function() dSpellFocused = false end)

local function ActLabel(k)
    for _, a in ipairs(ACTIONS) do if a.key == k then return a.label end end
    return k
end
local function DlgRefresh(regen)
    dActB:SetText(ActLabel(dState.act))
    local multi = MULTI[dState.act]
    local isCast = dState.act == "cast" or multi
    if isCast then dSpell:Show(); dSpellL:Show(); dSpellTip:Show() else dSpell:Hide(); dSpellL:Hide(); dSpellTip:Hide() end
    dSpellL:SetText(multi and "技能（好幾個）：" or "技能名稱：")
    dSpellTip:SetText(multi and "用逗號分開；Shift+點法術書＝再加一個" or "游標在框內時，Shift+點法術書")
    if dState.act == "castsequence" then
        dResetB:SetText("重來：" .. ResetLabel(dState.reset))
        dResetB:Show()
    else
        dResetB:Hide()
    end
    local noCond = dState.act == "target" or dState.act == "stopchan" or dState.act == "stopcast" or dState.act == "custom"
    local groups = dState.groups or {}
    -- 條件組列表
    for i, row in ipairs(CG.rows) do
        local g = groups[i]
        if g and not noCond then
            local txt = (#g == 0) and "任何情況" or CondText(table.concat(g, ","))
            row.text:SetText(format("|cffffd200%d.|r %s", i, txt))
            row:Show()
            if i > 1 then row.up:Enable() else row.up:Disable() end
            if i < #groups then row.down:Enable() else row.down:Disable() end
        else
            row:Hide()
        end
    end
    if noCond then
        dCondL:SetText("什麼時候：|cff888888（這個動作不用設定）|r")
        dQuick:Hide(); dAddGroup:Hide(); dGroupTip:Hide()
    else
        dCondL:SetText("什麼時候（由上往下，第一組符合的就用）：")
        dQuick:Show(); dGroupTip:Show()
        if #groups < 4 then dAddGroup:Show() else dAddGroup:Hide() end
        if #groups == 0 then dGroupTip:SetText("沒有條件＝一定做。按「＋新增一組條件」加條件。") else
            dGroupTip:SetText("同一組裡的條件要「全部成立」；按「改」勾選條件（可複選）。") end
    end
    dState.cond = CG.ToCond(groups)
    if regen and dState.act ~= "custom" then
        dRaw:SetText(BuildLine(dState.act, dState.cond, ns.trim(dSpell:GetText() or ""), dState.reset) or "")
    end
    dDesc:SetText("說明：" .. Describe(dRaw:GetText() or ""))
end

dSpell:SetScript("OnTextChanged", function() if dlg:IsShown() then DlgRefresh(true) end end)
dRaw:SetScript("OnTextChanged", function() if dlg:IsShown() then dDesc:SetText("說明：" .. Describe(dRaw:GetText() or "")) end end)

local dMenuFrame = CreateFrame("Frame", "SeqCastLineMenu", UIParent, "UIDropDownMenuTemplate")
dResetB:SetScript("OnClick", function(self)
    local menu = { { text = "什麼時候回到第一個技能", isTitle = true, notCheckable = true } }
    for _, x in ipairs(RESETS) do
        local v = x[2]
        menu[#menu + 1] = { text = x[1], checked = (dState.reset == v), func = function()
            dState.reset = v
            DlgRefresh(true)
        end }
    end
    EasyMenu(menu, dMenuFrame, self, 0, 0, "MENU")
end)
dActB:SetScript("OnClick", function(self)
    local menu = { { text = "要做什麼", isTitle = true, notCheckable = true } }
    for _, a in ipairs(ACTIONS) do
        local k = a.key
        menu[#menu + 1] = { text = a.label, notCheckable = true, func = function()
            dState.act = k
            DlgRefresh(true)
            if k == "castsequence" and dState.reset == nil then dState.reset = "combat" DlgRefresh(true) end
            if k == "cast" or MULTI[k] then dSpell:SetFocus() elseif k == "custom" then dRaw:SetFocus() end
        end }
    end
    EasyMenu(menu, dMenuFrame, self, 0, 0, "MENU")
end)
-- 某一組的條件選單：分類子選單，可以複選（點了不會關閉）
function CG.Menu(anchor, gi)
    local g = dState.groups[gi]
    if not g then return end
    local menu = { { text = format("第 %d 組：勾選的條件要全部成立", gi), isTitle = true, notCheckable = true } }
    for _, cat in ipairs(CG.CATS) do
        local sub = {}
        local excl
        if cat.excl then
            excl = {}
            for _, it in ipairs(cat) do excl[#excl + 1] = it[2] end
        end
        for _, it in ipairs(cat) do
            local tok = it[2]
            sub[#sub + 1] = {
                text = it[1], checked = CG.Has(g, tok) and true or false, isNotRadio = true, keepShownOnClick = true,
                func = function()
                    CG.Toggle(g, tok, excl)
                    DlgRefresh(true)
                end,
            }
        end
        menu[#menu + 1] = { text = cat.label, notCheckable = true, hasArrow = true, menuList = sub }
    end
    menu[#menu + 1] = { text = "清空這一組（＝任何情況）", notCheckable = true, func = function()
        wipe(g)
        DlgRefresh(true)
    end }
    EasyMenu(menu, dMenuFrame, anchor, 0, 0, "MENU")
end

for i, row in ipairs(CG.rows) do
    local function edit(self) CG.Menu(self, i) end
    row:SetScript("OnClick", edit)
    row.edit:SetScript("OnClick", edit)
    row.up:SetScript("OnClick", function()
        local gs = dState.groups
        if i > 1 then gs[i], gs[i - 1] = gs[i - 1], gs[i]; DlgRefresh(true) end
    end)
    row.down:SetScript("OnClick", function()
        local gs = dState.groups
        if i < #gs then gs[i], gs[i + 1] = gs[i + 1], gs[i]; DlgRefresh(true) end
    end)
    row.del:SetScript("OnClick", function()
        table.remove(dState.groups, i)
        DlgRefresh(true)
    end)
end

dAddGroup:SetScript("OnClick", function(self)
    dState.groups = dState.groups or {}
    if #dState.groups >= 4 then return end
    dState.groups[#dState.groups + 1] = {}
    DlgRefresh(true)
    CG.Menu(self, #dState.groups)
end)

dQuick:SetScript("OnClick", function(self)
    local menu = { { text = "快速套用（會取代目前的條件）", isTitle = true, notCheckable = true } }
    for _, p in ipairs(CG.PRESETS) do
        local groups = p[2]
        menu[#menu + 1] = { text = p[1], notCheckable = true, func = function()
            dState.groups = CG.Copy(groups)
            DlgRefresh(true)
        end }
    end
    EasyMenu(menu, dMenuFrame, self, 0, 0, "MENU")
end)

dOK:SetScript("OnClick", function()
    local line = ns.trim(dRaw:GetText() or "")
    if line == "" then
        Print("這一行是空的。")
        return
    end
    if not line:find("^/") then line = "/" .. line end
    local b = blocks[dState.bi]
    if b then
        if dState.li then b.lines[dState.li] = line else table.insert(b.lines, line) end
    end
    dlg:Hide()
    Commit()
end)

function OpenLineDialog(bi, li)
    dState.bi, dState.li = bi, li
    local line = li and blocks[bi] and blocks[bi].lines[li]
    if line then
        dTitle:SetText("修改這一行")
        local act, cond, spell, reset = ParseSimple(line)
        dState.act = act
        dState.reset = reset
        dState.groups = CG.FromCond(cond or "")
        dSpell:SetText(spell or "")
        dRaw:SetText(line)
    else
        dTitle:SetText("加一行")
        dState.act = "cast"
        dState.reset = nil
        dState.groups = { { "harm", "nodead" } }
        dSpell:SetText("")
        dRaw:SetText("")
    end
    dlg:Show()
    DlgRefresh(not line)
    if dState.act == "cast" then dSpell:SetFocus() end
end

-- 對話框的技能框有焦點時，Shift+點法術書 → 填入技能名稱
hooksecurefunc("ChatEdit_InsertLink", function(link)
    if dSpellFocused and dlg:IsShown() and type(link) == "string" then
        local name = link:match("%[(.-)%]")
        if name then
            -- 好幾個技能的動作：Shift+點＝再加一個；一般施放：取代
            local cur = ns.trim(dSpell:GetText() or "")
            if MULTI[dState.act] and cur ~= "" then dSpell:SetText(cur .. ", " .. name) else dSpell:SetText(name) end
        end
    end
end)

------------------------------------------------------------
-- 模式切換：簡易（積木）／進階（文字）
------------------------------------------------------------
local bMode
local SIMPLE_HELP = "點一行就能修改；按住拖曳可以換位置（拖到別段也可以）；「刪」刪掉那一行、「刪整段」刪掉整個區塊。\n" ..
    "標題列的「上／下」整段對調；點標題改種類。|cffff6060一次按鍵只會放一個技能；冷卻中的技能那一行會把整下吃掉，後面都不放。|r\n" ..
    "所以有冷卻的技能不要放在「每次先做」：拆成獨立的序列（冷卻好就亮），或寫成 [mod:shift] 火焰衝擊; 火球術。"
local TEXT_HELP = "每行＝一個步驟（每按一次執行下一步），或用 @pre / @step / @post 分段；@confirm＝這一步要放出去才算（沒放出去下一輪補放）。\n" ..
    "游標在編輯框內時，Shift+點擊法術書的技能可直接插入技能名稱。"

function Ed.ApplyMode()
    local simple = (SeqCastDB.editMode or "simple") == "simple"
    if simple then
        eb:ClearFocus() -- 文字框要隱藏了，不能留著鍵盤焦點
        textBg:Hide()
        blockBg:Show()
        bInsert:Hide()
        seqHelp:SetText(SIMPLE_HELP)
        bMode:SetText("進階：文字模式")
        Ed.BlockLoad()
    else
        blockBg:Hide()
        textBg:Show()
        bInsert:Show()
        seqHelp:SetText(TEXT_HELP)
        bMode:SetText("簡易：積木模式")
    end
end

-- 換技能方式：每按一下換（輪轉）／放出才換（castsequence）
local bSeqMode = Button(P1, "", 172, function()
    if not selected then
        Print("請先儲存序列。")
        return
    end
    if InCombatLockdown() then
        Print("戰鬥中無法切換。")
        return
    end
    local d = SeqCastDB.seqs[selected]
    ns.SetSequenceMode(selected, (d and d.mode == "seq") and "rot" or "seq")
    Ed.UpdateGroupButton()
    Print(SeqCastDB.seqs[selected].mode == "seq"
        and "已切換成「放出才換」：技能真的放出來才換下一個；輪到的技能冷卻中時會等它。"
        or "已切換成「每按一下換」：冷卻中不會卡住，請連按。")
end)
bSeqMode:SetPoint("BOTTOMRIGHT", P1, "BOTTOMRIGHT", 0, 30)
bSeqMode:Hide() -- 已由 @confirm（確認步驟）取代：每一步自己決定「按一下換」或「放出才換」
bSeqMode:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("換下一個技能的方式")
    GameTooltip:AddLine("每按一下換：每按一次就輪到下一步。冷卻中的技能不會卡住，但按太快可能跳過。請連按。", 1, 1, 1, true)
    GameTooltip:AddLine("放出才換：技能真的施放成功才換下一個（遊戲內建 castsequence）。不會跳過，但輪到的技能冷卻中時會等它；換目標或脫離戰鬥會從頭開始。", 1, 1, 1, true)
    GameTooltip:AddLine("適合：放出才換＝沒有冷卻的填充技能（例如火球、寒冰箭、暗影箭）；每按一下換＝冷卻技能多的職業（懲戒、DK、戰士）。", 0.6, 0.8, 1, true)
    GameTooltip:Show()
end)
bSeqMode:SetScript("OnLeave", function() GameTooltip:Hide() end)
Ed.bSeqMode = nil

------------------------------------------------------------
-- 「亮燈條件」對話框：自己決定按鍵面板這一行什麼時候亮
-- 用 do ... end 包起來：Lua 一個檔案最多 200 個 local，區塊結束後這些 local 就釋放
------------------------------------------------------------
do
local rd = CreateFrame("Frame", "SeqCastRuleDialog", E)
rd:SetWidth(640)
rd:SetHeight(560)
rd:SetPoint("CENTER", E, "CENTER", 0, 0)
rd:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
rd:SetFrameStrata("DIALOG")
rd:SetToplevel(true)
rd:EnableMouse(true)
rd:Hide()

-- 對話框關掉時放掉輸入框焦點（不然 Enter 會被看不見的框吃掉）
local function ReleaseFocus()
    local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if f and f.ClearFocus then f:ClearFocus() end
end
rd:SetScript("OnHide", ReleaseFocus)
dlg:SetScript("OnHide", ReleaseFocus)

local rdTitle = Label(rd, "亮燈條件", "GameFontNormalLarge")
rdTitle:SetPoint("TOP", 0, -18)

local function RCheck(text, y, x)
    local name = NextName("RChk")
    local cb = CreateFrame("CheckButton", name, rd, "OptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x or 20, y)
    cb.text = _G[name .. "Text"]
    cb.text:SetText(text)
    -- 原版模板的點擊範圍往右延伸 100 像素，會蓋住後面的輸入框；縮到只到文字結尾
    cb:SetHitRectInsets(0, -(cb.text:GetStringWidth() + 4), 0, 0)
    return cb
end
local function RInput(width, anchor, dx)
    local e = Input(rd, width + 10)
    e:SetPoint("LEFT", anchor, "RIGHT", (dx or 8) + 4, 0)
    e:SetFrameLevel(rd:GetFrameLevel() + 5) -- 放在勾選框上層，點得到
    return e
end
local function RLabel(text, anchor, dx)
    local l = Label(rd, text, "GameFontHighlightSmall")
    l:SetPoint("LEFT", anchor, "RIGHT", dx or 4, 0)
    return l
end

local Y0, DY = -46, -27
local C2, C3 = 320, 470   -- 第二、三欄的位置（視窗加寬，避免按鈕、文字擠在一起）
local cCD = RCheck("|cff66ccff藍色冷卻提示|r（不讓主輸出變暗、不排進「接下來」）", Y0)
local cReady = RCheck("技能可用（冷卻好了）：", Y0 + DY)
local iReady = RInput(150, cReady.text)
local cKick = RCheck("目標／專注正在施放「可以打斷」的法術", Y0 + DY * 2)
-- 一鍵：打勾「可以打斷」＋「技能可用」填入所有職業的打斷技能（學會哪個就看哪個的冷卻）
local bAllKick = Button(rd, "填入所有職業打斷技能", 150, nil)
bAllKick:SetHeight(20)
bAllKick:SetPoint("LEFT", cKick.text, "RIGHT", 12, 0)
local cMiss = RCheck("目標身上沒有：", Y0 + DY * 3)
local iMiss = RInput(170, cMiss.text)
local cMine = RCheck("只算我上的", Y0 + DY * 4, 44)
local lRef1 = RLabel("剩不到", cMine.text, 10)
local iRef = RInput(30, lRef1, 8)
local lRef2 = RLabel("秒也算沒有；少於", iRef, 4)
local iDebSt = RInput(26, lRef2, 8) -- 層數不夠也算沒有（破甲攻擊 5 層）；空白＝不看層數
RLabel("層也算", iDebSt, 4)
local cNoBuff = RCheck("我身上沒有：", Y0 + DY * 5)
local iNoBuff = RInput(180, cNoBuff.text)
local cHasBuff = RCheck("我身上有（觸發）：", Y0 + DY * 6)
local iHasBuff = RInput(130, cHasBuff.text)
local lSt1 = RLabel("至少", iHasBuff, 6)
local iStacks = RInput(26, lSt1, 8)
RLabel("層", iStacks, 4)
local cHp = RCheck("目標血量在", Y0 + DY * 7)
local iHp = RInput(34, cHp.text)
RLabel("% 以下", iHp, 4)
local cMana = RCheck("我的魔力在", Y0 + DY * 7, C2)
local iMana = RInput(34, cMana.text)
RLabel("% 以下", iMana, 4)
local cPower = RCheck("怒氣／能量／符能至少", Y0 + DY * 8)
local iPower = RInput(40, cPower.text)
local cCombo = RCheck("連擊點至少", Y0 + DY * 8, C2)
local iCombo = RInput(26, cCombo.text)
local cBoss = RCheck("目標是首領", Y0 + DY * 9)
local cCombat = RCheck("只在戰鬥中", Y0 + DY * 9, C2)
local cShowBar = RCheck("面板顯示進度條", Y0 + DY * 9, C3) -- 存在序列上（noBar），不算亮燈條件
local cLast = RCheck("上次目標身上我的 buff 沒了，或剩不到", Y0 + DY * 10)
local iLastRef = RInput(36, cLast.text)
local lLast1 = RLabel("秒、少於", iLastRef, 4)
local iLastSt = RInput(26, lLast1, 8)
RLabel("層", iLastSt, 4)

-- 進度條：追蹤哪個 buff／debuff、在誰身上、要不要只算自己的
local cBar = RCheck("進度條追蹤：", Y0 + DY * 11)
local iBar = RInput(120, cBar.text)
local BAR_UNITS = { { "target", "目標身上" }, { "player", "自己身上" }, { "last", "上次目標" } }
local barUnit = "target"
local bBarUnit = Button(rd, "目標身上", 76, nil)
bBarUnit:SetHeight(20)
bBarUnit:SetPoint("LEFT", iBar, "RIGHT", 6, 0)
local function ShowBarUnit()
    for _, u in ipairs(BAR_UNITS) do
        if u[1] == barUnit then bBarUnit:SetText(u[2]) end
    end
end
bBarUnit:SetScript("OnClick", function()
    for i, u in ipairs(BAR_UNITS) do
        if u[1] == barUnit then
            barUnit = BAR_UNITS[i % #BAR_UNITS + 1][1]
            break
        end
    end
    ShowBarUnit()
end)
local cBarMine = RCheck("只算我上的", Y0 + DY * 11, C3)

local rdHelp = Label(rd, "勾選的條件「全部」成立時，按鍵面板這一行會亮。\n名稱可以填技能名稱或技能 ID，多個用逗號分開（例如：活體爆彈, 55360）。\n沒勾任何條件＝不會亮。", "GameFontHighlightSmall")
rdHelp:SetPoint("TOPLEFT", 24, Y0 + DY * 12 - 6)
rdHelp:SetWidth(590)
local rdInfo = Label(rd, "", "GameFontDisableSmall")
rdInfo:SetPoint("TOPLEFT", rdHelp, "BOTTOMLEFT", 0, -6)
rdInfo:SetWidth(590)

local function ListText(t)
    if not t then return "" end
    local out = {}
    for _, v in ipairs(t) do
        out[#out + 1] = tonumber(v) and (GetSpellInfo(tonumber(v)) or tostring(v)) or v
    end
    return table.concat(out, ", ")
end
local function ParseList(s)
    local out = {}
    s = (s or ""):gsub("，", ","):gsub("、", ",")
    for part in (s .. ","):gmatch("([^,]*),") do
        part = ns.trim(part)
        if part ~= "" then out[#out + 1] = tonumber(part) or part end
    end
    return #out > 0 and out or nil
end
-- 序列第 1 步的第一個技能（當作「技能可用」的預設值）
local function FirstSpell(name)
    local d = SeqCastDB.seqs[name]
    if not d then return "" end
    local seq = ns.ParseSequence(d.text)
    for line in ((seq.steps[1] or "") .. "\n"):gmatch("(.-)\n") do
        local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
        if cmd and (cmd:lower() == "cast" or cmd:lower() == "castsequence") then
            for clause in (args .. ";"):gmatch("([^;]*);") do
                local c = clause:match("%[(.-)%]") or ""
                if not c:find("mod:") then
                    local b = ns.trim((clause:gsub("%b[]", ""):gsub("reset=%S+", "")))
                    b = ns.trim(b:match("^([^,]*)") or "")
                    if b ~= "" then return b end
                end
            end
        end
    end
    return ""
end

local rdSeq
local function SetNum(cb, box, v)
    cb:SetChecked(v ~= nil)
    box:SetText(v and tostring(v) or "")
end

function Ed.OpenRuleDialog(seqName)
    rdSeq = seqName
    rdTitle:SetText("亮燈條件：" .. ns.SequenceLabel(seqName))
    local d = SeqCastDB.dots and SeqCastDB.dots[seqName] or {}
    -- 範本的舊格式也能讀進來
    local ready = d.ready or (d.readySpell and (GetSpellInfo(d.readySpell) or d.readySpell))
    if type(ready) == "table" then -- 好幾個擇一（嗜血術／英勇氣概、各職業打斷）：全部列出來，儲存時才不會少掉
        ready = ListText(ready)
    end
    local miss = d.missDebuff or d.debuffIds or (d.debuff and { d.debuff })
    local mine
    if d.missDebuff then mine = d.mine else mine = not d.anyCaster end
    local noBuff = d.missBuff or d.selfBuffIds
    cCD:SetChecked(d.cd)
    cReady:SetChecked(ready ~= nil)
    iReady:SetText(ready and tostring(ready) or FirstSpell(seqName))
    cKick:SetChecked(d.interrupt)
    cMiss:SetChecked(miss ~= nil)
    iMiss:SetText(ListText(miss))
    cMine:SetChecked(mine)
    iRef:SetText(d.refresh and tostring(d.refresh) or "0")
    iDebSt:SetText(d.debuffStacksBelow and tostring(d.debuffStacksBelow) or "")
    local sd = SeqCastDB.seqs[seqName]
    cShowBar:SetChecked(not (sd and sd.noBar))
    cNoBuff:SetChecked(noBuff ~= nil)
    iNoBuff:SetText(ListText(noBuff))
    cHasBuff:SetChecked(d.hasBuff ~= nil)
    iHasBuff:SetText(ListText(d.hasBuff))
    iStacks:SetText(tostring(d.minStacks or 1))
    SetNum(cHp, iHp, d.hpBelow)
    SetNum(cMana, iMana, d.manaBelow)
    SetNum(cPower, iPower, d.powerAbove)
    SetNum(cCombo, iCombo, d.comboAbove)
    cBoss:SetChecked(d.boss)
    cCombat:SetChecked(d.combat)
    cLast:SetChecked(d.lastTarget)
    iLastRef:SetText(tostring(d.lastRefresh or 0))
    iLastSt:SetText(d.lastStacks and tostring(d.lastStacks) or "")
    cBar:SetChecked(d.barNames ~= nil)
    iBar:SetText(ListText(d.barNames))
    barUnit = d.barUnit or "target"
    ShowBarUnit()
    cBarMine:SetChecked(d.barMine)
    -- 提醒：由「警示」分頁的觸發規則亮的
    local procs = {}
    for k, r in pairs(SeqCastDB.alerts) do
        if r.seq == seqName then
            procs[#procs + 1] = tonumber(k) and (GetSpellInfo(tonumber(k)) or k) or k
        end
    end
    rdInfo:SetText(#procs > 0 and ("另外，這些觸發 buff 也會讓它亮（在「警示」分頁設定）：" .. table.concat(procs, "、")) or "")
    rd:Show()
end

local function NumOf(cb, box)
    if not cb:GetChecked() then return nil end
    return tonumber(box:GetText() or "")
end

local rdSave = Button(rd, "儲存", 90, function()
    if not rdSeq then return end
    local old = SeqCastDB.dots[rdSeq] or {}
    local r = { all = true }
    r.eclipse = old.eclipse -- 範本內建的條件（蝕），視窗上沒有選項，保留
    r.cd = cCD:GetChecked() and true or nil
    if cReady:GetChecked() then
        local v = ns.trim(iReady:GetText() or "")
        local list = ParseList(v)
        if list and #list > 1 then
            r.ready = list   -- 好幾個：任一可用就算
        else
            r.ready = tonumber(v) or (v ~= "" and v or nil)
        end
    end
    r.interrupt = cKick:GetChecked() and true or nil
    if cMiss:GetChecked() then
        r.missDebuff = ParseList(iMiss:GetText())
        r.mine = cMine:GetChecked() and true or nil
        r.refresh = tonumber(iRef:GetText() or "") or 0
        local st = tonumber(iDebSt:GetText() or "")
        r.debuffStacksBelow = (st and st > 1) and st or nil
    end
    if cNoBuff:GetChecked() then r.missBuff = ParseList(iNoBuff:GetText()) end
    if cHasBuff:GetChecked() then
        r.hasBuff = ParseList(iHasBuff:GetText())
        r.minStacks = tonumber(iStacks:GetText() or "") or 1
    end
    r.hpBelow = NumOf(cHp, iHp)
    r.manaBelow = NumOf(cMana, iMana)
    r.powerAbove = NumOf(cPower, iPower)
    r.comboAbove = NumOf(cCombo, iCombo)
    r.boss = cBoss:GetChecked() and true or nil
    r.combat = cCombat:GetChecked() and true or nil
    local sdat = SeqCastDB.seqs[rdSeq]
    if sdat then sdat.noBar = (not cShowBar:GetChecked()) and true or nil end
    if cLast:GetChecked() then
        r.lastTarget = true
        r.lastRefresh = tonumber(iLastRef:GetText() or "") or 0
        r.lastStacks = tonumber(iLastSt:GetText() or "")
    end
    if cBar:GetChecked() then
        r.barNames = ParseList(iBar:GetText())
        r.barUnit = barUnit
        r.barMine = cBarMine:GetChecked() and true or nil
    end
    -- 範本裡介面沒顯示的進階條件保留下來
    r.readyItem, r.whenOnCD, r.form = old.readyItem, old.whenOnCD, old.form
    SeqCastDB.dots[rdSeq] = r
    Print("已儲存「" .. ns.SequenceLabel(rdSeq) .. "」的亮燈條件。")
    rd:Hide()
    ns.RefreshKeys()
    -- 立刻列出每個條件現在成不成立，方便確認設定對不對
    if ns.Keys and ns.Keys.Explain then ns.Keys.Explain(rdSeq) end
end)
rdSave:SetPoint("BOTTOMRIGHT", rd, "BOTTOM", -50, 18)
local rdClear = Button(rd, "清除條件", 90, function()
    if rdSeq then
        SeqCastDB.dots[rdSeq] = { all = true } -- 空的自訂規則：不會亮，也不會被範本蓋回去
        Print("已清除「" .. ns.SequenceLabel(rdSeq) .. "」的亮燈條件（不會再亮）。")
    end
    rd:Hide()
    ns.RefreshKeys()
end)
rdClear:SetPoint("LEFT", rdSave, "RIGHT", 6, 0)
local rdCancel = Button(rd, "取消", 80, function() rd:Hide() end)
rdCancel:SetPoint("LEFT", rdClear, "RIGHT", 6, 0)

bAllKick:SetScript("OnClick", function()
    cKick:SetChecked(true)
    cReady:SetChecked(true)
    iReady:SetText(ListText(ns.ALL_KICKS))
    iReady:SetCursorPosition(0)
end)
bAllKick:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("所有職業打斷技能")
    GameTooltip:AddLine("勾「可以打斷」，「技能可用」填入各職業的打斷技能（拳擊、盾擊、腳踢、法術反制、風切、心靈冰凍、絞殺、沉默、沉默射擊、法術封鎖、野性衝鋒、重擊、制裁之錘、奧流之術）。", 1, 1, 1, true)
    GameTooltip:AddLine("學會哪個就看哪個的冷卻；目標施放可以打斷的法術、而且打斷冷卻好了才亮。按「儲存」才會存。", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
bAllKick:SetScript("OnLeave", function() GameTooltip:Hide() end)
-- 所有職業的打斷序列一次套用
local bKickAll = Button(rd, "套用到所有打斷序列", 150, function()
    local n = ns.ApplyKickRuleAll()
    Print(n > 0 and format("已把「目標施放可打斷法術＋任一打斷技能冷卻好了」套用到 %d 個打斷序列（所有職業）。", n)
        or "沒有找到打斷序列：先在序列的「用途」選「打斷」，或在按鍵配置設定各職業的打斷序列。")
    if rdSeq and rd:IsShown() then Ed.OpenRuleDialog(rdSeq) end
end)
bKickAll:SetPoint("BOTTOMLEFT", rd, "BOTTOMLEFT", 20, 18)
bKickAll:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("套用到所有打斷序列")
    GameTooltip:AddLine("每個職業的打斷序列（用途＝打斷，或按鍵配置裡設定的打斷序列）都改成：目標／專注施放可以打斷的法術、而且任一打斷技能冷卻好了就亮。原本其他勾的條件保留。", 1, 1, 1, true)
    GameTooltip:Show()
end)
bKickAll:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- 對話框裡的輸入框按 Enter ＝ 儲存
for _, box in ipairs({ iReady, iMiss, iRef, iDebSt, iNoBuff, iHasBuff, iStacks, iHp, iMana, iPower, iCombo, iLastRef, iLastSt, iBar }) do
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        rdSave:Click()
    end)
end

-- 技能／buff 輸入框有焦點時，Shift+點法術書直接填入名稱
local rdBoxes = { iReady, iMiss, iNoBuff, iHasBuff, iBar }
local rdFocus
for _, box in ipairs(rdBoxes) do
    box:SetScript("OnEditFocusGained", function(self) rdFocus = self end)
    box:SetScript("OnEditFocusLost", function(self) if rdFocus == self then rdFocus = nil end end)
end
hooksecurefunc("ChatEdit_InsertLink", function(link)
    if rdFocus and rd:IsShown() and type(link) == "string" then
        local name = link:match("%[(.-)%]")
        if name then
            local cur = ns.trim(rdFocus:GetText() or "")
            if rdFocus == iReady or cur == "" then rdFocus:SetText(name) else rdFocus:SetText(cur .. ", " .. name) end
        end
    end
end)

local bRule = Button(P1, "亮燈條件...", 110, function()
    if not selected then
        Print("請先儲存序列。")
        return
    end
    Ed.OpenRuleDialog(selected)
end)
bRule:SetPoint("BOTTOMLEFT", P1, "BOTTOMLEFT", 180, 30)
bRule:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("亮燈條件")
    GameTooltip:AddLine("決定按鍵面板上這一行什麼時候亮：冷卻好了、要打斷、缺 DoT、觸發、血量、魔力、連擊點……", 1, 1, 1, true)
    GameTooltip:Show()
end)
bRule:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- 原本的說明文字改成「說明」按鈕的提示，讓出位置
seqHelp:Hide()
local bHelp = Button(P1, "說明", 60, nil)
bHelp:SetPoint("LEFT", bRule, "RIGHT", 6, 0)
bHelp:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("怎麼編輯")
    GameTooltip:AddLine(seqHelp:GetText() or "", 1, 1, 1, true)
    GameTooltip:Show()
end)
bHelp:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- 不綁按鍵也顯示在按鍵面板（可以直接用滑鼠點面板施放）
local cbPanel = CreateFrame("CheckButton", "SeqCastUIPanelShow", P1, "OptionsCheckButtonTemplate")
cbPanel:SetPoint("LEFT", bHelp, "RIGHT", 4, 0)
SeqCastUIPanelShowText:SetText("上浮動")
cbPanel.tooltipText = "不綁鍵也上浮動面板"
cbPanel.tooltipRequirement = "預設打勾＝顯示在 /sc 浮動按鍵面板（沒綁按鍵也會顯示，可以直接用滑鼠點）；取消勾選＝不顯示在浮動面板。"
cbPanel:SetHitRectInsets(0, -(SeqCastUIPanelShowText:GetStringWidth() + 4), 0, 0)
cbPanel:SetScript("OnClick", function(self)
    local d = selected and SeqCastDB.seqs[selected]
    if not d then
        self:SetChecked(false)
        Print("請先儲存序列。")
        return
    end
    if self:GetChecked() then d.panel = nil else d.panel = false end -- 預設（nil）＝上浮動；取消勾選＝false
    ns.RefreshKeys()
end)
Ed.cbPanel = cbPanel
-- 不綁鍵也放到鍵盤快捷列下方的「序列托盤」（可以點來施放，或拖到鍵上綁定）
local cbKb = CreateFrame("CheckButton", "SeqCastUIKbTray", P1, "OptionsCheckButtonTemplate")
cbKb:SetPoint("LEFT", cbPanel, "RIGHT", SeqCastUIPanelShowText:GetStringWidth() + 8, 0)
SeqCastUIKbTrayText:SetText("上鍵盤")
cbKb:SetHitRectInsets(0, -(SeqCastUIKbTrayText:GetStringWidth() + 4), 0, 0)
cbKb.tooltipText = "不綁鍵也上鍵盤"
cbKb.tooltipRequirement = "放到鍵盤快捷列下方的「序列托盤」：可以直接點來施放，或從托盤拖到某顆鍵上綁定。"
cbKb:SetScript("OnClick", function(self)
    local d = selected and SeqCastDB.seqs[selected]
    if not d then
        self:SetChecked(false)
        Print("請先儲存序列。")
        return
    end
    d.kbTray = self:GetChecked() and true or nil
    if SeqCastAPI and SeqCastAPI.Notify then SeqCastAPI.Notify() end
end)
Ed.cbKb = cbKb
end -- 亮燈條件區塊結束

------------------------------------------------------------
-- 序列圖示：從遊戲圖庫挑一張（巨集圖示＋物品圖示），可以搜尋檔名或打技能名稱
--   data.icon＝圖示路徑；data.iconFixed＝一直顯示這張（不顯示「接下來要放的技能」）
------------------------------------------------------------
local function SetupIconPicker()

    local COLS, ROWS, SZ = 12, 7, 34
    local all            -- 全部圖示（第一次打開時讀）
    local list = {}      -- 篩選後
    local pick           -- 目前選的

    local ip = CreateFrame("Frame", "SeqCastIconPicker", E)
    ip:SetWidth(COLS * (SZ + 4) + 60)
    ip:SetHeight(ROWS * (SZ + 4) + 150)
    ip:SetPoint("CENTER", E, "CENTER", 0, 0)
    ip:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    ip:SetFrameStrata("DIALOG")
    ip:SetToplevel(true)
    ip:EnableMouse(true)
    ip:Hide()
    local title = Label(ip, "選擇圖示", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)

    local searchL = Label(ip, "搜尋（英文檔名或技能名稱）：", "GameFontHighlightSmall")
    searchL:SetPoint("TOPLEFT", 24, -48)
    local search = CreateFrame("EditBox", "SeqCastIconSearch", ip, "InputBoxTemplate")
    search:SetWidth(200)
    search:SetHeight(20)
    search:SetAutoFocus(false)
    search:SetPoint("LEFT", searchL, "RIGHT", 10, 0)

    local preview = ip:CreateTexture(nil, "ARTWORK")
    preview:SetWidth(40)
    preview:SetHeight(40)
    preview:SetPoint("TOPRIGHT", -24, -40)
    preview:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local sf = CreateFrame("ScrollFrame", "SeqCastIconScroll", ip, "FauxScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 20, -84)
    sf:SetWidth(COLS * (SZ + 4))
    sf:SetHeight(ROWS * (SZ + 4))
    local btns = {}
    local Render
    for r = 1, ROWS do
        for c = 1, COLS do
            local b = CreateFrame("Button", nil, ip)
            b:SetWidth(SZ)
            b:SetHeight(SZ)
            b:SetPoint("TOPLEFT", sf, "TOPLEFT", (c - 1) * (SZ + 4), -(r - 1) * (SZ + 4))
            b.tex = b:CreateTexture(nil, "ARTWORK")
            b.tex:SetAllPoints()
            b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            b.sel = b:CreateTexture(nil, "OVERLAY")
            b.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
            b.sel:SetBlendMode("ADD")
            b.sel:SetAllPoints()
            b:SetScript("OnClick", function(self)
                pick = self.path
                preview:SetTexture(pick)
                Render()
            end)
            b:SetScript("OnEnter", function(self)
                if not self.path then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText((self.path:gsub("^Interface\\Icons\\", "")), 1, 1, 1)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            btns[#btns + 1] = b
        end
    end

    function Render()
        local rows = math.ceil(#list / COLS)
        FauxScrollFrame_Update(sf, rows, ROWS, SZ + 4)
        local off = FauxScrollFrame_GetOffset(sf) * COLS
        for i, b in ipairs(btns) do
            local path = list[off + i]
            b.path = path
            if path then
                b.tex:SetTexture(path)
                b:Show()
                if path == pick then b.sel:Show() else b.sel:Hide() end
            else
                b:Hide()
            end
        end
    end
    sf:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, SZ + 4, Render)
    end)

    local function LoadAll()
        if all then return end
        all = {}
        local seen = {}
        local function add(tex)
            if type(tex) ~= "string" or tex == "" then return end
            if not tex:find("\\") then tex = "Interface\\Icons\\" .. tex end
            local k = tex:lower()
            if not seen[k] then
                seen[k] = true
                all[#all + 1] = tex
            end
        end
        for i = 1, (GetNumMacroIcons and GetNumMacroIcons() or 0) do add(GetMacroIconInfo(i)) end
        for i = 1, (GetNumMacroItemIcons and GetNumMacroItemIcons() or 0) do add(GetMacroItemIconInfo(i)) end
    end

    local function Filter()
        LoadAll()
        wipe(list)
        local q = ns.trim(search:GetText() or "")
        -- 打技能名稱：那個技能的圖示放第一個
        if q ~= "" then
            local _, _, tex = GetSpellInfo(q)
            if tex then list[1] = tex end
            local _, _, _, _, _, _, _, _, _, itex = GetItemInfo(q)
            if itex then list[#list + 1] = itex end
        end
        local lq = q:lower()
        for _, tex in ipairs(all) do
            if lq == "" or tex:lower():find(lq, 1, true) then list[#list + 1] = tex end
        end
        sf:SetVerticalScroll(0)
        Render()
    end
    search:SetScript("OnTextChanged", Filter)
    search:SetScript("OnEscapePressed", search.ClearFocus)

    local cbFixed = CreateFrame("CheckButton", "SeqCastIconFixed", ip, "OptionsCheckButtonTemplate")
    cbFixed:SetPoint("BOTTOMLEFT", 20, 44)
    SeqCastIconFixedText:SetText("一直顯示這張（不換成「接下來要放的技能」）")

    local ok = Button(ip, "確定", 90, function()
        local d = selected and SeqCastDB.seqs[selected]
        if d and pick then
            d.icon = pick
            d.iconFixed = cbFixed:GetChecked() and true or nil
            ns.RefreshKeys()
            if SeqCastAPI and SeqCastAPI.Notify then SeqCastAPI.Notify() end
            if Ed.UpdateIconButton then Ed.UpdateIconButton(d) end
        end
        ip:Hide()
    end)
    ok:SetPoint("BOTTOMRIGHT", ip, "BOTTOM", -50, 18)
    local clear = Button(ip, "用技能圖示", 96, function()
        local d = selected and SeqCastDB.seqs[selected]
        if d then
            d.icon, d.iconFixed = nil, nil
            ns.RefreshKeys()
            if SeqCastAPI and SeqCastAPI.Notify then SeqCastAPI.Notify() end
            if Ed.UpdateIconButton then Ed.UpdateIconButton(d) end
        end
        ip:Hide()
    end)
    clear:SetPoint("LEFT", ok, "RIGHT", 6, 0)
    local cancel = Button(ip, "取消", 80, function() ip:Hide() end)
    cancel:SetPoint("LEFT", clear, "RIGHT", 6, 0)

    -- 設定頁右下角：目前的圖示＋「圖示…」按鈕
    local bIcon = Button(P1, "圖示…", 70, function()
        local d = selected and SeqCastDB.seqs[selected]
        if not d then
            Print("請先儲存序列。")
            return
        end
        pick = d.icon or ns.SequenceIcon(selected)
        preview:SetTexture(pick)
        cbFixed:SetChecked(d.icon == nil or d.iconFixed)
        title:SetText("選擇圖示：" .. ns.SequenceLabel(selected))
        ip:Show()
        Filter()
    end)
    bIcon:SetPoint("BOTTOMRIGHT", P1, "BOTTOMRIGHT", 0, 30)
    bIcon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("序列圖示")
        GameTooltip:AddLine("從遊戲圖庫挑一張當這個序列的圖示（序列清單、按鍵面板、鍵盤快捷列）。", 1, 1, 1, true)
        GameTooltip:AddLine("勾「一直顯示這張」＝不換成接下來要放的技能。", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    bIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- 目前的圖示（自己選的；沒選就是「?」）：可以拖到鍵盤快捷列的鍵上＝綁定那顆鍵
    local cur = CreateFrame("Button", nil, P1)
    cur:SetWidth(26)
    cur:SetHeight(26)
    cur:SetPoint("RIGHT", bIcon, "LEFT", -4, 0)
    cur.tex = cur:CreateTexture(nil, "ARTWORK")
    cur.tex:SetAllPoints()
    cur.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cur:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    cur:RegisterForDrag("LeftButton")
    cur:SetFrameLevel(P1:GetFrameLevel() + 20) -- 在勾選框上面，才拖得到
    local ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetWidth(30)
    ghost:SetHeight(30)
    ghost.tex = ghost:CreateTexture(nil, "OVERLAY")
    ghost.tex:SetAllPoints()
    ghost.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    ghost:Hide()
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s + 16, y / s - 16)
    end)
    cur:SetScript("OnDragStart", function(self)
        if not (selected and SeqCastDB.seqs[selected]) then return end
        ghost.tex:SetTexture(self.tex:GetTexture())
        ghost:Show()
    end)
    cur:SetScript("OnDragStop", function(self)
        if not ghost:IsShown() then return end
        ghost:Hide()
        local key = KeyBoardBar_KeyOf and KeyBoardBar_KeyOf(GetMouseFocus())
        if not key then
            Print("拖到鍵盤快捷列的某一顆鍵上放開，就會把這個序列綁到那顆鍵。")
            return
        end
        if InCombatLockdown() then Print("戰鬥中不能改按鍵。") return end
        SeqCastAPI.Bind(selected, key)
        Print(format("「%s」綁到 %s。", ns.SequenceLabel(selected), ns.KeyText(key) or key))
        Ed.UpdateGroupButton()
    end)
    cur:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("序列圖示")
        GameTooltip:AddLine("拖到鍵盤快捷列的某一顆鍵上＝把這個序列綁到那顆鍵。", 1, 1, 1, true)
        GameTooltip:AddLine("右邊「圖示…」可以換成自己要的圖。", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    cur:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function Ed.UpdateIconButton(d)
        if not (d and selected) then cur:Hide() return end
        cur.tex:SetTexture(d.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        cur:Show()
    end
end
SetupIconPicker()

------------------------------------------------------------
-- 拖拉排列：第 1～4 框並排，直接拖序列到別的框、或拖到某一列上（插在它前面）
--   放開就套用（戰鬥中不能排）
------------------------------------------------------------
local function SetupArrange()
    local COLW, ROWH, MAXROWS = 170, 24, 14
    local w = CreateFrame("Frame", "SeqCastArrange", UIParent)
    w:SetWidth(COLW * 4 + 70)
    w:SetHeight(MAXROWS * ROWH + 136)
    w:SetPoint("CENTER")
    w:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    w:SetFrameStrata("DIALOG")
    w:SetToplevel(true)
    w:EnableMouse(true)
    w:SetMovable(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    w:Hide()
    tinsert(UISpecialFrames, "SeqCastArrange")
    local title = Label(w, "排列浮動面板（拖拉）", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    local tip = Label(w, "按住一列拖到別的框，或拖到某一列上＝插在它前面；拖到框的空白處＝放到最後。放開就套用。滾輪捲動看更多。\n" ..
        "每一列右邊的勾勾＝這一列要不要顯示（預設打勾）；每一框左上的勾勾＝整框顯示，關掉整框不顯示、但每一列自己的勾選不變。", "GameFontHighlightSmall")
    tip:SetPoint("TOPLEFT", 22, -40)
    tip:SetPoint("TOPRIGHT", -22, -40)
    tip:SetJustifyH("CENTER")
    local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    local cols, colFrames, rowsByCol = {}, {}, {}
    local offset = { 0, 0, 0, 0 }   -- 每一框捲到第幾列（滾輪）
    local drag
    local ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetWidth(COLW - 10)
    ghost:SetHeight(ROWH)
    ghost:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    ghost:SetBackdropColor(0.1, 0.25, 0.5, 0.9)
    ghost.icon = ghost:CreateTexture(nil, "OVERLAY")
    ghost.icon:SetWidth(ROWH - 6)
    ghost.icon:SetHeight(ROWH - 6)
    ghost.icon:SetPoint("LEFT", 3, 0)
    ghost.text = ghost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ghost.text:SetPoint("LEFT", ghost.icon, "RIGHT", 4, 0)
    ghost:Hide()
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / s + 12, y / s)
    end)

    local Render
    local function Drop()
        local src = drag
        drag = nil
        ghost:Hide()
        if not src then return end
        -- 放在哪一欄、哪一列
        local tc, ti
        for c = 1, 4 do
            if MouseIsOver(colFrames[c]) then
                tc = c
                for i, r in ipairs(rowsByCol[c]) do
                    if r:IsShown() and MouseIsOver(r) then ti = r.idx end
                end
            end
        end
        if not tc then return end
        local item = table.remove(cols[src.c], src.i)
        if not item then return end
        if not ti or ti > #cols[tc] + 1 then ti = #cols[tc] + 1 end
        if tc == src.c and src.i < ti then ti = ti - 1 end
        table.insert(cols[tc], ti, item)
        local names = {}
        for c = 1, 4 do
            names[c] = {}
            for _, it in ipairs(cols[c]) do names[c][#names[c] + 1] = it.name end
        end
        if ns.Keys.ApplyArrangement(names) then Render() end
    end

    for c = 1, 4 do
        local cf = CreateFrame("Frame", nil, w)
        cf:SetWidth(COLW)
        cf:SetHeight(MAXROWS * ROWH + 40)
        cf:SetPoint("TOPLEFT", 20 + (c - 1) * (COLW + 8), -76)
        cf:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        cf:SetBackdropColor(0, 0, 0, 0.5)
        cf:SetBackdropBorderColor(0.4, 0.6, 1, 0.8)
        local h = Label(cf, "", "GameFontNormal")
        h:SetPoint("TOP", 6, -6)
        cf.title = h
        local hs = Label(cf, "顯示", "GameFontDisableSmall")
        hs:SetPoint("TOPRIGHT", -5, -8)
        -- 整框顯示（左上角）：關掉＝這一框整個不顯示，裡面每一列自己的勾選不變
        cf.panelShow = CreateFrame("CheckButton", nil, cf, "UICheckButtonTemplate")
        cf.panelShow:SetWidth(20)
        cf.panelShow:SetHeight(20)
        cf.panelShow:SetPoint("TOPLEFT", 3, -2)
        cf.panelShow:SetScript("OnClick", function(self)
            if not ns.Keys.SetPanelHidden(c, not self:GetChecked()) then
                self:SetChecked(not ns.Keys.PanelHidden(c))
                return
            end
            Render()
        end)
        cf.panelShow:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("整框顯示：第 " .. c .. " 框")
            GameTooltip:AddLine("取消＝這一框整個不顯示；裡面每一列自己的勾選不會變，勾回來就照原本的顯示。", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cf.panelShow:SetScript("OnLeave", function() GameTooltip:Hide() end)
        colFrames[c] = cf
        rowsByCol[c] = {}
        -- 滾輪：一次捲 2 列（拖曳中也可以捲，方便拖到下面）
        cf:EnableMouseWheel(true)
        cf:SetScript("OnMouseWheel", function(self, delta)
            local maxOff = math.max(0, #(cols[c] or {}) - MAXROWS)
            offset[c] = math.max(0, math.min(maxOff, offset[c] - delta * 2))
            Render()
        end)
        -- 上下還有幾個（看不到的）
        cf.more = cf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cf.more:SetPoint("BOTTOM", 0, 4)
        for i = 1, MAXROWS do
            local r = CreateFrame("Button", nil, cf)
            r:SetHeight(ROWH - 2)
            r:SetPoint("TOPLEFT", 4, -22 - (i - 1) * ROWH)
            r:SetPoint("RIGHT", -4, 0)
            r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetWidth(ROWH - 4)
            r.icon:SetHeight(ROWH - 4)
            r.icon:SetPoint("LEFT", 2, 0)
            r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            -- 顯示在浮動面板（預設打勾）
            r.show = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
            r.show:SetWidth(20)
            r.show:SetHeight(20)
            r.show:SetPoint("RIGHT", 1, 0)
            r.show:SetScript("OnClick", function(self)
                local it = cols[c][r.idx]
                if not it or not ns.Keys.SetShown(it.name, self:GetChecked() and true or false) then
                    self:SetChecked(it and it.shown)
                    return
                end
                Render()
            end)
            r.show:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self:GetChecked() and "顯示在浮動面板（取消就不顯示）" or "沒有顯示（勾起來就顯示）")
                GameTooltip:Show()
            end)
            r.show:SetScript("OnLeave", function() GameTooltip:Hide() end)
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.text:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
            r.text:SetPoint("RIGHT", r.show, "LEFT", -2, 0)
            r.text:SetJustifyH("LEFT")
            r:RegisterForDrag("LeftButton")
            r:SetScript("OnDragStart", function(self)
                if InCombatLockdown() then Print("戰鬥中不能調整面板。") return end
                local it = cols[c][self.idx]
                if not it then return end
                drag = { c = c, i = self.idx }
                ghost.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                ghost.text:SetText(it.label or it.name)
                ghost:Show()
                self:SetAlpha(0.35)
            end)
            r:SetScript("OnDragStop", function(self)
                self:SetAlpha(1)
                Drop()
            end)
            rowsByCol[c][i] = r
        end
    end

    function Render()
        for c = 1, 4 do cols[c] = {} end
        for _, it in ipairs(ns.Keys.CurrentList()) do
            local c = math.max(1, math.min(4, it.panel or 1))
            table.insert(cols[c], it)
        end
        for c = 1, 4 do
            local hidden = ns.Keys.PanelHidden(c)
            colFrames[c].panelShow:SetChecked(not hidden)
            colFrames[c].title:SetText(hidden and ("|cffff6060第 " .. c .. " 框（隱藏）|r")
                or ("第 " .. c .. " 框" .. (c == 1 and "（主框）" or "")))
            offset[c] = math.max(0, math.min(offset[c], #cols[c] - MAXROWS))
            local above, below = offset[c], math.max(0, #cols[c] - offset[c] - MAXROWS)
            colFrames[c].more:SetText((above > 0 and ("▲ 上面還有 " .. above .. " 個　") or "") ..
                (below > 0 and ("▼ 下面還有 " .. below .. " 個") or ""))
            for i, r in ipairs(rowsByCol[c]) do
                local it = cols[c][i + offset[c]]
                r.idx = i + offset[c]
                if it then
                    r.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                    r.text:SetText(it.label or it.name)
                    r.show:SetChecked(it.shown)
                    -- 沒顯示的（自己沒勾、或整框隱藏）：灰色；勾勾照自己的設定
                    local vis = it.shown and not hidden
                    r.icon:SetDesaturated(not vis)
                    r.icon:SetAlpha(vis and 1 or 0.5)
                    if vis then r.text:SetTextColor(1, 1, 1) else r.text:SetTextColor(0.5, 0.5, 0.5) end
                    r:Show()
                else
                    r:Hide()
                end
            end
        end
    end
    w:SetScript("OnShow", Render)

    function Ed.ToggleArrange()
        if w:IsShown() then w:Hide() else w:Show() end
    end
end
SetupArrange()------------------------------------------------------------
-- 額外列設定（守護列、圖騰、姿態、聖印）：顯示與否、第幾框、大圖示模式、技能的取捨與順序
------------------------------------------------------------
do
local xd = CreateFrame("Frame", "SeqCastExtraDialog", E)
xd:SetWidth(340)
xd:SetHeight(430)
xd:SetPoint("CENTER", E, "CENTER", 0, 0)
xd:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
xd:SetFrameStrata("DIALOG")
xd:SetToplevel(true)
xd:EnableMouse(true)
xd:Hide()

local xTitle = Label(xd, "", "GameFontNormalLarge")
xTitle:SetPoint("TOP", 0, -18)
local curId

local function Cfg(create)
    SeqCastDB.extraCfg = SeqCastDB.extraCfg or {}
    local c = SeqCastDB.extraCfg[curId]
    if not c and create then
        c = {}
        SeqCastDB.extraCfg[curId] = c
    end
    return c
end

local function Changed()
    ns.RefreshKeys()
    Ed.RefreshSeqList()
    xd.Update()
end

local xShow = CreateFrame("CheckButton", "SeqCastExtraShow", xd, "OptionsCheckButtonTemplate")
xShow:SetPoint("TOPLEFT", 20, -44)
SeqCastExtraShowText:SetText("顯示在按鍵面板")
xShow:SetHitRectInsets(0, -(SeqCastExtraShowText:GetStringWidth() + 4), 0, 0)
xShow:SetScript("OnClick", function(self)
    SeqCastDB.panelExtras = SeqCastDB.panelExtras or {}
    SeqCastDB.panelExtras[curId] = (not self:GetChecked()) and false or nil
    Changed()
end)

local bPanelN = Button(xd, "", 140, function()
    SeqCastDB.panelAssign = SeqCastDB.panelAssign or {}
    local n = (SeqCastDB.panelAssign[curId] or 1) % 4 + 1
    SeqCastDB.panelAssign[curId] = (n > 1) and n or nil
    Changed()
end)
bPanelN:SetPoint("TOPLEFT", 24, -74)

local bBig = Button(xd, "", 140, function()
    SeqCastDB.extraBigMode = SeqCastDB.extraBigMode or {}
    local m = SeqCastDB.extraBigMode[curId] or "active"
    SeqCastDB.extraBigMode[curId] = (m == "active") and "last" or "active"
    Changed()
end)
bBig:SetPoint("LEFT", bPanelN, "RIGHT", 8, 0)

local xHint = Label(xd, "勾選＝放進這一列；上／下＝調整順序", "GameFontHighlightSmall")
xHint:SetPoint("TOPLEFT", 24, -104)
local xWarn = Label(xd, "", "GameFontHighlightSmall")
xWarn:SetPoint("TOPLEFT", 24, -118)

local function Move(i, dir)
    local list = Ed.extraList
    local j = i + dir
    if not list or not list[j] then return end
    list[i], list[j] = list[j], list[i]
    local order = {}
    for k, e in ipairs(list) do order[k] = e.spell end
    Cfg(true).order = order
    Changed()
end

local xRows = {}
for i = 1, 9 do
    local name = "SeqCastExtraRow" .. i
    local cb = CreateFrame("CheckButton", name, xd, "OptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 20, -134 - (i - 1) * 26)
    cb.icon = cb:CreateTexture(nil, "ARTWORK")
    cb.icon:SetWidth(20)
    cb.icon:SetHeight(20)
    cb.icon:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.text = _G[name .. "Text"]
    cb.text:ClearAllPoints()
    cb.text:SetPoint("LEFT", cb.icon, "RIGHT", 4, 0)
    cb:SetHitRectInsets(0, -150, 0, 0)
    cb:SetScript("OnClick", function(self)
        local e = Ed.extraList and Ed.extraList[i]
        if not e then return end
        local c = Cfg(true)
        c.hide = c.hide or {}
        c.hide[e.spell] = (not self:GetChecked()) and true or nil
        Changed()
    end)
    cb.up = Button(xd, "上", 36, function() Move(i, -1) end)
    cb.up:SetPoint("TOPLEFT", 230, -134 - (i - 1) * 26 - 2)
    cb.down = Button(xd, "下", 36, function() Move(i, 1) end)
    cb.down:SetPoint("LEFT", cb.up, "RIGHT", 2, 0)
    xRows[i] = cb
end

local bReset = Button(xd, "恢復預設", 90, function()
    if SeqCastDB.extraCfg then SeqCastDB.extraCfg[curId] = nil end
    Changed()
end)
bReset:SetPoint("BOTTOMLEFT", 24, 18)
local bClose = Button(xd, "關閉", 90, function() xd:Hide() end)
bClose:SetPoint("BOTTOMRIGHT", -24, 18)

function xd.Update()
    local K = ns.Keys
    if not curId or not K then return end
    xTitle:SetText(K.ExtraLabel(curId) .. " 設定")
    xShow:SetChecked(not (SeqCastDB.panelExtras and SeqCastDB.panelExtras[curId] == false))
    bPanelN:SetText("放在：第" .. ((SeqCastDB.panelAssign and SeqCastDB.panelAssign[curId]) or 1) .. "框")
    local m = (SeqCastDB.extraBigMode and SeqCastDB.extraBigMode[curId]) or "active"
    bBig:SetText(m == "last" and "大圖示：上次施放" or "大圖示：目前生效")
    local list = K.ExtraEntries(curId, true)
    Ed.extraList = list
    local c = Cfg()
    local shown = 0
    for i, cb in ipairs(xRows) do
        local e = list[i]
        if e then
            local on = not (c and c.hide and c.hide[e.spell])
            if on then shown = shown + 1 end
            cb:SetChecked(on)
            cb.icon:SetTexture(e.tex)
            cb.text:SetText(e.spell)
            cb:Show()
            cb.up:Show()
            cb.down:Show()
            if i == 1 then cb.up:Disable() else cb.up:Enable() end
            if i == #list then cb.down:Disable() else cb.down:Enable() end
        else
            cb:Hide()
            cb.up:Hide()
            cb.down:Hide()
        end
    end
    local max = K.MINI or 6
    xWarn:SetText(shown > max and ("|cffff8800面板每列最多顯示 " .. max .. " 個，排在後面的不會出現|r") or "")
end

function Ed.OpenExtraDialog(id)
    curId = id
    xd.Update()
    xd:Show()
end
end -- 額外列設定區塊結束

bMode = Button(P1, "", 120, function()
    SeqCastDB.editMode = ((SeqCastDB.editMode or "simple") == "simple") and "text" or "simple"
    Ed.ApplyMode()
end)
bMode:SetPoint("TOPRIGHT", P1, "TOPRIGHT", 0, -28)

-- 分組內的順序：拖曳排過的照你的順序，其他依名稱
function Ed.SortGroup(g, names)
    local saved = SeqCastDB.listOrder and SeqCastDB.listOrder[g]
    local idx = {}
    if saved then
        for i, n in ipairs(saved) do idx[n] = i end
    end
    table.sort(names, function(x, y)
        local ix, iy = idx[x] or 100000, idx[y] or 100000
        if ix ~= iy then return ix < iy end
        return ns.SequenceLabel(x) < ns.SequenceLabel(y)
    end)
end

-- 依「職業－天賦」分組：目前天賦最上面 → 目前職業其他分組 → 其他職業 → 通用
local function RefreshSeqList()
    local groups = {}
    for n, d in pairs(SeqCastDB.seqs) do
        local g = ns.GroupKey(d)
        groups[g] = groups[g] or {}
        table.insert(groups[g], n)
    end
    local my, spec = ns.MyClass(), ns.CurrentSpec()
    local function rank(g)
        local c, s = g:match("^(.-):(%d+)$")
        s = tonumber(s)
        if c == my and spec and s == spec then return 0 end
        if c == my and s == 0 then return 1 end
        if c == my then return 2 + s end
        if c == "" then return 100 end
        return 50
    end
    local order = {}
    for g in pairs(groups) do order[#order + 1] = g end
    table.sort(order, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        return ns.GroupLabel(a) < ns.GroupLabel(b)
    end)
    local items = {}
    for _, g in ipairs(order) do
        local names = groups[g]
        Ed.SortGroup(g, names)
        local c = g:match("^(.-):")
        items[#items + 1] = { group = g, count = #names, mine = (c == my), active = rank(g) <= 1 }
        if not SeqCastDB.collapsed[g] then
            for _, n in ipairs(names) do items[#items + 1] = n end
        end
    end
    -- 按鍵面板額外列（這個職業可用的：守護、圖騰、姿態、聖印）
    local K = ns.Keys
    if K and K.EXTRA_ORDER then
        local ex = {}
        for _, id in ipairs(K.EXTRA_ORDER) do
            local e = K.EXTRAS[id]
            if (not e.class or e.class == my) and #K.ExtraEntries(id, true) > 0 then ex[#ex + 1] = id end
        end
        if #ex > 0 then
            items[#items + 1] = { group = "@extras", count = #ex, mine = true, active = true }
            if not SeqCastDB.collapsed["@extras"] then
                for _, id in ipairs(ex) do items[#items + 1] = id end
            end
        end
    end
    seqList.items = items
    seqList:Update()
end
Ed.RefreshSeqList = RefreshSeqList

------------------------------------------------------------
-- 拖曳排序：按住清單裡的序列，拖到同一組的另一行（或分組標題）放開
------------------------------------------------------------
do
local dragName
local dragTip = CreateFrame("Frame", nil, UIParent)
dragTip:SetFrameStrata("TOOLTIP")
dragTip:SetWidth(160)
dragTip:SetHeight(20)
dragTip:SetBackdrop(PANEL_BACKDROP)
dragTip:SetBackdropColor(0, 0, 0, 0.8)
dragTip.text = dragTip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
dragTip.text:SetPoint("CENTER")
dragTip:Hide()
dragTip:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / s + 12, y / s)
end)

-- 把 name 移到 target 的位置（target＝nil 表示移到這一組最上面）
local function MoveInGroup(name, target)
    local d = SeqCastDB.seqs[name]
    if not d then return end
    local g = ns.GroupKey(d)
    local names = {}
    for n, dd in pairs(SeqCastDB.seqs) do
        if ns.GroupKey(dd) == g then names[#names + 1] = n end
    end
    Ed.SortGroup(g, names)
    local from, to
    for i, n in ipairs(names) do
        if n == name then from = i end
        if n == target then to = i end
    end
    if not from then return end
    table.remove(names, from)
    if not target then
        table.insert(names, 1, name)
    else
        local ti = #names
        for i, n in ipairs(names) do
            if n == target then ti = i end
        end
        -- 往下拖：放到目標後面；往上拖：放到目標前面
        if to and to > from then
            table.insert(names, ti + 1, name)
        else
            table.insert(names, ti, name)
        end
    end
    SeqCastDB.listOrder = SeqCastDB.listOrder or {}
    SeqCastDB.listOrder[g] = names
    RefreshSeqList()
    ns.RefreshKeys()
end

for _, row in ipairs(seqList.rows) do
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function(self)
        if type(self.item) ~= "string" or not SeqCastDB.seqs[self.item] then return end -- 分組標題、額外列不能拖
        dragName = self.item
        dragTip.text:SetText("移動：" .. ns.SequenceLabel(dragName))
        dragTip:Show()
    end)
    row:SetScript("OnDragStop", function(self)
        dragTip:Hide()
        local name = dragName
        dragName = nil
        if not name then return end
        -- 找滑鼠放開的那一行
        for _, r in ipairs(seqList.rows) do
            if r:IsShown() and MouseIsOver(r) and r.item ~= nil then
                local it = r.item
                local g = ns.GroupKey(SeqCastDB.seqs[name])
                if type(it) == "table" then
                    if it.group == g then MoveInGroup(name, nil) end
                elseif it ~= name and SeqCastDB.seqs[it] and ns.GroupKey(SeqCastDB.seqs[it]) == g then
                    MoveInGroup(name, it)
                elseif it ~= name then
                    Print("只能在同一個分組裡拖曳排序（換分組請用上方的分組按鈕）。")
                end
                return
            end
        end
    end)
end
end -- 拖曳排序區塊結束

-- 有沒有還沒儲存的修改（序列文字、顯示名稱、巨集名稱）
function Ed.IsDirty()
    if not P1.loaded then return false end
    local text = eb:GetText() or ""
    local d = selected and SeqCastDB.seqs[selected]
    if d then
        if text ~= (d.text or "") then return true end
        if ns.trim(nameBox:GetText() or "") ~= selected then return true end
        local label = ns.trim(labelBox:GetText() or "")
        if label ~= "" and label ~= ns.SequenceLabel(selected) then return true end
        return false
    end
    -- 新序列：有填名稱或加了內容才算
    return ns.trim(nameBox:GetText() or "") ~= "" and ns.trim(text) ~= "" and ns.trim(text) ~= "@step"
end

-- 還沒儲存就要離開（關視窗、換序列、新增）：先問要不要儲存
StaticPopupDialogs["SEQCAST_UNSAVED"] = {
    text = "「%s」有還沒儲存的修改，要儲存嗎？",
    button1 = "儲存",
    button2 = "不儲存",
    OnAccept = function(self, data)
        Ed.Save()
        if data and data.after then data.after() end
    end,
    OnCancel = function(self, data, reason)
        if reason == "clicked" and data and data.after then data.after() end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    preferredIndex = 3,
}
function Ed.ConfirmLeave(after)
    if not Ed.IsDirty() then
        if after then after() end
        return true
    end
    local who = ns.trim(labelBox:GetText() or "")
    if who == "" then who = ns.trim(nameBox:GetText() or "") end
    if who == "" then who = "新序列" end
    local dialog = StaticPopup_Show("SEQCAST_UNSAVED", who)
    if dialog then dialog.data = { after = after } end
    return false
end

function Ed.Select(name, force)
    -- 換到別的序列前，先確認目前的修改要不要儲存
    if not force and name ~= selected and Ed.IsDirty() then
        Ed.ConfirmLeave(function() Ed.Select(name, true) end)
        return
    end
    P1.loaded = true
    selected = name
    local d = SeqCastDB.seqs[name]
    if d then SeqCastDB.collapsed[ns.GroupKey(d)] = nil end
    Ed.UpdateGroupButton()
    labelBox:SetText(ns.SequenceLabel(name))
    nameBox:SetText(name)
    eb:SetText((SeqCastDB.seqs[name] and SeqCastDB.seqs[name].text) or "")
    eb:SetCursorPosition(0)
    bSave:SetText("儲存並套用")
    if (SeqCastDB.editMode or "simple") == "simple" then Ed.BlockLoad() end
    RefreshSeqList()
    UpdateHint()
end

-- 放棄修改：重新載入目前序列存檔的內容
function Ed.ReloadSaved()
    if selected and SeqCastDB.seqs[selected] then Ed.Select(selected, true) end
end

function Ed.New(force)
    if not force and Ed.IsDirty() then
        Ed.ConfirmLeave(function() Ed.New(true) end)
        return
    end
    selected = nil
    Ed.UpdateGroupButton()
    labelBox:SetText("")
    nameBox:SetText("")
    -- 新序列預設一個空步驟，積木模式可以直接「加一行」
    eb:SetText("@step\n")
    bSave:SetText("儲存並套用")
    if (SeqCastDB.editMode or "simple") == "simple" then Ed.BlockLoad() end
    RefreshSeqList()
    Print("新增序列：先填「顯示名稱」和「巨集名稱」（英文），再加技能、按「儲存並套用」。")
end

function Ed.Save()
    local name = ns.trim(nameBox:GetText() or "")
    if not ns.ValidName(name) then
        Print("名稱只能用英文字母、數字、底線，且不能以數字開頭（例如 Arms_ST）。")
        return
    end
    local keepClass, keepSpec
    if selected and selected ~= name then
        -- 改名：保留分組，刪掉舊名稱
        local oldData = SeqCastDB.seqs[selected]
        if oldData then keepClass, keepSpec = oldData.class, oldData.spec or false end
        ns.DeleteSequence(selected)
    end
    local ok, n = ns.SaveSequence(name, eb:GetText() or "", keepClass, keepSpec)
    -- 顯示名稱：跟範本預設一樣就不另存，之後範本改名也會跟著變
    local label = ns.trim(labelBox:GetText() or "")
    local d = SeqCastDB.seqs[name]
    d.label = nil
    if label ~= "" and label ~= ns.SequenceLabel(name) then d.label = label end
    ns.RefreshKeys()
    selected = name
    bSave:SetText("儲存並套用")
    RefreshSeqList()
    UpdateHint()
    if ok then
        Print(format("已儲存「%s」（巨集名稱 %s，%d 步）。", ns.SequenceLabel(name), name, n or 0))
    end
end

function P1:Refresh()
    -- 切換分頁回來時保留尚未儲存的內容
    if self.loaded then
        Ed.ApplyMode()
        RefreshSeqList()
        return
    end
    self.loaded = true
    Ed.ApplyMode()
    if selected and SeqCastDB.seqs[selected] then
        Ed.Select(selected)
    else
        local names = {}
        for n in pairs(SeqCastDB.seqs) do names[#names + 1] = n end
        table.sort(names)
        if names[1] then Ed.Select(names[1]) else Ed.New() end
    end
end

------------------------------------------------------------
-- 分頁 2：警示
------------------------------------------------------------
local P2 = AddPage("警示")
local P2widgets = {}

local function DBBool(key)
    return function() return SeqCastDB[key] end, function(v) SeqCastDB[key] = v end
end

local sec1 = Label(P2, "一般設定")
sec1:SetPoint("TOPLEFT", 0, -4)

local checks2 = {
    { "目標施法提示", "敵對目標開始施法時顯示（可否打斷）", "showTargetCasts", 0, -22 },
    { "專注施法提示", "敵對專注目標開始施法時顯示", "showFocusCasts", 0, -48 },
    { "可打斷時播放音效", "目標/專注施放可打斷技能時播放警告音", "interruptSound", 0, -74 },
    { "脫離戰鬥重置序列", "離開戰鬥後所有序列回到第 1 步", "resetOnCombatEnd", 220, -22 },
    { "畫面中央：觸發大圖示", "觸發（焦炎之痕等）時在畫面中央顯示大圖示＋按鍵。關閉時只在按鍵面板提示。", "procCenter", 0, -98 },
    { "畫面中央：警示橫幅", "怪物施法、可打斷、DBM 警告時在畫面上方顯示橫幅。", "showAlertFrame", 220, -98 },
}
for _, c in ipairs(checks2) do
    local get, set = DBBool(c[3])
    local cb = Check(P2, c[1], c[2], get, set)
    cb:SetPoint("TOPLEFT", c[4], c[5])
    P2widgets[#P2widgets + 1] = cb
end
local cbMinimap = Check(P2, "顯示小地圖按鈕", "左鍵開啟介面，右鍵測試警示，可拖曳",
    function() return not SeqCastDB.minimapHide end,
    function(v) SeqCastDB.minimapHide = not v; Ed.UpdateMinimap() end)
cbMinimap:SetPoint("TOPLEFT", 220, -48)
P2widgets[#P2widgets + 1] = cbMinimap
local cbKeys = Check(P2, "顯示按鍵提示視窗", "浮動視窗列出每個序列綁定的按鍵，觸發中的會發亮（/sc keys）",
    function() return SeqCastDB.keyPanel end,
    function(v) SeqCastDB.keyPanel = v; ns.RefreshKeys() end)
cbKeys:SetPoint("TOPLEFT", 220, -74)
P2widgets[#P2widgets + 1] = cbKeys
-- 遊戲的錯誤語音／紅字（連按序列時技能還在冷卻、能量不足會一直出聲）
local cbMute = Check(P2, "關閉錯誤語音", "關掉遊戲的錯誤語音：「技能還沒準備好」「我還不能那麼做」「能量不足」等（技能冷卻中按下去的聲音）。\n取消勾選就恢復。",
    function() return SeqCastDB.muteErrorSpeech end,
    function(v) SeqCastDB.muteErrorSpeech = v and true or false; ns.ApplyErrorMute() end)
cbMute:SetPoint("TOPLEFT", 170, -122)
P2widgets[#P2widgets + 1] = cbMute
local cbErrText = Check(P2, "隱藏紅色錯誤字", "畫面中間的紅色錯誤訊息（法術還沒準備好、超出範圍…）也不顯示。\n注意：背包滿了之類的提示也會看不到。",
    function() return SeqCastDB.hideErrorText end,
    function(v) SeqCastDB.hideErrorText = v and true or false; ns.ApplyErrorMute() end)
cbErrText:SetPoint("TOPLEFT", 320, -122)
P2widgets[#P2widgets + 1] = cbErrText
-- 讀條提前按（/stopcasting）
local cbEarly = Check(P2, "讀條提前按", "讀條技能的最後一段（DragonUI 施法條上的紅色延遲區域）伺服器其實已經放完了，只是畫面還沒讀完。\n" ..
    "打勾後每個序列前面自動加 /stopcasting：在紅色區域按下去，下一個技能馬上送出，不用等畫面讀完。\n" ..
    "|cffff6060注意：還沒到紅色區域就按，會把正在讀的技能打斷；讀條時一直連按的話技能會讀不完。\n" ..
    "引導技能（心靈鞭笞、秘法飛彈…）引導中按下去也會停掉，就算下一個技能放不出來也一樣。|r\n沒在讀條時按，跟原本一樣。",
    function() return SeqCastDB.earlySend end,
    function(v)
        SeqCastDB.earlySend = v and true or false
        for name in pairs(SeqCastDB.seqs) do ns.ApplySequence(name) end -- 戰鬥中會自動延到脫離戰鬥
    end)
cbEarly:SetPoint("TOPLEFT", 470, -122)
P2widgets[#P2widgets + 1] = cbEarly

-- 選擇序列的下拉選單
local seqMenuFrame = CreateFrame("Frame", "SeqCastSeqMenu", UIParent, "UIDropDownMenuTemplate")
local function ShowSeqMenu(anchor, onPick)
    local names = {}
    for n in pairs(SeqCastDB.seqs) do
        if ns.SeqForMyClass(n) then names[#names + 1] = n end
    end
    table.sort(names)
    local menu = {
        { text = "選擇序列（" .. ns.ClassLabel(ns.MyClass()) .. "）", isTitle = true, notCheckable = true },
        { text = "（無）", notCheckable = true, func = function() onPick("") end },
    }
    for _, n in ipairs(names) do
        local key = ns.SeqKeyText(n)
        menu[#menu + 1] = {
            text = n .. (key and ("  |cff00ff00[" .. key .. "]|r") or "  |cff888888未綁定|r"),
            notCheckable = true,
            func = function() onPick(n) end,
        }
    end
    EasyMenu(menu, seqMenuFrame, anchor, 0, 0, "MENU")
end

local lKick = Label(P2, "打斷用序列：", "GameFontHighlightSmall")
lKick:SetPoint("TOPLEFT", 450, -102)
local kickBox = Input(P2, 90)
kickBox:SetPoint("LEFT", lKick, "RIGHT", 8, 0)
kickBox:SetScript("OnEditFocusLost", function(self)
    ns.SetInterruptSeq(ns.trim(self:GetText() or "")) -- 依目前職業記錄
end)
local bKickPick = Button(P2, "選擇", 46, function(self)
    ShowSeqMenu(self, function(n)
        ns.SetInterruptSeq(n)
        kickBox:SetText(n)
    end)
end)
bKickPick:SetPoint("LEFT", kickBox, "RIGHT", 4, 0)
kickBox.Refresh = function(self) self:SetText(ns.GetInterruptSeq() or "") end
P2widgets[#P2widgets + 1] = kickBox

local scaleSlider = Slider(P2, "警示框大小", 0.5, 2, 0.1, "%.1f", 170,
    function() return SeqCastDB.scale or 1 end,
    function(v) SeqCastDB.scale = v; ns.Alerts.ApplyScale() end)
scaleSlider:SetPoint("TOPLEFT", 460, -30)
P2widgets[#P2widgets + 1] = scaleSlider

local bLock
bLock = Button(P2, "解鎖警示框", 100, function()
    ns.Alerts.SetLocked(not SeqCastDB.locked)
    bLock:SetText(SeqCastDB.locked and "解鎖警示框" or "鎖定警示框")
end)
bLock:SetPoint("TOPLEFT", 450, -70)
local bTest = Button(P2, "測試警示", 90, function() ns.Alerts.Test() end)
bTest:SetPoint("LEFT", bLock, "RIGHT", 5, 0)

local sec2 = Label(P2, "技能警示／觸發規則")
sec2:SetPoint("TOPLEFT", 0, -128)

local selectedRule
local ruleKey, ruleMsg, ruleSound, ruleSeq

local ruleList = List(P2, 15, 19, 400, true,
    function(r, key)
        local rule = SeqCastDB.alerts[key]
        local label, id = SpellLabel(key)
        r.icon:SetTexture(SpellIcon(id, key))
        r.text:SetText(label .. "  →  |cffff8000" .. (rule and rule.msg or "") .. "|r")
        local k = rule and rule.seq and ns.SeqKeyText(rule.seq)
        r.right:SetText((k and ("|cff00ff00" .. k .. "|r ") or "") .. (rule and rule.sound == false and "靜音" or ""))
        if key == selectedRule then r.sel:Show() else r.sel:Hide() end
    end,
    function(key) Ed.SelectRule(key) end)
ruleList:SetPoint("TOPLEFT", 0, -146)

local lKey = Label(P2, "技能名稱或 ID", "GameFontHighlightSmall")
lKey:SetPoint("TOPLEFT", 416, -150)
ruleKey = Input(P2, 220)
ruleKey:SetPoint("TOPLEFT", 422, -166)
local lMsg = Label(P2, "提示文字（例如：炎爆術、快打斷）", "GameFontHighlightSmall")
lMsg:SetPoint("TOPLEFT", 416, -196)
ruleMsg = Input(P2, 220)
ruleMsg:SetPoint("TOPLEFT", 422, -212)
local lSeq = Label(P2, "對應序列（提示會顯示它的按鍵）", "GameFontHighlightSmall")
lSeq:SetPoint("TOPLEFT", 416, -240)
ruleSeq = Input(P2, 166)
ruleSeq:SetPoint("TOPLEFT", 422, -256)
local bSeqPick = Button(P2, "選擇", 50, function(self)
    ShowSeqMenu(self, function(n) ruleSeq:SetText(n) end)
end)
bSeqPick:SetPoint("LEFT", ruleSeq, "RIGHT", 4, 0)
ruleSound = CreateFrame("CheckButton", "SeqCastUIRuleSound", P2, "OptionsCheckButtonTemplate")
SeqCastUIRuleSoundText:SetText("播放音效")
ruleSound:SetPoint("TOPLEFT", 414, -278)

local function RefreshRules()
    local keys = {}
    for k in pairs(SeqCastDB.alerts) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return SpellLabel(a) < SpellLabel(b) end)
    ruleList.items = keys
    ruleList:Update()
end

function Ed.SelectRule(key)
    selectedRule = key
    local rule = key and SeqCastDB.alerts[key]
    ruleKey:SetText(key or "")
    ruleMsg:SetText(rule and rule.msg or "")
    ruleSeq:SetText(rule and rule.seq or "")
    ruleSound:SetChecked(not rule or rule.sound ~= false)
    RefreshRules()
end

local bRuleSave = Button(P2, "新增 / 更新", 100, function()
    local key = ns.trim(ruleKey:GetText() or "")
    if key == "" then
        Print("請輸入技能名稱或 ID。")
        return
    end
    local msg = ns.trim(ruleMsg:GetText() or "")
    if msg == "" then msg = "注意！" end
    local seq = ns.trim(ruleSeq:GetText() or "")
    if seq ~= "" and not SeqCastDB.seqs[seq] then
        Print("注意：找不到序列「" .. seq .. "」，提示會先顯示「未綁定」。")
    end
    local old = SeqCastDB.alerts[selectedRule or key] or SeqCastDB.alerts[key]
    if selectedRule and selectedRule ~= key then SeqCastDB.alerts[selectedRule] = nil end
    SeqCastDB.alerts[key] = {
        msg = msg, seq = seq ~= "" and seq or nil,
        sound = ruleSound:GetChecked() and true or false,
        minStacks = old and old.minStacks or nil,   -- 疊層條件（例如漩渦武器 5 層）保留
    }
    Ed.SelectRule(key)
end)
bRuleSave:SetPoint("TOPLEFT", 418, -312)
local bRuleDel = Button(P2, "刪除", 70, function()
    if selectedRule then
        SeqCastDB.alerts[selectedRule] = nil
        Ed.SelectRule(nil)
    end
end)
bRuleDel:SetPoint("LEFT", bRuleSave, "RIGHT", 5, 0)
local bRuleNew = Button(P2, "清空", 60, function() Ed.SelectRule(nil); ruleKey:SetFocus() end)
bRuleNew:SetPoint("LEFT", bRuleDel, "RIGHT", 5, 0)

local ruleHelp = Label(P2, "• 你身上的觸發（焦炎之痕等）會在畫面中央\n  顯示大圖示＋對應序列的按鍵。\n• 怪物技能：到「紀錄」分頁點一下即可帶入 ID。", "GameFontHighlightSmall")
ruleHelp:SetPoint("TOPLEFT", 418, -346)
ruleHelp:SetWidth(230)

function P2:Refresh()
    for _, w in ipairs(P2widgets) do w:Refresh() end
    bLock:SetText(SeqCastDB.locked and "解鎖警示框" or "鎖定警示框")
    if selectedRule and not SeqCastDB.alerts[selectedRule] then selectedRule = nil end
    Ed.SelectRule(selectedRule)
end

------------------------------------------------------------
-- 分頁 3：DBM
------------------------------------------------------------
do -- 分頁 3 區塊（釋放 local）
local P3 = AddPage("DBM")
local P3widgets = {}

local dbmStatus = Label(P3, "")
dbmStatus:SetPoint("TOPLEFT", 0, -6)

local checks3 = {
    { "啟用 DBM 聯動", "DBM 警告同時顯示在 SeqCast 警示框，並加上動作提示", -30,
        function() return SeqCastDB.dbm end,
        function(v) SeqCastDB.dbm = v; if v then ns.DBM.Hook() end end },
    { "也轉發一般警告", "關閉時只轉發 DBM 特別警告", -56,
        function() return not SeqCastDB.dbmSpecialOnly end,
        function(v) SeqCastDB.dbmSpecialOnly = not v end },
    { "SeqCast 也播放音效", "DBM 自己會播音效，通常不需要開", -82,
        function() return SeqCastDB.dbmSound end,
        function(v) SeqCastDB.dbmSound = v end },
}
for _, c in ipairs(checks3) do
    local cb = Check(P3, c[1], c[2], c[4], c[5])
    cb:SetPoint("TOPLEFT", 0, c[3])
    P3widgets[#P3widgets + 1] = cb
end

local preSlider = Slider(P3, "計時條預警（秒，0＝關）", 0, 10, 1, "%d", 260,
    function() return SeqCastDB.dbmPrewarn or 0 end,
    function(v) SeqCastDB.dbmPrewarn = v end)
preSlider:SetPoint("TOPLEFT", 10, -136)
P3widgets[#P3widgets + 1] = preSlider

local dbmHelp = Label(P3,
    "• DBM 特別警告會依類型加上提示：打斷！／閃避！／開減傷！／嘲諷！／驅散！／換目標！／在你身上！\n" ..
    "• 如果該技能在「警示」分頁有規則，就改顯示你自己寫的提示文字。\n" ..
    "• 計時條預警只對有警示規則的技能生效：DBM 計時條結束前 N 秒先顯示倒數。",
    "GameFontHighlight")
dbmHelp:SetPoint("TOPLEFT", 0, -190)
dbmHelp:SetWidth(640)

local bDbmTest = Button(P3, "測試警示", 90, function() ns.Alerts.Test() end)
bDbmTest:SetPoint("TOPLEFT", 0, -270)

function P3:Refresh()
    local ok = DBM and DBM.RegisterCallback
    dbmStatus:SetText(ok and "|cff00ff00已偵測到 DBM|r" or "|cffff2020未偵測到 DBM（或版本不支援），此分頁設定不會生效|r")
    for _, w in ipairs(P3widgets) do w:Refresh() end
end
end -- 分頁 3 區塊結束

------------------------------------------------------------
-- 分頁 4：紀錄
------------------------------------------------------------
local P4 = AddPage("紀錄")

local EVENT_LABEL = {
    SPELL_CAST_START = "讀條", SPELL_CAST_SUCCESS = "施放",
    SPELL_AURA_APPLIED = "光環", SPELL_SUMMON = "召喚",
}

local lFilter = Label(P4, "搜尋：")
lFilter:SetPoint("TOPLEFT", 0, -10)
local filterBox = Input(P4, 200)
filterBox:SetPoint("LEFT", lFilter, "RIGHT", 10, 0)

local logList = List(P4, 19, 20, 660, true,
    function(r, e)
        r.icon:SetTexture(SpellIcon(e.id, e.name))
        local ruled = ns.Alerts.GetRule(e.id, e.name)
        r.text:SetText((e.name or "?") .. " |cff888888(ID " .. tostring(e.id or "?") .. ")|r  -  " ..
            (e.caster or "?") .. (ruled and "  |cffff8000[已設警示]|r" or ""))
        r.right:SetText((EVENT_LABEL[e.event] or "") .. " x" .. (e.count or 0))
        r.sel:Hide()
    end,
    function(e)
        Ed.ShowPage(2)
        Ed.SelectRule(nil)
        ruleKey:SetText(e.id and tostring(e.id) or (e.name or ""))
        ruleMsg:SetFocus()
    end,
    function(e, row)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        if e.id then
            GameTooltip:SetHyperlink("spell:" .. e.id)
        else
            GameTooltip:SetText(e.name or "?")
        end
        GameTooltip:AddLine("點一下：加入警示規則", 0, 1, 0)
        GameTooltip:Show()
    end)
logList:SetPoint("TOPLEFT", 0, -36)

local function RefreshLog()
    local filter = (filterBox:GetText() or ""):lower()
    local list = {}
    for _, e in pairs(SeqCastDB.log) do
        local hay = ((e.name or "") .. " " .. (e.caster or "") .. " " .. tostring(e.id or "")):lower()
        if filter == "" or hay:find(filter, 1, true) then list[#list + 1] = e end
    end
    table.sort(list, function(a, b) return (a.last or 0) > (b.last or 0) end)
    logList.items = list
    logList:Update()
end
filterBox:SetScript("OnTextChanged", RefreshLog)

StaticPopupDialogs["SEQCAST_CLEARLOG"] = {
    text = "確定清除所有技能紀錄？",
    button1 = YES,
    button2 = NO,
    OnAccept = function() wipe(SeqCastDB.log); RefreshLog() end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local bClear = Button(P4, "清除紀錄", 90, function() StaticPopup_Show("SEQCAST_CLEARLOG") end)
bClear:SetPoint("TOPRIGHT", 0, -6)
local bRefresh = Button(P4, "重新整理", 90, RefreshLog)
bRefresh:SetPoint("RIGHT", bClear, "LEFT", -5, 0)

local logHelp = Label(P4, "和怪物戰鬥後，這裡會列出牠們用過的技能。滑鼠指著可看技能說明，點一下即可加入警示規則。", "GameFontHighlightSmall")
logHelp:SetPoint("BOTTOMLEFT", 0, 0)

P4.Refresh = RefreshLog

------------------------------------------------------------
-- 分頁 5：按鍵配置（用途 → 按鍵，所有天賦共用）
------------------------------------------------------------
do -- 分頁 5 區塊（釋放 local）
local P5 = AddPage("按鍵配置")

local p5Title = Label(P5, "設定一次，所有天賦都用同一套按鍵（換天賦自動切換成該天賦的序列）")
p5Title:SetPoint("TOPLEFT", 0, -6)
local p5Sub = Label(P5, "左鍵：設定按鍵（可用滑鼠中鍵／側鍵，ESC 取消）　右鍵：清除。改完立即套用。", "GameFontHighlightSmall")
p5Sub:SetPoint("TOPLEFT", 0, -26)

local function SetProfileKey(role, key)
    if InCombatLockdown() then
        Print("戰鬥中無法修改按鍵配置。")
        return
    end
    local old = { [role] = SeqCastDB.keyProfile[role] }   -- 各用途原本的按鍵：用舊鍵的序列才換
    if key then
        -- 同一顆鍵不能給兩個用途（同一個天賦裡會互相搶）
        for _, r in ipairs(ns.ROLES) do
            if r.key ~= role and SeqCastDB.keyProfile[r.key] == key then
                old[r.key] = key
                SeqCastDB.keyProfile[r.key] = nil
                Print("「" .. r.label .. "」原本也用 " .. ns.KeyText(key) .. "，已清除。")
            end
        end
    end
    SeqCastDB.keyProfile[role] = key
    ns.ApplyKeyProfile(old)
end

local roleButtons = {}
for i, r in ipairs(ns.ROLES) do
    -- 3 欄 × 5 列
    local col = math.floor((i - 1) / 5) * 220
    local row = (i - 1) % 5
    local y = -56 - row * 36
    local lbl = Label(P5, r.label, "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", col, y - 6)
    lbl:SetWidth(118)
    local role = r.key
    local b = Button(P5, "", 92, nil)
    b:SetPoint("TOPLEFT", col + 120, y)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
    local cap = false
    local function show()
        local k = SeqCastDB.keyProfile[role]
        b:SetText(k and ns.KeyText(k) or "|cff888888未設定|r")
    end
    local function stop()
        cap = false
        b:EnableKeyboard(false)
        b:SetScript("OnKeyDown", nil)
        show()
    end
    b:SetScript("OnClick", function(self, mouse)
        if cap then
            stop()
            if MOUSE_KEYS[mouse] then SetProfileKey(role, MOUSE_KEYS[mouse]); Ed.RefreshRoles() end
            return
        end
        if mouse == "RightButton" then
            SetProfileKey(role, nil)
            Ed.RefreshRoles()
            return
        end
        cap = true
        self:SetText("請按按鍵...")
        self:EnableKeyboard(true)
        self:SetScript("OnKeyDown", function(btn, key)
            if key:find("SHIFT") or key:find("CTRL") or key:find("ALT") or key == "UNKNOWN" then return end
            stop()
            if key == "ESCAPE" then return end
            SetProfileKey(role, key)
            Ed.RefreshRoles()
        end)
    end)
    -- 滑鼠指著：列出目前職業用這個用途的序列
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(r.label)
        local any = false
        for name, d in pairs(SeqCastDB.seqs) do
            if d.role == role and ns.SeqForMyClass(name) then
                any = true
                GameTooltip:AddDoubleLine(ns.SequenceLabel(name), ns.SpecLabel(d.class, d.spec), 1, 1, 1, 0.6, 0.6, 0.6)
            end
        end
        if not any then GameTooltip:AddLine("目前職業沒有序列使用這個用途", 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.Show2 = show
    E:HookScript("OnHide", function() if cap then stop() end end)
    roleButtons[#roleButtons + 1] = b
end

function Ed.RefreshRoles()
    for _, b in ipairs(roleButtons) do b.Show2() end
end

local p5Help = Label(P5,
    "• 匯入範本時，每個序列會自動帶入用途（例如：火焰的活體爆彈＝DoT 1、冰霜的腦部凍結＝觸發 1）。\n" ..
    "• 自己寫的序列：在「序列」分頁按「用途」按鈕指定。\n" ..
    "• 在「序列」分頁替有用途的序列「綁定按鍵」，也會同步更新這裡和其他天賦。\n" ..
    "• 注意：Q／E 預設是左右平移，W/A/S/D 是移動，綁上去會取代原本功能。", "GameFontHighlightSmall")
p5Help:SetPoint("TOPLEFT", 0, -250)
p5Help:SetWidth(640)

local bReapply = Button(P5, "全部重新套用", 120, function() ns.ApplyKeyProfile() end)
bReapply:SetPoint("TOPLEFT", 0, -360)

-- 建議配置：只補「未設定」的用途，不會蓋掉你已經設好的
local SUGGEST = {
    main = "F", dot1 = "Q", dot2 = "E", proc1 = "R", proc2 = "X",
    burst = "G", burst2 = "H", mana1 = "Z", mana2 = "C", interrupt = "T", aoe = "V", aoe2 = "B",
}
local bSuggest = Button(P5, "套用建議配置", 130, function()
    if InCombatLockdown() then
        Print("戰鬥中無法修改按鍵配置。")
        return
    end
    local used = {}
    for _, k in pairs(SeqCastDB.keyProfile) do used[k] = true end
    local n = 0
    for role, k in pairs(SUGGEST) do
        if not SeqCastDB.keyProfile[role] and not used[k] then
            SeqCastDB.keyProfile[role] = k
            used[k] = true
            n = n + 1
        end
    end
    Print(format("已補上 %d 個建議按鍵（F 主輸出、R 觸發、G 爆發、T 打斷、Q/E DoT…）。", n))
    ns.ApplyKeyProfile()
    Ed.RefreshRoles()
end)
bSuggest:SetPoint("LEFT", bReapply, "RIGHT", 8, 0)
bSuggest:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("套用建議配置")
    for _, r in ipairs(ns.ROLES) do
        if SUGGEST[r.key] then GameTooltip:AddDoubleLine(r.label, SUGGEST[r.key], 1, 1, 1, 0.4, 1, 0.4) end
    end
    GameTooltip:AddLine("只補還沒設定的用途，已設定的不會被改。", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
bSuggest:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- 清除遊戲原有的按鍵（只剩 SeqCast 的序列按鍵），可還原
StaticPopupDialogs["SEQCAST_CLEAR_BINDINGS"] = {
    text = "確定要清除快捷列的按鍵嗎？\n\n%s\n\nSeqCast 的序列按鍵不受影響。清除前會自動備份，之後可以按「還原原有按鍵」恢復。",
    button1 = "清除",
    button2 = "取消",
    OnAccept = function(self, data) ns.ClearGameBindings(data) end,
    timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
}
local function ClearButton(text, keepMove, desc)
    local b = Button(P5, text, 140, function()
        local d = StaticPopup_Show("SEQCAST_CLEAR_BINDINGS", desc)
        if d then d.data = keepMove end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text)
        GameTooltip:AddLine(desc, 1, 1, 1, true)
        GameTooltip:AddLine("清除前會自動備份，可以還原。", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end
local bClearKeep = ClearButton("清除快捷列按鍵", true,
    "只取消動作條（快捷列）各格的按鍵、寵物／姿態列、換頁鍵，以及直接綁技能／物品／巨集的鍵。\n人物（C）、背包（B）、地圖、法術書、天賦、移動、聊天、選單等遊戲功能鍵都保留。")
bClearKeep:SetPoint("TOPLEFT", bReapply, "BOTTOMLEFT", 0, -8)
local bRestore = Button(P5, "還原原有按鍵", 120, function() ns.RestoreGameBindings() end)
bRestore:SetPoint("LEFT", bClearKeep, "RIGHT", 8, 0)

P5.Refresh = function() Ed.RefreshRoles() end
end -- 分頁 5 區塊結束

------------------------------------------------------------
-- 分頁 6：配置檔（匯出／匯入、本帳號快照）
------------------------------------------------------------
do -- 分頁 6 區塊（釋放 local）
local P6 = AddPage("配置檔")

-- ========== 配置檔（切換）==========
local h0 = Label(P6, "配置檔：每個角色用一個。切換後序列、按鍵、輪循、亮燈規則、警示、面板外觀全部換成那一份。")
h0:SetPoint("TOPLEFT", 0, -6)
local curLabel = Label(P6, "", "GameFontHighlightSmall")
curLabel:SetPoint("TOPLEFT", 0, -24)

local selSet
local setList
setList = List(P6, 8, 19, 420, false,
    function(r, name)
        local info = ns.SetInfo(name)
        r.text:SetText(name .. (name == ns.activeSet and "  |cff40ff40（使用中）|r" or ""))
        r.right:SetText(format("%d 個序列%s", info.count, info.users ~= "" and ("　" .. info.users) or ""))
        if name == selSet then r.sel:Show() else r.sel:Hide() end
    end,
    function(name)
        selSet = name
        Ed.RefreshProfiles()
    end)
setList:SetPoint("TOPLEFT", 0, -42)

local lName = Label(P6, "名稱：", "GameFontHighlightSmall")
lName:SetPoint("TOPLEFT", setList, "TOPRIGHT", 12, -4)
local nameIn = Input(P6, 150)
nameIn:SetPoint("LEFT", lName, "RIGHT", 8, 0)
local function TypedName() return ns.trim(nameIn:GetText() or "") end

StaticPopupDialogs["SEQCAST_SWITCH_SET"] = {
    text = "切換到配置檔「%s」？\n（目前這份會自動存好，隨時可以切回來）",
    button1 = YES, button2 = NO,
    OnAccept = function(self, data) if ns.SwitchSet(data) then Ed.AfterImport() end end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}
StaticPopupDialogs["SEQCAST_DEL_SET"] = {
    text = "刪除配置檔「%s」？裡面的序列、按鍵、規則都會一起刪掉。",
    button1 = YES, button2 = NO,
    OnAccept = function(self, data) if ns.DeleteSet(data) then selSet = nil Ed.RefreshProfiles() end end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local bSwitch = Button(P6, "切換到選取的配置檔", 150, function()
    if not selSet then Print("請先在左邊選一個配置檔。") return end
    if selSet == ns.activeSet then Print("已經在用這個配置檔了。") return end
    local dlg = StaticPopup_Show("SEQCAST_SWITCH_SET", selSet)
    if dlg then dlg.data = selSet end
end)
bSwitch:SetPoint("TOPLEFT", lName, "BOTTOMLEFT", 0, -10)
local bNewBlank = Button(P6, "新增空白配置檔", 150, function()
    local n = ns.NewSet(TypedName(), "blank")
    if n then selSet = n nameIn:SetText("") Ed.RefreshProfiles() end
end)
bNewBlank:SetPoint("TOPLEFT", bSwitch, "BOTTOMLEFT", 0, -6)
bNewBlank:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("新增空白配置檔")
    GameTooltip:AddLine("用上面「名稱」欄的名字建一份全新的：沒有任何序列、按鍵、輪循、規則，設定是預設值。建好後按「切換」才會用它。", 1, 1, 1, true)
    GameTooltip:Show()
end)
bNewBlank:SetScript("OnLeave", function() GameTooltip:Hide() end)
local bNewCopy = Button(P6, "複製目前的成新配置檔", 150, function()
    local n = ns.NewSet(TypedName(), "copy")
    if n then selSet = n nameIn:SetText("") Ed.RefreshProfiles() end
end)
bNewCopy:SetPoint("TOPLEFT", bNewBlank, "BOTTOMLEFT", 0, -6)
local bRename = Button(P6, "把選取的改名", 150, function()
    if not selSet then Print("請先在左邊選一個配置檔。") return end
    local n = ns.RenameSet(selSet, TypedName())
    if n then selSet = n nameIn:SetText("") Ed.RefreshProfiles() end
end)
bRename:SetPoint("TOPLEFT", bNewCopy, "BOTTOMLEFT", 0, -6)
local bDelSet = Button(P6, "刪除選取的", 150, function()
    if not selSet then Print("請先在左邊選一個配置檔。") return end
    local dlg = StaticPopup_Show("SEQCAST_DEL_SET", selSet)
    if dlg then dlg.data = selSet end
end)
bDelSet:SetPoint("TOPLEFT", bRename, "BOTTOMLEFT", 0, -6)

-- ========== 匯出／匯入 ==========
local h1 = Label(P6, "匯出／匯入配置檔（複製到其他帳號、別台電腦或分享給朋友）：匯出 → 全選 → Ctrl+C；匯入 → 點框框 Ctrl+V → 按匯入")
h1:SetPoint("TOPLEFT", setList, "BOTTOMLEFT", 0, -10)

local boxBg = Panel(P6)
boxBg:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -6)
boxBg:SetPoint("RIGHT", P6, "RIGHT", 0, 0)
boxBg:SetHeight(80)
local sc = CreateFrame("ScrollFrame", "SeqCastProfileScroll", boxBg, "UIPanelScrollFrameTemplate")
sc:SetPoint("TOPLEFT", 8, -8)
sc:SetPoint("BOTTOMRIGHT", -28, 8)
local box = CreateFrame("EditBox", "SeqCastProfileText", sc)
box:SetMultiLine(true)
box:SetAutoFocus(false)
box:SetFontObject(GameFontHighlightSmall)
box:SetWidth(610)
box:SetHeight(60)
box:SetMaxLetters(0)
box:SetScript("OnEscapePressed", box.ClearFocus)
box:SetScript("OnTextChanged", function(self) ScrollingEdit_OnTextChanged(self, sc) end)
box:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged)
box:SetScript("OnUpdate", function(self, elapsed) ScrollingEdit_OnUpdate(self, elapsed, sc) end)
sc:SetScrollChild(box)
boxBg:EnableMouse(true)
boxBg:SetScript("OnMouseDown", function() box:SetFocus() end)

local bExp = Button(P6, "匯出目前的配置檔", 130, function()
    ns.SaveActiveSet()
    local str, n = ns.ExportProfile(nil)
    box:SetText(str)
    box:SetFocus()
    box:HighlightText()
    Print(format("已產生配置檔「%s」的文字（%d 個序列），已全選，按 Ctrl+C 複製。", ns.activeSet or "?", n))
end)
bExp:SetPoint("TOPLEFT", boxBg, "BOTTOMLEFT", 0, -6)
local bSelAll = Button(P6, "全選", 50, function() box:SetFocus() box:HighlightText() end)
bSelAll:SetPoint("LEFT", bExp, "RIGHT", 5, 0)
local bImpNew = Button(P6, "匯入成新配置檔", 120, function()
    local n = TypedName()
    if n == "" then n = "匯入 " .. date("%m-%d %H:%M") end
    if ns.ImportAsNewSet(box:GetText(), n) then selSet = n nameIn:SetText("") Ed.AfterImport() end
end)
bImpNew:SetPoint("LEFT", bSelAll, "RIGHT", 15, 0)
bImpNew:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("匯入成新配置檔")
    GameTooltip:AddLine("用「名稱」欄的名字（空白就自動取名）建一份新的配置檔放匯入的內容，並切換過去；目前的配置檔不會被動到。", 1, 1, 1, true)
    GameTooltip:Show()
end)
bImpNew:SetScript("OnLeave", function() GameTooltip:Hide() end)
StaticPopupDialogs["SEQCAST_IMPORT_REPLACE"] = {
    text = "確定用匯入的內容「完全取代」目前的配置檔？\n（想保留的話改用「匯入成新配置檔」）",
    button1 = YES, button2 = NO,
    OnAccept = function() if ns.ImportProfile(box:GetText(), true) then ns.SaveActiveSet() Ed.AfterImport() end end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}
local bImpMerge = Button(P6, "合併到目前", 90, function()
    if ns.ImportProfile(box:GetText(), false) then ns.SaveActiveSet() Ed.AfterImport() end
end)
bImpMerge:SetPoint("LEFT", bImpNew, "RIGHT", 5, 0)
local bImpReplace = Button(P6, "取代目前", 80, function() StaticPopup_Show("SEQCAST_IMPORT_REPLACE") end)
bImpReplace:SetPoint("LEFT", bImpMerge, "RIGHT", 5, 0)
local bClear = Button(P6, "清空", 50, function() box:SetText("") end)
bClear:SetPoint("LEFT", bImpReplace, "RIGHT", 5, 0)

-- ========== 舊的快照（含其他帳號同步來的）==========
local h2 = Label(P6, "舊版快照／其他帳號同步來的（選一個按「變成配置檔」就能切換使用）", "GameFontHighlightSmall")
h2:SetPoint("TOPLEFT", bExp, "BOTTOMLEFT", 0, -10)
local selSnap
local snapList
snapList = List(P6, 3, 19, 420, false,
    function(r, name)
        local p = SeqCastDB.profiles[name]
        r.text:SetText(name)
        r.right:SetText(p and format("%s　%d 個序列", p.time or "", p.count or 0) or "")
        if name == selSnap then r.sel:Show() else r.sel:Hide() end
    end,
    function(name) selSnap = name Ed.RefreshProfiles() end)
snapList:SetPoint("TOPLEFT", h2, "BOTTOMLEFT", 0, -4)
local bSnapToSet = Button(P6, "變成配置檔", 100, function()
    local p = selSnap and SeqCastDB.profiles[selSnap]
    if not p then Print("請先選一個快照。") return end
    local n = TypedName()
    if n == "" then n = selSnap end
    if ns.ImportAsNewSet(p.text, n) then selSet = n nameIn:SetText("") Ed.AfterImport() end
end)
bSnapToSet:SetPoint("TOPLEFT", snapList, "TOPRIGHT", 12, 0)
local bSnapDel = Button(P6, "刪除快照", 100, function()
    if selSnap then SeqCastDB.profiles[selSnap] = nil selSnap = nil Ed.RefreshProfiles() end
end)
bSnapDel:SetPoint("TOPLEFT", bSnapToSet, "BOTTOMLEFT", 0, -6)

function Ed.RefreshProfiles()
    setList.items = ns.SetNames()
    setList:Update()
    SeqCastDB.profiles = SeqCastDB.profiles or {}
    local names = {}
    for n in pairs(SeqCastDB.profiles) do names[#names + 1] = n end
    table.sort(names)
    snapList.items = names
    snapList:Update()
    curLabel:SetText("這隻角色（" .. ns.CharKey() .. "）目前用：|cff40ff40" .. (ns.activeSet or "?") .. "|r")
end

-- 匯入、切換後：重新整理其他分頁
function Ed.AfterImport()
    P1.loaded = nil
    Ed.RefreshProfiles()
    if Ed.RefreshSeqList then Ed.RefreshSeqList() end
end
P6.Refresh = function() Ed.RefreshProfiles() end
end -- 分頁 6 區塊結束

------------------------------------------------------------
-- 分頁 7：面板外觀（按鍵文字、大圖示、序列名稱、小圖示：各自開關、大小、寬度、間距）
------------------------------------------------------------
do -- 分頁 7 區塊（釋放 local）
local P7 = AddPage("面板外觀")
local p7w = {}

-- 版面（分頁內容區 660×446）：左邊一欄是項目名稱（x=0），勾勾在 x=72，滑桿從 x=180 開始；每一列固定高度，不互相疊
local p7Title = Label(P7, "浮動按鍵面板的外觀：每一項都可以打勾開關、調整大小，改了馬上套用（戰鬥中改的脫離戰鬥後套用）。列高、面板寬度會跟著開著的項目自動調整。", "GameFontHighlightSmall")
p7Title:SetPoint("TOPLEFT", 0, -4)
p7Title:SetWidth(380)
local bArrange = Button(P7, "拖拉排列各框…", 130, function() if Ed.ToggleArrange then Ed.ToggleArrange() end end)
bArrange:SetPoint("TOPRIGHT", P7, "TOPRIGHT", 0, -2)
bArrange:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("拖拉排列浮動面板")
    GameTooltip:AddLine("第 1～4 框並排，直接拖序列到別的框、或調整順序；每一列可以勾選要不要顯示（也可以打 /sc arrange）。", 1, 1, 1, true)
    GameTooltip:Show()
end)
bArrange:SetScript("OnLeave", function() GameTooltip:Hide() end)
local function LGet(key) return function() return ns.Keys.Layout()[key] end end
local function LSet(key)
    return function(v)
        ns.Keys.Layout()[key] = v
        ns.RefreshKeys()
    end
end
local COL_CHECK, COL_S1, COL_S2, SW = 72, 180, 420, 200

-- 一組：標題＋「顯示」＋滑桿（最多兩個）
local function Group(title, y, onKey, sliders, tip)
    local h = Label(P7, title)
    h:SetPoint("TOPLEFT", 0, y)
    local cb = Check(P7, "顯示", tip, LGet(onKey), LSet(onKey))
    cb:SetPoint("TOPLEFT", COL_CHECK, y + 6)
    p7w[#p7w + 1] = cb
    for i, s in ipairs(sliders) do
        local sl = Slider(P7, s[1], s[2], s[3], 1, "%d", SW, LGet(s[4]), LSet(s[4]))
        sl:SetPoint("TOPLEFT", (i == 1) and COL_S1 or COL_S2, y - 2)
        p7w[#p7w + 1] = sl
    end
end
-- 一列勾勾：{ { 文字, 說明, get, set, x }, ... }
local function CheckRow(title, y, items)
    local h = Label(P7, title)
    h:SetPoint("TOPLEFT", 0, y)
    for _, it in ipairs(items) do
        local cb = Check(P7, it[1], it[2], it[3], it[4])
        cb:SetPoint("TOPLEFT", it[5], y + 6)
        p7w[#p7w + 1] = cb
    end
end

local NOCLICK = "關掉時那部分不能點擊施放（按鍵照常有效）。"
Group("按鍵文字", -56, "keyOn", { { "大小", 8, 40, "keySize" }, { "寬度", 16, 120, "keyW" } })
Group("大圖示", -100, "bigOn", { { "大小", 14, 72, "bigSize" } }, NOCLICK)
Group("序列名稱", -144, "textOn", { { "文字大小", 7, 28, "textSize" }, { "寬度", 30, 320, "textW" } })
Group("小圖示", -188, "miniOn", { { "大小", 10, 48, "miniSize" }, { "間距", 0, 16, "miniGap" } }, NOCLICK)

-- 冷卻
CheckRow("冷卻", -230, {
    { "顯示公共冷卻（GCD）轉圈", "大小圖示在公共冷卻時也轉一圈（真正的冷卻一定會顯示，數字倒數只給真正的冷卻）。", LGet("gcdOn"), LSet("gcdOn"), COL_CHECK },
    { "冷卻倒數秒數", "冷卻中的大小圖示上顯示剩餘秒數（不到 5 秒變紅、不到 1 分鐘變黃）。", LGet("cdNum"), LSet("cdNum"), 300 },
})
-- 鍵盤快捷列（另一個插件 KeyBoardBar）：在這裡也可以切換
local function KbbGet(key, default) return function()
    local db = KeyBoardBarDB
    if not db then return false end
    if db[key] == nil then return default end
    return db[key] ~= false
end end
CheckRow("鍵盤快捷列", -256, {
    { "顯示鍵盤快捷列", "打開／關閉浮動的鍵盤快捷列（/kb 也可以）。戰鬥中會等脫離戰鬥再切換。", KbbGet("shown", true), function(v)
        if KeyBoardBar_Show then KeyBoardBar_Show(v) end
        if KeyBoardBar_SyncOptions then KeyBoardBar_SyncOptions() end
    end, COL_CHECK + 30 },
    { "鍵盤快捷列也轉 GCD", "鍵盤快捷列的每顆鍵在公共冷卻時也轉一圈（鍵盤快捷列自己的設定裡也有）。", KbbGet("gcdAnim", true), function(v)
        if KeyBoardBarDB then KeyBoardBarDB.gcdAnim = v end
        if KeyBoardBar_SyncOptions then KeyBoardBar_SyncOptions() end
    end, 300 },
})
-- 跑馬燈：白光繞著外框跑（像 DBM 的提示）
CheckRow("跑馬燈", -282, {
    { "觸發／缺 DoT 時", "一道白光繞著那一列的外框跑，比閃爍更明顯。", LGet("antsOn"), LSet("antsOn"), COL_CHECK },
    { "冷卻好了（藍光）時", "爆發、保命技能冷卻好了的時候也跑。", LGet("antsCD"), LSet("antsCD"), 230 },
})
local slA = Slider(P7, "跑馬燈速度", 20, 200, 10, "%d", 150, LGet("antsSpeed"), LSet("antsSpeed"))
slA:SetPoint("TOPLEFT", 490, -286)
p7w[#p7w + 1] = slA

-- 亮度（%）：每一種各自調，一列三個
local function Bright(title, key, x, y)
    local sl = Slider(P7, title, 0, 100, 5, "%d%%", 160, LGet(key), LSet(key))
    sl:SetPoint("TOPLEFT", x, y)
    p7w[#p7w + 1] = sl
end
local bh = Label(P7, "亮度")
bh:SetPoint("TOPLEFT", 0, -332)
Bright("進度條（buff／DoT）", "brightBar", 80, -336)
Bright("亮燈的底色", "brightHl", 285, -336)
Bright("觸發光框（金／橘）", "brightProc", 490, -336)
Bright("冷卻好了光框（藍）", "brightCD", 80, -380)
Bright("沒亮的列", "brightDim", 285, -380)

-- 斷法提示（像 WA／Gnosis）：心靈鞭笞、秘法飛彈、吸取生命／靈魂每跳完一下，有更重要的事就提示斷掉
CheckRow("斷法提示", -418, {
    { "啟用", "引導心靈鞭笞、秘法飛彈、吸取生命、吸取靈魂時，每跳完一下（已扣掉延遲），面板上如果有觸發、缺 DoT 或冷卻好了的技能，就提示你現在斷掉引導改放那一個。\n只是提示，不會自動施放；/sc clip 可以檢查目前的判斷。", LGet("clipOn"), LSet("clipOn"), COL_CHECK },
    { "面板發亮", "該放的那一列變成白光＋跑馬燈。", LGet("clipPanel"), LSet("clipPanel"), 140 },
    { "畫面中央", "畫面中央顯示「斷！」和要放的技能圖示、按鍵（預設關）。", LGet("clipCenter"), LSet("clipCenter"), 245 },
    { "音效", "提示時播一聲短音效。", LGet("clipSound"), LSet("clipSound"), 350 },
})
local slC = Slider(P7, "第幾跳後才提示", 1, 4, 1, "%d", 150, LGet("clipTick"), LSet("clipTick"))
slC:SetPoint("TOPLEFT", 490, -416)
p7w[#p7w + 1] = slC

local bReset = Button(P7, "恢復預設外觀", 130, function()
    SeqCastDB.panelLayout = nil
    ns.Keys.Layout()
    ns.RefreshKeys()
    for _, w in ipairs(p7w) do w:Refresh() end
end)
bReset:SetPoint("TOPRIGHT", P7, "TOPRIGHT", -136, -2)

P7.Refresh = function()
    for _, w in ipairs(p7w) do w:Refresh() end
end
end -- 分頁 7 區塊結束

------------------------------------------------------------
-- 分頁 8：其他角色（像 ElvUI：選別的角色的設定拿來用；包含其他帳號）
------------------------------------------------------------
do -- 分頁 8 區塊（釋放 local）
local P8 = AddPage("其他角色")

local p8Title = Label(P8, "讀取其他角色的設定（同帳號的角色本來就共用；這裡可以選「其他帳號」的角色）")
p8Title:SetPoint("TOPLEFT", 0, -6)
local p8Help = Label(P8, "|cff888888其他帳號的資料要先同步：關掉遊戲 → 執行遊戲資料夾裡的 SeqCastSync_Launch.bat（同步完會自動開遊戲）。\n" ..
    "清單是上次同步時的設定；該帳號登入過新版 SeqCast 一次之後，這裡才看得到它的角色名字。|r", "GameFontHighlightSmall")
p8Help:SetPoint("TOPLEFT", p8Title, "BOTTOMLEFT", 0, -6)
p8Help:SetWidth(660)

local CLS_NAME = LOCALIZED_CLASS_NAMES_MALE or {}
local selRow
local rowsData = {}

local accList
accList = List(P8, 12, 19, 660, false,
    function(r, item)
        local who
        if item.char then
            local c = item.class and RAID_CLASS_COLORS[item.class]
            local color = c and format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or "|cffffffff"
            who = color .. item.char .. "|r" .. (item.class and ("（" .. (CLS_NAME[item.class] or item.class) .. "）") or "")
        else
            who = "|cffaaaaaa（還沒記錄角色名字）|r"
        end
        r.text:SetText(who .. (item.mine and "　|cff66ccff目前帳號|r" or ""))
        r.right:SetText(format("帳號 %s｜%d 個序列｜同步 %s", item.acc, item.count, item.synced or "?"))
        if item == selRow then r.sel:Show() else r.sel:Hide() end
    end,
    function(item)
        selRow = item
        accList:Update()
    end)
accList:SetPoint("TOPLEFT", p8Help, "BOTTOMLEFT", 0, -8)

local empty = Label(P8, "|cffff8800還沒有其他帳號的資料。請關掉遊戲，執行遊戲資料夾裡的 SeqCastSync_Launch.bat。|r", "GameFontHighlightSmall")
empty:SetPoint("TOPLEFT", accList, "TOPLEFT", 10, -10)

local function Refresh()
    wipe(rowsData)
    for _, a in ipairs(ns.SharedAccounts()) do
        if #a.chars == 0 then
            rowsData[#rowsData + 1] = { acc = a.acc, count = a.count, synced = a.synced, mine = a.mine }
        else
            for _, c in ipairs(a.chars) do
                rowsData[#rowsData + 1] = { acc = a.acc, count = a.count, synced = a.synced, mine = a.mine,
                    char = c.name, class = c.class }
            end
        end
    end
    selRow = nil
    accList.items = rowsData
    accList:Update()
    if #rowsData == 0 then empty:Show() else empty:Hide() end
end

local function Selected()
    if not selRow then
        Print("請先在清單選一個角色。")
        return
    end
    return selRow
end

StaticPopupDialogs["SEQCAST_SHARED_REPLACE"] = {
    text = "用帳號 %s 的設定「完全取代」目前所有設定？\n（建議先到「配置檔」分頁儲存目前設定備份）",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data)
        if ns.ImportShared(data, true) and Ed.AfterImport then Ed.AfterImport() end
    end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local function Tip(b, title, text)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local bClass = Button(P8, "匯入我這個職業的序列", 170, function()
    local s = Selected()
    if s and ns.ImportShared(s.acc, false, ns.MyClass()) and Ed.AfterImport then Ed.AfterImport() end
end)
bClass:SetPoint("TOPLEFT", accList, "BOTTOMLEFT", 0, -10)
Tip(bClass, "匯入我這個職業的序列（合併）", "只拿那個帳號裡「跟你現在同職業」和「通用」的序列、亮燈條件；你其他職業的設定不動。同名的序列會被覆蓋。")

local bMerge = Button(P8, "全部合併", 100, function()
    local s = Selected()
    if s and ns.ImportShared(s.acc, false) and Ed.AfterImport then Ed.AfterImport() end
end)
bMerge:SetPoint("LEFT", bClass, "RIGHT", 6, 0)
Tip(bMerge, "全部合併", "保留你現在的序列，加入那個帳號所有職業的序列；同名的會被覆蓋。")

local bReplace = Button(P8, "完全取代", 100, function()
    local s = Selected()
    if not s then return end
    local d = StaticPopup_Show("SEQCAST_SHARED_REPLACE", s.acc)
    if d then d.data = s.acc end
end)
bReplace:SetPoint("LEFT", bMerge, "RIGHT", 6, 0)
Tip(bReplace, "完全取代", "目前帳號的設定全部換成那個帳號的（會先跳確認）。")

P8.Refresh = Refresh
end -- 分頁 8 區塊結束

------------------------------------------------------------
-- 分頁 9：快捷（中鍵拖出來的獨立快捷）：顯示開關＋使用說明
------------------------------------------------------------
do -- 分頁 9 區塊（釋放 local）
local P9 = AddPage("快捷")
local p9w = {}
local function FL() return ns.Keys and ns.Keys.Floats end
local function FGet(key, invert) return function()
    local f = FL()
    if not f then return false end
    local v = f.Cfg()[key]
    if invert then return not v end
    return v and true or false
end end
local function FSet(key, after) return function(v)
    local f = FL()
    if not f then return end
    f.Cfg()[key] = v
    if after then after(f, v) end
end end

local t9 = Label(P9, "獨立快捷：從按鍵面板、技能書、圖騰列用「滑鼠中鍵」拖出來的單顆按鈕。")
t9:SetPoint("TOPLEFT", 0, -6)

local cbShow = Check(P9, "顯示獨立快捷", "打勾＝顯示；不打勾＝全部藏起來（打怪擋視線時用）。\n藏起來時設定的按鍵照樣能用，拖出新的一顆會自動重新顯示。戰鬥中切換會等脫離戰鬥才套用。",
    function() local f = FL() return f and f.IsShownCfg() or false end,
    function(v) local f = FL() if f then f.SetShown(v) end end)
cbShow:SetPoint("TOPLEFT", 0, -26)
p9w[#p9w + 1] = cbShow

local cbKey = Check(P9, "顯示按鍵", "圖示左上角顯示綁定的按鍵。", FGet("keyOn"), FSet("keyOn", function(f) f.Update() end))
cbKey:SetPoint("TOPLEFT", 220, -26)
p9w[#p9w + 1] = cbKey

local cbTip = Check(P9, "顯示提示", "滑鼠指著獨立快捷時顯示說明（技能內容、左右鍵用法）。\n關掉後只有在編輯模式下才顯示。",
    FGet("tipOff", true), function(v) local f = FL() if f then f.Cfg().tipOff = (not v) or nil end end)
cbTip:SetPoint("TOPLEFT", 440, -26)
p9w[#p9w + 1] = cbTip

-- 編輯模式：只有這時候能拖動獨立快捷，畫面出現網格；按下去先把設定視窗收起來，才看得到畫面
local bEdit = Button(P9, "編輯模式", 130, function()
    local f = FL()
    if not f then return end
    local on = not f.IsEditMode()
    f.SetEditMode(on)
    if on then E:Hide() end
end)
bEdit:SetPoint("TOPRIGHT", P9, "TOPRIGHT", 0, -2)
local function EditLabel(on) bEdit:SetText(on and "結束編輯模式" or "編輯模式") end
bEdit:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("編輯模式")
    GameTooltip:AddLine("打開後畫面出現網格，可以用中鍵拖動獨立快捷；不在編輯模式時拖不動（打怪不會誤拖）。\n按畫面上方的「結束編輯」或再按一次這個按鈕結束。", 1, 1, 1, true)
    GameTooltip:Show()
end)
bEdit:SetScript("OnLeave", function() GameTooltip:Hide() end)

local cbSnap = Check(P9, "吸附", "拖到別顆旁邊放開時自動貼齊。", FGet("snap"), FSet("snap"))
cbSnap:SetPoint("TOPLEFT", 0, -54)
p9w[#p9w + 1] = cbSnap

local cbGroup = Check(P9, "綁定（整組一起移動）", "貼在一起的整組一起移動；Alt＋中鍵只拖一顆。", FGet("group"), FSet("group"))
cbGroup:SetPoint("TOPLEFT", 220, -54)
p9w[#p9w + 1] = cbGroup

local cbLock = Check(P9, "全部鎖定位置", "所有獨立快捷都不能拖動（避免打怪時誤拖）。", FGet("lock"), FSet("lock"))
cbLock:SetPoint("TOPLEFT", 440, -54)
p9w[#p9w + 1] = cbLock

local help = Label(P9,
    "|cffffd200怎麼拉出來|r\n" ..
    "　- 按鍵面板：用中鍵拖「大圖示」＝整個序列；拖「小圖示」＝那一個技能。\n" ..
    "　- 技能書：用中鍵拖技能（左鍵拖照舊放到動作條）。\n" ..
    "　- 圖騰列：中鍵拖大圖示，會跟著你目前放的圖騰換圖示、顯示剩餘時間。\n\n" ..
    "|cffffd200滑鼠操作|r\n" ..
    "　- 左鍵（或設定的按鍵）：施放；序列就照序列順序放。\n" ..
    "　- 右鍵：取消這個效果（身上的 buff、形態，例如啟動、貓形態，或停止正在引導的法術）；圖騰＝收回這一系。\n" ..
    "　- Ctrl＋右鍵：選單（設定按鍵、這顆／全部的大小、吸附、綁定、鎖定、編輯模式、提示、隱藏、移除）。\n" ..
    "　- 移動：先按右上角「編輯模式」（畫面出現網格），再用中鍵拖曳（貼在一起的整組一起動）；\n" ..
    "　　Alt＋中鍵只拖這一顆；Shift＋中鍵全部一起拖。不在編輯模式時拖不動，打怪不會誤拖。\n\n" ..
    "|cffffd200圖示上的資訊|r\n" ..
    "　- 中間轉圈＋變灰：冷卻中。紅色＝距離太遠；藍色＝法力不足。\n" ..
    "　- 下方綠字：目標身上的 debuff（或你身上的 buff）剩幾秒；右下角黃字：層數（例如破甲 5 層）。\n" ..
    "　- 精靈之火、破甲、獵人印記、審判、詛咒這類共用 debuff：隊友上的也算。\n" ..
    "　- 綠框：效果生效中；白框：目前的形態／姿態；金／橘／藍框：跟按鍵面板那一列一樣在提示。\n\n" ..
    "|cff888888戰鬥中不能新增、移動、改按鍵或顯示／隱藏（遊戲限制），會在脫離戰鬥後套用。|r",
    "GameFontHighlightSmall")
help:SetPoint("TOPLEFT", 0, -92)
help:SetWidth(650)
help:SetJustifyH("LEFT")

P9.Refresh = function()
    for _, w in ipairs(p9w) do w:Refresh() end
    local f = FL()
    EditLabel(f and f.IsEditMode())
    if f then f.OnEditMode = function(on) EditLabel(on) end end
end
end -- 分頁 9 區塊結束

PanelTemplates_SetNumTabs(E, #pages)

------------------------------------------------------------
-- 開關
------------------------------------------------------------
-- 從按鍵面板右鍵「編輯這個序列」：選好之後清單也捲到那一行
do
    local origSelect = Ed.Select
    function Ed.Select(name, force)
        origSelect(name, force)
        if selected == name and seqList and seqList.ScrollTo then
            RefreshSeqList()
            seqList:ScrollTo(name)
        end
    end
end

function Ed.Show(page)
    E:Show()
    Ed.ShowPage(page or E.currentPage or 1)
end

function Ed.Toggle()
    if E:IsShown() then E:Hide() else Ed.Show() end
end

------------------------------------------------------------
-- 小地圖按鈕（原版小地圖按鈕素材）
------------------------------------------------------------
local mm = CreateFrame("Button", "SeqCastMinimapButton", Minimap)
mm:SetWidth(31)
mm:SetHeight(31)
mm:SetFrameStrata("MEDIUM")
mm:SetFrameLevel(8)
mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
local mmBorder = mm:CreateTexture(nil, "OVERLAY")
mmBorder:SetWidth(53)
mmBorder:SetHeight(53)
mmBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
mmBorder:SetPoint("TOPLEFT")
local mmBg = mm:CreateTexture(nil, "BACKGROUND")
mmBg:SetWidth(20)
mmBg:SetHeight(20)
mmBg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
mmBg:SetPoint("TOPLEFT", 7, -5)
local mmIcon = mm:CreateTexture(nil, "ARTWORK")
mmIcon:SetWidth(17)
mmIcon:SetHeight(17)
mmIcon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
mmIcon:SetPoint("TOPLEFT", 7, -6)
mm:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
mm:RegisterForDrag("LeftButton")

local function UpdateMinimapPos()
    local a = math.rad(SeqCastDB.minimapAngle or 200)
    mm:ClearAllPoints()
    mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
end

mm:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local px, py = GetCursorPosition()
        local s = Minimap:GetEffectiveScale()
        SeqCastDB.minimapAngle = math.deg(math.atan2(py / s - my, px / s - mx))
        UpdateMinimapPos()
    end)
end)
mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
mm:SetScript("OnClick", function(self, button)
    if button == "MiddleButton" then
        -- 中鍵：顯示／隱藏按鍵面板（浮動提示框）
        if InCombatLockdown() then ns.Print("戰鬥中不能切換按鍵面板。") return end
        SeqCastDB.keyPanel = not SeqCastDB.keyPanel
        if SeqCastDB.keyPanel and ns.Keys and ns.Keys.EnsureOnScreen then ns.Keys.EnsureOnScreen() end
        ns.RefreshKeys()
        ns.Print("按鍵面板：" .. (SeqCastDB.keyPanel and "顯示" or "隱藏") .. "（小地圖按鈕中鍵切換）")
    elseif button == "RightButton" then ns.Alerts.Test() else Ed.Toggle() end
end)
mm:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("SeqCast")
    GameTooltip:AddLine("左鍵：開啟介面", 1, 1, 1)
    GameTooltip:AddLine("中鍵：顯示／隱藏按鍵面板", 1, 1, 1)
    GameTooltip:AddLine("右鍵：測試警示", 1, 1, 1)
    GameTooltip:AddLine("拖曳：移動按鈕", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
mm:SetScript("OnLeave", function() GameTooltip:Hide() end)

function Ed.UpdateMinimap()
    if SeqCastDB.minimapHide then mm:Hide() else mm:Show() end
    UpdateMinimapPos()
end

------------------------------------------------------------
-- 介面選項 → 插件 → SeqCast
------------------------------------------------------------
local opt = CreateFrame("Frame", "SeqCastOptionsPanel", UIParent)
opt.name = "SeqCast"
opt:Hide()
local optTitle = Label(opt, "SeqCast 序列施法", "GameFontNormalLarge")
optTitle:SetPoint("TOPLEFT", 16, -16)
local optDesc = Label(opt, "GSE 風格的巨集序列、怪物技能警示與 DBM 聯動。\n所有設定都在主視窗裡，也可以輸入 /sc 開啟。", "GameFontHighlightSmall")
optDesc:SetPoint("TOPLEFT", optTitle, "BOTTOMLEFT", 0, -8)
local optBtn = Button(opt, "開啟 SeqCast 主視窗", 180, function()
    HideUIPanel(InterfaceOptionsFrame)
    HideUIPanel(GameMenuFrame)
    Ed.Show()
end)
optBtn:SetPoint("TOPLEFT", optDesc, "BOTTOMLEFT", 0, -16)
InterfaceOptions_AddCategory(opt)

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function() Ed.UpdateMinimap() end)


------------------------------------------------------------
-- 巨集文法（3.3.5a）：輸入提示＋文法大全
--   在 /sc 編輯框、遊戲的巨集視窗裡：
--     行首打「/」→ 指令選單；「[」或「,」後面 → 條件選單；「@」→ 對象選單；行首「#」→ #showtooltip
--     選單顯示中文，選了插入英文（遊戲中英文都看得懂，英文比較短）
--     Tab＝選第一個（或滑鼠點）；繼續打字會篩選（英文開頭或中文都可以）
--   書本按鈕：巨集文法大全（點一下插入到游標位置）
------------------------------------------------------------
-- 包在函式裡：Editor.lua 主程式區的 local 變數快到 Lua 的 200 個上限
local function SetupMacroGrammar()
local GRAMMAR = {}
do
    local function C(cat, list)
        for _, e in ipairs(list) do
            e.cat = cat
            GRAMMAR[#GRAMMAR + 1] = e
        end
    end
    -- kind：slash＝指令　cond＝條件　target＝對象　meta＝#開頭　rule＝其他規則（只在大全裡）
    C("施法／使用", {
        { kind = "slash", en = "cast", zh = "施放", desc = "施放技能（或使用物品）。可以加條件：符合第一組條件就放那個技能，用分號分開好幾組。", ex = "/cast [@mouseover,help,nodead][help] 快速治療" },
        { kind = "slash", en = "castsequence", zh = "連續施法", desc = "依序施放好幾個技能，技能真的放出去才換下一個。reset= 可以設定多久或什麼情況回到第一個。", ex = "/castsequence reset=target 獻祭, 腐蝕術, 暗影箭" },
        { kind = "slash", en = "castrandom", zh = "隨機施法", desc = "從清單裡隨機施放一個。", ex = "/castrandom 迅捷幽靈虎, 銀色戰馬" },
        { kind = "slash", en = "use", zh = "使用", desc = "使用物品、背包格子或裝備欄位（13／14＝飾品、10＝手、15＝披風、8＝靴子）。也可以放技能。", ex = "/use 13" },
        { kind = "slash", en = "userandom", zh = "隨機使用", desc = "從清單裡隨機使用一個物品。", ex = "/userandom 加速藥水, 巨型治療藥水" },
        { kind = "slash", en = "stopcasting", zh = "停止施法", desc = "中斷正在讀的法術（常放在保命技能前面）。", ex = "/stopcasting" },
        { kind = "slash", en = "cancelaura", zh = "取消光環", desc = "取消身上的某個增益。", ex = "/cancelaura 保護聖禦" },
        { kind = "slash", en = "cancelform", zh = "取消形態", desc = "取消變形／形態（德魯伊、暗影形態等）。", ex = "/cancelform [form:1]" },
        { kind = "slash", en = "stopmacro", zh = "停止巨集", desc = "條件成立時，後面的行都不執行。", ex = "/stopmacro [nocombat]" },
        { kind = "slash", en = "click", zh = "點擊按鈕", desc = "模擬點一下某個按鈕（用框架名稱）。", ex = "/click MultiBarBottomLeftButton1" },
        { kind = "slash", en = "startattack", zh = "開始攻擊", desc = "開始自動攻擊（近戰）。", ex = "/startattack [harm,nodead]" },
        { kind = "slash", en = "stopattack", zh = "停止攻擊", desc = "停止自動攻擊。", ex = "/stopattack" },
        { kind = "slash", en = "dismount", zh = "下坐騎", desc = "從坐騎下來。", ex = "/dismount [mounted]" },
        { kind = "slash", en = "changeactionbar", zh = "切換快捷列", desc = "切換到第 N 頁快捷列。", ex = "/changeactionbar 2" },
        { kind = "slash", en = "swapactionbar", zh = "交換快捷列", desc = "在兩頁快捷列之間切換。", ex = "/swapactionbar 1 2" },
        { kind = "slash", en = "usetalents", zh = "切換天賦", desc = "切換到第 1 或第 2 組天賦（雙天賦）。", ex = "/usetalents 2" },
    })
    C("目標", {
        { kind = "slash", en = "target", zh = "選取目標", desc = "選取某個單位或名字。", ex = "/target [@focus]" },
        { kind = "slash", en = "targetenemy", zh = "選取敵人", desc = "選取最近的敵人（同 Tab）。", ex = "/targetenemy [noharm][dead]" },
        { kind = "slash", en = "targetfriend", zh = "選取友方", desc = "選取最近的友方。", ex = "/targetfriend" },
        { kind = "slash", en = "targetparty", zh = "選取隊友", desc = "依序選取隊伍成員。", ex = "/targetparty" },
        { kind = "slash", en = "targetraid", zh = "選取團員", desc = "依序選取團隊成員。", ex = "/targetraid" },
        { kind = "slash", en = "targetexact", zh = "精確選取", desc = "只選取名字完全一樣的單位。", ex = "/targetexact 巫妖王" },
        { kind = "slash", en = "targetlasttarget", zh = "上一個目標", desc = "選回上一個目標。", ex = "/targetlasttarget" },
        { kind = "slash", en = "targetlastenemy", zh = "上一個敵人", desc = "選回上一個敵方目標。", ex = "/targetlastenemy" },
        { kind = "slash", en = "targetlastfriend", zh = "上一個友方", desc = "選回上一個友方目標。", ex = "/targetlastfriend" },
        { kind = "slash", en = "cleartarget", zh = "清除目標", desc = "取消目前的目標。", ex = "/cleartarget [dead]" },
        { kind = "slash", en = "assist", zh = "協助", desc = "選取某人的目標。", ex = "/assist [@focus]" },
        { kind = "slash", en = "focus", zh = "設定專注", desc = "把目標（或指定單位）設為專注目標。", ex = "/focus [@mouseover]" },
        { kind = "slash", en = "clearfocus", zh = "清除專注", desc = "取消專注目標。", ex = "/clearfocus" },
    })
    C("寵物", {
        { kind = "slash", en = "petattack", zh = "寵物攻擊", desc = "叫寵物攻擊目標。", ex = "/petattack [@mouseover,harm][]" },
        { kind = "slash", en = "petfollow", zh = "寵物跟隨", desc = "叫寵物回來跟著你。", ex = "/petfollow" },
        { kind = "slash", en = "petstay", zh = "寵物停留", desc = "叫寵物停在原地。", ex = "/petstay" },
        { kind = "slash", en = "petpassive", zh = "寵物被動", desc = "寵物不主動攻擊。", ex = "/petpassive" },
        { kind = "slash", en = "petdefensive", zh = "寵物防禦", desc = "寵物只反擊打你的怪。", ex = "/petdefensive" },
        { kind = "slash", en = "petaggressive", zh = "寵物主動", desc = "寵物主動攻擊附近的敵人。", ex = "/petaggressive" },
        { kind = "slash", en = "petautocaston", zh = "寵物自動施放開", desc = "打開寵物某個技能的自動施放。", ex = "/petautocaston 低吼" },
        { kind = "slash", en = "petautocastoff", zh = "寵物自動施放關", desc = "關掉寵物某個技能的自動施放。", ex = "/petautocastoff 低吼" },
        { kind = "slash", en = "petautocasttoggle", zh = "寵物自動施放切換", desc = "切換寵物某個技能的自動施放。", ex = "/petautocasttoggle 低吼" },
    })
    C("裝備", {
        { kind = "slash", en = "equip", zh = "裝備", desc = "裝備某件物品。", ex = "/equip 平衡之刃" },
        { kind = "slash", en = "equipslot", zh = "裝備到欄位", desc = "把物品裝到指定欄位（16 主手、17 副手）。", ex = "/equipslot 17 防禦之盾" },
        { kind = "slash", en = "equipset", zh = "套用套裝", desc = "換上裝備管理員裡的某一套。", ex = "/equipset 坦克" },
    })
    C("聊天／其他", {
        { kind = "slash", en = "say", zh = "說", desc = "在附近說話。", ex = "/say 嘲諷了！" },
        { kind = "slash", en = "yell", zh = "大喊", desc = "大喊（範圍較大）。", ex = "/yell 快跑！" },
        { kind = "slash", en = "party", zh = "隊伍頻道", desc = "在隊伍頻道說話。", ex = "/party 開怪了" },
        { kind = "slash", en = "raid", zh = "團隊頻道", desc = "在團隊頻道說話。", ex = "/raid 我中了點名" },
        { kind = "slash", en = "rw", zh = "團隊警告", desc = "團隊警告（螢幕中間大字，要團長／助理）。", ex = "/rw 分散！" },
        { kind = "slash", en = "guild", zh = "公會頻道", desc = "在公會頻道說話。", ex = "/guild 大家好" },
        { kind = "slash", en = "whisper", zh = "密語", desc = "密語某人。", ex = "/whisper 名字 你好" },
        { kind = "slash", en = "emote", zh = "表情動作", desc = "做一個動作描述。", ex = "/emote 鞠躬" },
        { kind = "slash", en = "run", zh = "執行 Lua", desc = "執行一段 Lua 程式（/script 同義）。", ex = "/run print(\"hello\")" },
        { kind = "slash", en = "console", zh = "主控台", desc = "改遊戲設定（CVar）。", ex = "/console Sound_EnableAllSound 1" },
        { kind = "slash", en = "random", zh = "擲骰", desc = "擲一個 1～N 的骰子（/roll 同義）。", ex = "/random 100" },
        { kind = "slash", en = "readycheck", zh = "準備確認", desc = "發起準備確認（要團長／助理）。", ex = "/readycheck" },
        { kind = "slash", en = "follow", zh = "跟隨", desc = "跟隨目標。", ex = "/follow" },
        { kind = "slash", en = "reload", zh = "重新載入介面", desc = "重新載入介面（/reloadui）。", ex = "/reload" },
        { kind = "slash", en = "stopwatch", zh = "碼錶", desc = "打開／控制碼錶。", ex = "/stopwatch" },
    })
    C("條件（寫在 [ ] 裡）", {
        { kind = "cond", en = "help", zh = "友方", desc = "對象是可以幫忙（治療、上 buff）的友方。", ex = "[help]" },
        { kind = "cond", en = "harm", zh = "敵方", desc = "對象是可以攻擊的敵人。", ex = "[harm]" },
        { kind = "cond", en = "exists", zh = "對象存在", desc = "對象存在（例如真的有專注目標）。", ex = "[@focus,exists]" },
        { kind = "cond", en = "noexists", zh = "對象不存在", desc = "對象不存在。", ex = "[@focus,noexists]" },
        { kind = "cond", en = "dead", zh = "死亡", desc = "對象已死亡。", ex = "[dead]" },
        { kind = "cond", en = "nodead", zh = "沒有死亡", desc = "對象還活著。", ex = "[nodead]" },
        { kind = "cond", en = "combat", zh = "戰鬥中", desc = "你在戰鬥中。", ex = "[combat]" },
        { kind = "cond", en = "nocombat", zh = "非戰鬥", desc = "你不在戰鬥中。", ex = "[nocombat]" },
        { kind = "cond", en = "mod", zh = "按住任何修飾鍵", desc = "按住 Shift、Ctrl 或 Alt 其中一個。", ex = "[mod]" },
        { kind = "cond", en = "mod:shift", zh = "按住 Shift", desc = "按住 Shift。", ex = "[mod:shift]" },
        { kind = "cond", en = "mod:ctrl", zh = "按住 Ctrl", desc = "按住 Ctrl。", ex = "[mod:ctrl]" },
        { kind = "cond", en = "mod:alt", zh = "按住 Alt", desc = "按住 Alt。", ex = "[mod:alt]" },
        { kind = "cond", en = "nomod", zh = "沒按修飾鍵", desc = "沒有按住任何修飾鍵。", ex = "[nomod]" },
        { kind = "cond", en = "button:1", zh = "滑鼠左鍵", desc = "用滑鼠左鍵點的（按鍵也算左鍵）。", ex = "[button:2]" },
        { kind = "cond", en = "button:2", zh = "滑鼠右鍵", desc = "用滑鼠右鍵點的。", ex = "[button:2]" },
        { kind = "cond", en = "stance:1", zh = "姿態／形態 N", desc = "目前在第 N 個姿態或形態（0＝沒有）。", ex = "[stance:1]" },
        { kind = "cond", en = "form:1", zh = "形態 N", desc = "同 stance。", ex = "[form:3]" },
        { kind = "cond", en = "nostance", zh = "沒有姿態", desc = "不在任何姿態或形態。", ex = "[nostance]" },
        { kind = "cond", en = "stealth", zh = "潛行中", desc = "你在潛行。", ex = "[stealth]" },
        { kind = "cond", en = "nostealth", zh = "沒潛行", desc = "你不在潛行。", ex = "[nostealth]" },
        { kind = "cond", en = "mounted", zh = "騎乘中", desc = "你在坐騎上。", ex = "[mounted]" },
        { kind = "cond", en = "nomounted", zh = "沒騎坐騎", desc = "你不在坐騎上。", ex = "[nomounted]" },
        { kind = "cond", en = "flying", zh = "飛行中", desc = "你在飛行坐騎上飛著。", ex = "[flying]" },
        { kind = "cond", en = "flyable", zh = "可以飛的區域", desc = "這個區域可以騎飛行坐騎。", ex = "[flyable]" },
        { kind = "cond", en = "swimming", zh = "游泳中", desc = "你在水裡游泳。", ex = "[swimming]" },
        { kind = "cond", en = "indoors", zh = "室內", desc = "你在室內。", ex = "[indoors]" },
        { kind = "cond", en = "outdoors", zh = "室外", desc = "你在室外。", ex = "[outdoors]" },
        { kind = "cond", en = "channeling", zh = "引導中", desc = "正在引導法術（可加名字：channeling:心靈鞭笞）。", ex = "[nochanneling]" },
        { kind = "cond", en = "nochanneling", zh = "沒在引導", desc = "沒有在引導法術（避免打斷自己的引導）。", ex = "[nochanneling]" },
        { kind = "cond", en = "group", zh = "在隊伍中", desc = "你在隊伍或團隊裡（group:party／group:raid）。", ex = "[group:raid]" },
        { kind = "cond", en = "pet", zh = "有寵物", desc = "你有寵物（可加種類：pet:地獄獵犬）。", ex = "[pet]" },
        { kind = "cond", en = "nopet", zh = "沒有寵物", desc = "你沒有寵物。", ex = "[nopet]" },
        { kind = "cond", en = "equipped:盾牌", zh = "裝備了某類物品", desc = "身上裝備了某種類型的物品（盾牌、雙手、匕首…）。", ex = "[equipped:盾牌]" },
        { kind = "cond", en = "actionbar:1", zh = "快捷列第 N 頁", desc = "目前快捷列在第 N 頁（bar:N 同義）。", ex = "[actionbar:2]" },
        { kind = "cond", en = "bonusbar:5", zh = "附身／特殊快捷列", desc = "bonusbar:5＝附身、控制載具時的快捷列。", ex = "[bonusbar:5]" },
        { kind = "cond", en = "vehicleui", zh = "在載具上", desc = "你在有載具介面的載具上。", ex = "[vehicleui]" },
        { kind = "cond", en = "novehicleui", zh = "沒在載具上", desc = "你不在載具上。", ex = "[novehicleui]" },
        { kind = "cond", en = "unithasvehicleui", zh = "對象在載具上", desc = "對象正在操作載具。", ex = "[@target,unithasvehicleui]" },
        { kind = "cond", en = "spec:1", zh = "第 N 組天賦", desc = "目前使用第 1 或第 2 組天賦（雙天賦）。", ex = "[spec:2]" },
        { kind = "cond", en = "party", zh = "對象是隊友", desc = "對象在你的隊伍裡。", ex = "[@target,party]" },
        { kind = "cond", en = "raid", zh = "對象是團員", desc = "對象在你的團隊裡。", ex = "[@target,raid]" },
    })
    C("對象（寫在 [ ] 裡，@ 開頭）", {
        { kind = "target", en = "@mouseover", zh = "滑鼠指向", desc = "滑鼠指著的單位（包括團隊框架上的人）。", ex = "[@mouseover,help,nodead]" },
        { kind = "target", en = "@target", zh = "目前目標", desc = "你目前的目標。", ex = "[@target]" },
        { kind = "target", en = "@player", zh = "自己", desc = "你自己。", ex = "[@player]" },
        { kind = "target", en = "@focus", zh = "專注目標", desc = "你的專注目標。", ex = "[@focus,harm,nodead]" },
        { kind = "target", en = "@pet", zh = "寵物", desc = "你的寵物。", ex = "[@pet]" },
        { kind = "target", en = "@targettarget", zh = "目標的目標", desc = "你目標正在看的人（例如王在打誰）。", ex = "[@targettarget,help]" },
        { kind = "target", en = "@focustarget", zh = "專注的目標", desc = "專注目標正在看的人。", ex = "[@focustarget]" },
        { kind = "target", en = "@mouseovertarget", zh = "滑鼠指向的目標", desc = "滑鼠指著那個單位的目標。", ex = "[@mouseovertarget]" },
        { kind = "target", en = "@party1", zh = "隊友 1～4", desc = "隊伍第 1～4 個成員（party2、party3…）。", ex = "[@party1]" },
        { kind = "target", en = "@raid1", zh = "團員 1～40", desc = "團隊第 N 個成員。", ex = "[@raid1]" },
        { kind = "target", en = "@arena1", zh = "競技場敵人 1～5", desc = "競技場的敵方玩家。", ex = "[@arena1]" },
        { kind = "target", en = "@boss1", zh = "首領 1～4", desc = "首領框架上的首領。", ex = "[@boss1]" },
        { kind = "target", en = "@vehicle", zh = "載具", desc = "你乘坐的載具。", ex = "[@vehicle]" },
        { kind = "target", en = "@none", zh = "不指定", desc = "不指定對象（施放後用滑鼠選）。", ex = "[@none]" },
    })
    C("開頭（# 開頭）", {
        { kind = "meta", en = "#showtooltip", zh = "顯示技能說明", desc = "快捷列上顯示巨集裡第一個技能的圖示和說明（後面可以寫技能名稱）。", ex = "#showtooltip 致死打擊" },
        { kind = "meta", en = "#show", zh = "顯示圖示", desc = "跟 #showtooltip 一樣，但滑鼠指著不顯示說明。", ex = "#show" },
    })
    C("序列分段（/sc 專用，寫在行首；遊戲的巨集視窗不能用）", {
        { kind = "head", en = "@prestep", zh = "每次先做-輪流", desc = "每一步前面都加一行，但每按一下換下一行。注意：這一行放出去或冷卻中，這一下就被它用掉，後面的步驟不會放。也可以寫 @前置輪流。", ex = "@prestep\n/startattack\n/petattack" },
        { kind = "head", en = "@preconfirm", zh = "每次先做-放出才換", desc = "每一步前面都先試這一段的技能，放出去了才換下一個。注意：冷卻中時整下會被吃掉，只適合沒有冷卻、不佔公共冷卻的技能。也可以寫 @前置確認。", ex = "@preconfirm\n/startattack" },
        { kind = "head", en = "@step", zh = "步驟（每按一下換）", desc = "一般步驟：每按一下就換下一步，技能放不出來（冷卻中）也會跳過。", ex = "@step\n/cast 暗影箭" },
        { kind = "head", en = "@confirm", zh = "確認步驟（放出才換）", desc = "這一步的技能一定要放出去才算數：沒放出去不會被跳過，下一輪輪到時再補放。連在一起的好幾個 @confirm 會依序放（遊戲內建 /castsequence，脫離戰鬥從頭開始）。也可以寫 @確認。", ex = "@confirm\n/cast 奇美拉射擊" },
        { kind = "head", en = "@pre", zh = "每一步前面都加", desc = "寫在這裡的行會加在每一步的前面。只放一定成功、不佔公共冷卻的東西（/targetenemy、/startattack）；有冷卻的技能放這裡，冷卻中會把整下吃掉。", ex = "@pre\n/startattack" },
        { kind = "head", en = "@post", zh = "每一步後面都加", desc = "寫在這裡的行會加在每一步的後面（例如 /use 13 飾品）。", ex = "@post\n/use 13" },
        { kind = "head", en = "@poststep", zh = "每次最後做-輪流", desc = "每一步後面都加一行，但每按一下換下一行。也可以寫 @後置輪流。", ex = "@poststep\n/use 13\n/use 14" },
        { kind = "head", en = "@reset", zh = "放出才換：什麼時候重來", desc = "整個序列寫一行：@confirm（放出才換）的技能什麼時候回到第一個。target＝換目標、combat＝脫離戰鬥、數字＝幾秒沒按，用 / 串起來。沒寫＝只有脫離戰鬥才重來。也可以寫 @重置 換目標/脫戰。", ex = "@reset target/combat" },
        { kind = "head", en = "@postconfirm", zh = "每次最後做-放出才換", desc = "每一步後面都試這一段的技能，放出去了才換下一個。適合不佔公共冷卻的技能（飾品、爆發）。也可以寫 @後置確認。", ex = "@postconfirm\n/cast 死亡之願\n/cast 魯莽" },
    })
    C("其他規則", {
        { kind = "rule", en = "reset=秒數", zh = "連續施法：幾秒沒按就重來", desc = "/castsequence 幾秒沒按就回到第一個。可以用 / 串好幾個：reset=10/target。", ex = "/castsequence reset=10 A, B, C" },
        { kind = "rule", en = "reset=target", zh = "連續施法：換目標就重來", desc = "換目標時回到第一個。", ex = "/castsequence reset=target A, B" },
        { kind = "rule", en = "reset=combat", zh = "連續施法：脫離戰鬥就重來", desc = "脫離戰鬥時回到第一個。", ex = "/castsequence reset=combat A, B" },
        { kind = "rule", en = "reset=shift", zh = "連續施法：按 Shift 重來", desc = "按住 Shift（或 ctrl、alt）按巨集時回到第一個。", ex = "/castsequence reset=alt A, B" },
        { kind = "rule", en = "!", zh = "! 不切換", desc = "技能名稱前加 !：已經開著的（自動射擊、姿態、光環）不會被關掉。", ex = "/cast !自動射擊" },
        { kind = "rule", en = ";", zh = "; 下一組條件", desc = "分號分開好幾組「[條件] 技能」，由左到右找第一個符合的。", ex = "/cast [mod:shift] A; [harm] B; C" },
        { kind = "rule", en = ",", zh = ", 條件「而且」", desc = "同一個 [ ] 裡用逗號：全部都要成立。", ex = "[@mouseover,help,nodead]" },
        { kind = "rule", en = "][", zh = "][ 條件「或者」", desc = "兩個 [ ] 連在一起：其中一個成立就好。", ex = "[@mouseover,help][help]" },
        { kind = "rule", en = "no", zh = "no 反向", desc = "條件前加 no 就是相反：nocombat、nodead、nomod…", ex = "[nocombat]" },
        { kind = "rule", en = "13", zh = "飾品欄位 13／14", desc = "/use 13＝上面的飾品，/use 14＝下面的飾品。其他欄位：1 頭 … 16 主手 17 副手 18 遠程。", ex = "/use 13" },
        { kind = "rule", en = "/use 10", zh = "使用裝備：手 10", desc = "/use 10＝使用手套上的效果（工程手套火箭、加速手套等）。", ex = "/use 10" },
        { kind = "rule", en = "/use 15", zh = "使用裝備：披風 15", desc = "/use 15＝使用披風上的效果（工程降落傘披風等）。", ex = "/use 15" },
        { kind = "rule", en = "/use 8", zh = "使用裝備：靴子 8", desc = "/use 8＝使用靴子上的效果（工程火箭靴、奈米鋼絲靴等）。", ex = "/use 8" },
        { kind = "rule", en = "item:ID", zh = "物品編號", desc = "用物品編號代替名稱（不受語言影響）。", ex = "/use item:33447" },
        { kind = "rule", en = "255", zh = "長度限制", desc = "一般巨集最多 255 位元組（中文一字 3 位元組）。/sc 的序列每一行最多 255 位元組，一個步驟可以更長。", ex = "" },
    })
end

-- 篩選：英文開頭相符，或中文包含
local function Matches(e, typed)
    if typed == "" then return true end
    local t = typed:lower()
    local en = e.en:lower():gsub("^[@#/]", "")
    return en:sub(1, #t) == t or e.zh:find(typed, 1, true) ~= nil
end

-- 游標前面在打什麼：回傳 種類, 已經打的字, 要取代的起點（位元組，1 起算）
local function Context(text, pos)
    local before = text:sub(1, pos)
    local lineStart = before:match(".*\n()") or 1
    local line = before:sub(lineStart)
    local s = line:match("^%s*/([^%s%[]*)$")
    if s then return "slash", s, pos - #s end            -- 連「/」一起取代
    local at = line:match("^%s*(@%S*)$")
    if at then return "head", at:sub(2), pos - #at + 1 end
    local h = line:match("^%s*(#%S*)$")
    if h then return "meta", h:sub(2), pos - #h + 1 end
    local lb, rb
    for i = #line, 1, -1 do
        local c = line:sub(i, i)
        if c == "]" and not rb then rb = i end
        if c == "[" then lb = i break end
    end
    if lb and not rb then
        local tok = line:sub(lb + 1):match("([^,]*)$") or ""
        tok = tok:gsub("^%s+", "")
        if tok:sub(1, 1) == "@" then return "target", tok:sub(2), pos - #tok + 1 end
        if tok:find("^target=") then return "target", tok:sub(8), pos - #tok + 1 end
        return "cond", tok, pos - #tok + 1
    end
end

local ac = CreateFrame("Frame", "SeqCastMacroAC", UIParent)
ac:SetFrameStrata("TOOLTIP")
ac:SetWidth(250)
ac:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
ac:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
ac:SetBackdropBorderColor(0.4, 0.6, 1)
ac:Hide()
ac.rows = {}
ac.hint = ac:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
ac.hint:SetPoint("BOTTOMLEFT", 8, 5)
ac.hint:SetText("Tab＝第一個　點一下選擇　繼續打字篩選")
local AC_MAX = 10

local function AcInsert(box, e)
    local ctx = ac.ctx
    if not (box and ctx) then return end
    local text = box:GetText()
    local pos = box:GetCursorPosition()
    local ins = e.en
    if e.kind == "slash" then ins = "/" .. e.en .. " " end
    local new = text:sub(1, ctx.start - 1) .. ins .. text:sub(pos + 1)
    ac.ignore = true
    box:SetText(new)
    box:SetCursorPosition(ctx.start - 1 + #ins)
    ac.ignore = nil
    ac:Hide()
    box:SetFocus()
end

local function AcRow(i)
    local r = ac.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, ac)
    r:SetHeight(18)
    r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18)
    r:SetPoint("RIGHT", -4, 0)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    r.zh = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.zh:SetPoint("LEFT", 4, 0)
    r.en = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.en:SetPoint("RIGHT", -4, 0)
    r:SetScript("OnClick", function(self) AcInsert(ac.box, self.e) end)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.e.zh, 1, 0.82, 0)
        GameTooltip:AddLine(self.e.desc, 1, 1, 1, true)
        GameTooltip:AddLine("插入：" .. (self.e.kind == "slash" and "/" or "") .. self.e.en, 0.5, 0.8, 1)
        if self.e.ex and self.e.ex ~= "" then GameTooltip:AddLine("例：" .. self.e.ex, 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ac.rows[i] = r
    return r
end

local function AcUpdate(box)
    if ac.ignore then return end
    local text = box:GetText() or ""
    local pos = box:GetCursorPosition() or #text
    local kind, typed, start = Context(text, pos)
    -- @step／@confirm 這些是 /sc 專用的分段，遊戲的巨集視窗不認得，只在 /sc 編輯框提示
    if kind == "head" and box ~= eb then kind = nil end
    if not kind then ac:Hide() return end
    local list = {}
    for _, e in ipairs(GRAMMAR) do
        if e.kind == kind and Matches(e, typed) then list[#list + 1] = e end
    end
    -- 已經打完整（剛好等於某個指令）就不用再跳
    if #list == 0 or (#list == 1 and list[1].en:lower():gsub("^[@#/]", "") == typed:lower()) then ac:Hide() return end
    ac.box, ac.ctx, ac.list = box, { start = start }, list
    for i = 1, AC_MAX do
        local e = list[i]
        local r = AcRow(i)
        if e then
            r.e = e
            r.zh:SetText((kind == "slash" and "/" or "") .. e.zh)
            r.en:SetText((kind == "slash" and "/" or "") .. e.en)
            r:Show()
        else
            r:Hide()
        end
    end
    local n = math.min(#list, AC_MAX)
    ac:SetHeight(n * 18 + 24)
    ac:ClearAllPoints()
    local cx, cy, ch = box.acX or 0, box.acY or 0, box.acH or 14
    ac:SetPoint("TOPLEFT", box, "TOPLEFT", cx, cy - ch - 2)
    ac:Show()
end

-- 掛到某個輸入框（/sc 編輯框、遊戲巨集視窗）
local function AttachAC(box)
    if not box or box.seqAC then return end
    box.seqAC = true
    box:HookScript("OnCursorChanged", function(self, x, y, w, h)
        self.acX, self.acY, self.acH = x, y, h
    end)
    box:HookScript("OnTextChanged", function(self) AcUpdate(self) end)
    box:HookScript("OnEditFocusLost", function()
        -- 點選單時輸入框會先失去焦點，晚一點再收
        local t = 0
        ac:SetScript("OnUpdate", function(s, el)
            t = t + el
            if t > 0.25 then
                s:SetScript("OnUpdate", nil)
                if not (ac.box and ac.box:HasFocus()) then s:Hide() end
            end
        end)
    end)
    box:HookScript("OnTabPressed", function(self)
        if ac:IsShown() and ac.box == self and ac.list and ac.list[1] then AcInsert(self, ac.list[1]) end
    end)
    box:HookScript("OnEscapePressed", function() ac:Hide() end)
end

------------------------------------------------------------
-- 巨集文法大全（書本按鈕）
------------------------------------------------------------
local book = CreateFrame("Frame", "SeqCastMacroBook", UIParent)
book:SetWidth(420)
book:SetHeight(520)
book:SetPoint("CENTER", 260, 0)
book:SetFrameStrata("DIALOG")
book:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
book:EnableMouse(true)
book:SetMovable(true)
book:SetClampedToScreen(true)
book:RegisterForDrag("LeftButton")
book:SetScript("OnDragStart", book.StartMoving)
book:SetScript("OnDragStop", book.StopMovingOrSizing)
book:Hide()
tinsert(UISpecialFrames, "SeqCastMacroBook")
local bookTitle = book:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
bookTitle:SetPoint("TOP", 0, -14)
bookTitle:SetText("巨集文法大全（3.3.5a）")
local bookClose = CreateFrame("Button", nil, book, "UIPanelCloseButton")
bookClose:SetPoint("TOPRIGHT", -2, -2)
local bookTip = book:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bookTip:SetPoint("TOPLEFT", 16, -40)
bookTip:SetWidth(390)
bookTip:SetJustifyH("LEFT")
bookTip:SetText("滑鼠指著看說明和範例；點一下＝插入到編輯框的游標位置（插入英文，遊戲中英文都能用）。")
local search = CreateFrame("EditBox", "SeqCastMacroBookSearch", book, "InputBoxTemplate")
search:SetWidth(200)
search:SetHeight(20)
search:SetPoint("TOPLEFT", 22, -60)
search:SetAutoFocus(false)
local searchLabel = book:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
searchLabel:SetPoint("LEFT", search, "RIGHT", 8, 0)
searchLabel:SetText("搜尋（中文或英文）")

local bsf = CreateFrame("ScrollFrame", "SeqCastMacroBookScroll", book, "UIPanelScrollFrameTemplate")
bsf:SetPoint("TOPLEFT", 16, -88)
bsf:SetPoint("BOTTOMRIGHT", -36, 16)
local bchild = CreateFrame("Frame", nil, bsf)
bchild:SetWidth(360)
bchild:SetHeight(10)
bsf:SetScrollChild(bchild)
local bookRows = {}
local lastBox  -- 最後用過的輸入框（插入到這裡）

local function BookInsert(e)
    local box = lastBox
    if not (box and box:IsVisible()) then box = eb end
    if not (box and box:IsVisible()) then return end
    local text = box:GetText() or ""
    local pos = box:GetCursorPosition() or #text
    local ins = e.ex ~= "" and e.kind == "rule" and e.en or e.en
    if e.kind == "slash" then ins = "/" .. e.en .. " " end
    if e.kind == "rule" and e.en == "255" then return end
    if e.kind == "head" and box ~= eb then
        print("|cff33ff99SeqCast|r：" .. e.en .. " 是 /sc 序列專用的分段，遊戲的巨集視窗不能用。")
        return
    end
    if e.kind == "head" then ins = "\n" .. e.en .. "\n" end
    box:SetText(text:sub(1, pos) .. ins .. text:sub(pos + 1))
    box:SetCursorPosition(pos + #ins)
    box:SetFocus()
end

local function BookRow(i)
    local r = bookRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, bchild)
    r:SetHeight(18)
    r:SetWidth(360)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    r.zh = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.zh:SetPoint("LEFT", 6, 0)
    r.en = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.en:SetPoint("RIGHT", -4, 0)
    r.head = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.head:SetPoint("LEFT", 0, 0)
    r:SetScript("OnClick", function(self) if self.e then BookInsert(self.e) end end)
    r:SetScript("OnEnter", function(self)
        if not self.e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText((self.e.kind == "slash" and "/" or "") .. self.e.zh, 1, 0.82, 0)
        GameTooltip:AddLine(self.e.desc, 1, 1, 1, true)
        GameTooltip:AddLine("英文：" .. (self.e.kind == "slash" and "/" or "") .. self.e.en, 0.5, 0.8, 1)
        if self.e.ex and self.e.ex ~= "" then GameTooltip:AddLine("例：" .. self.e.ex, 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bookRows[i] = r
    return r
end

local function BookRefresh()
    local q = search:GetText() or ""
    local n, y, lastCat = 0, 0, nil
    for _, e in ipairs(GRAMMAR) do
        if q == "" or Matches(e, q) or (e.desc:find(q, 1, true)) then
            if e.cat ~= lastCat then
                lastCat = e.cat
                n = n + 1
                local h = BookRow(n)
                h.e = nil
                h.head:SetText(e.cat)
                h.zh:SetText("")
                h.en:SetText("")
                h:SetPoint("TOPLEFT", 0, -y)
                h:Show()
                y = y + 20
            end
            n = n + 1
            local r = BookRow(n)
            r.e = e
            r.head:SetText("")
            r.zh:SetText((e.kind == "slash" and "/" or "") .. e.zh)
            r.en:SetText((e.kind == "slash" and "/" or "") .. e.en)
            r:SetPoint("TOPLEFT", 0, -y)
            r:Show()
            y = y + 18
        end
    end
    for i = n + 1, #bookRows do bookRows[i]:Hide() end
    bchild:SetHeight(math.max(10, y))
end
search:SetScript("OnTextChanged", BookRefresh)
search:SetScript("OnEscapePressed", search.ClearFocus)
book:SetScript("OnShow", BookRefresh)

function Ed.ToggleMacroBook()
    if book:IsShown() then book:Hide() else book:Show() end
end

-- 書本按鈕
local function BookButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(24)
    b:SetHeight(24)
    b:SetNormalTexture("Interface\\Icons\\INV_Misc_Book_09")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    b:SetScript("OnClick", Ed.ToggleMacroBook)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("巨集文法大全")
        GameTooltip:AddLine("所有巨集指令、條件、對象的中文說明，點一下插入。", 1, 1, 1, true)
        GameTooltip:AddLine("打字時：行首打 / 、[ 裡面、@ 會自動跳出中文選單。", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- /sc 序列編輯框
AttachAC(eb)
eb:HookScript("OnEditFocusGained", function(self) lastBox = self end)
local ebBook = BookButton(textBg)
ebBook:SetPoint("TOPRIGHT", textBg, "TOPRIGHT", -30, -6)
ebBook:SetFrameLevel(textBg:GetFrameLevel() + 10)

-- 遊戲內建的巨集視窗（隨需載入）
local function HookMacroUI()
    if not MacroFrameText or MacroFrameText.seqAC then return end
    AttachAC(MacroFrameText)
    MacroFrameText:HookScript("OnEditFocusGained", function(self) lastBox = self end)
    local b = BookButton(MacroFrame)
    b:SetPoint("TOPRIGHT", MacroFrame, "TOPRIGHT", -40, -40)
end
local macroWatch = CreateFrame("Frame")
macroWatch:RegisterEvent("ADDON_LOADED")
macroWatch:SetScript("OnEvent", function(self, event, name)
    if name == "Blizzard_MacroUI" then HookMacroUI() end
end)
if IsAddOnLoaded("Blizzard_MacroUI") then HookMacroUI() end
end
SetupMacroGrammar()
