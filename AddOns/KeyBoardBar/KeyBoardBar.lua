------------------------------------------------------------
-- KeyBoardBar 鍵盤快捷列
--   畫一個鍵盤，每顆鍵顯示遊戲裡「這顆鍵現在做什麼」：
--   動作條技能、背包 B、人物 C、SeqCast 序列……全部都會出現
--   左鍵：執行那顆鍵的功能（跟按鍵盤一樣）
--   右鍵：修改這顆鍵（改的就是遊戲的按鍵設定）
--   把技能／物品／巨集拖到鍵上：直接綁定
--   按住 Shift／Ctrl／Alt：顯示組合鍵那一層（也可以點鍵盤上的 Shift 鍵固定顯示）
------------------------------------------------------------
local U, GAP = 38, 3       -- 一個鍵的單位寬度、鍵與鍵的間距
local PAD, HEADER = 10, 30 -- 外框邊距、標題列高度

local DB
local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff[鍵盤快捷列]|r " .. msg)
end

-- 鍵盤配置：{ 按鍵, 寬度 }；按鍵 nil＝空白間隔；"@SHIFT" 這類＝修飾鍵（切換顯示層）
local LAYOUT = {
    { { "ESCAPE" }, { nil, 1 }, { "F1" }, { "F2" }, { "F3" }, { "F4" }, { nil, 0.5 },
        { "F5" }, { "F6" }, { "F7" }, { "F8" }, { nil, 0.5 }, { "F9" }, { "F10" }, { "F11" }, { "F12" } },
    { { "`" }, { "1" }, { "2" }, { "3" }, { "4" }, { "5" }, { "6" }, { "7" }, { "8" }, { "9" }, { "0" },
        { "-" }, { "=" }, { "BACKSPACE", 2 } },
    { { "TAB", 1.5 }, { "Q" }, { "W" }, { "E" }, { "R" }, { "T" }, { "Y" }, { "U" }, { "I" }, { "O" }, { "P" },
        { "[" }, { "]" }, { "\\", 1.5 } },
    { { "CAPSLOCK", 1.75 }, { "A" }, { "S" }, { "D" }, { "F" }, { "G" }, { "H" }, { "J" }, { "K" }, { "L" },
        { ";" }, { "'" }, { "ENTER", 2.25 } },
    { { "@SHIFT", 2.25 }, { "Z" }, { "X" }, { "C" }, { "V" }, { "B" }, { "N" }, { "M" }, { "," }, { "." }, { "/" },
        { "@SHIFT", 2.75 } },
    { { "@CTRL", 1.5 }, { nil, 1 }, { "@ALT", 1.5 }, { "SPACE", 7 }, { "@ALT", 1.5 }, { nil, 1 }, { "@CTRL", 1.5 } },
}
-- 鍵盤右邊的滑鼠按鍵
local MOUSE = { "BUTTON3", "BUTTON4", "BUTTON5", "MOUSEWHEELUP", "MOUSEWHEELDOWN" }
local KEYLABEL = {
    ESCAPE = "Esc", BACKSPACE = "退格", TAB = "Tab", CAPSLOCK = "Caps", ENTER = "Enter", SPACE = "空白鍵",
    BUTTON3 = "中鍵", BUTTON4 = "側鍵4", BUTTON5 = "側鍵5", MOUSEWHEELUP = "滾輪上", MOUSEWHEELDOWN = "滾輪下",
    ["@SHIFT"] = "Shift", ["@CTRL"] = "Ctrl", ["@ALT"] = "Alt",
    NUMLOCK = "Num", NUMPADDIVIDE = "/", NUMPADMULTIPLY = "*", NUMPADMINUS = "-", NUMPADPLUS = "+",
    NUMPADDECIMAL = ".", NUMPAD0 = "0", NUMPAD1 = "1", NUMPAD2 = "2", NUMPAD3 = "3", NUMPAD4 = "4",
    NUMPAD5 = "5", NUMPAD6 = "6", NUMPAD7 = "7", NUMPAD8 = "8", NUMPAD9 = "9",
}
local MODKEY = { ["@SHIFT"] = "SHIFT-", ["@CTRL"] = "CTRL-", ["@ALT"] = "ALT-" }
-- 每一層對應的安全按鈕屬性前綴（按住修飾鍵點擊時，遊戲會讀 shift-type1 這類屬性）
local PFX = { [""] = "", ["SHIFT-"] = "shift-", ["CTRL-"] = "ctrl-", ["ALT-"] = "alt-" }
local ATTR = { click = "clickbutton", spell = "spell", item = "item", macro = "macro",
    target = "unit", assist = "unit", mtext = "macrotext" }   -- mtext：用巨集文字執行（type＝macro）
local ATTR_ALL = { "clickbutton", "spell", "item", "macro", "unit", "macrotext" }

-- 遊戲保護的按鍵指令（選目標、協助、開始攻擊…）：點鍵盤快捷列不能直接執行，
--   改用安全按鈕本身的動作（戰鬥中也能點）
local SECURE_CMD = {
    TARGETSELF = { "target", "player" }, TARGETPET = { "target", "pet" },
    ASSISTTARGET = { "assist", "target" }, TARGETFOCUS = { "target", "focus" },
    TARGETNEARESTENEMY = { "mtext", "/targetenemy" }, TARGETPREVIOUSENEMY = { "mtext", "/targetenemy 1" },
    TARGETNEARESTFRIEND = { "mtext", "/targetfriend" }, TARGETPREVIOUSFRIEND = { "mtext", "/targetfriend 1" },
    TARGETNEARESTENEMYPLAYER = { "mtext", "/targetenemyplayer" }, TARGETLASTTARGET = { "mtext", "/targetlasttarget" },
    TARGETLASTHOSTILE = { "mtext", "/targetlastenemy" },
    ATTACKTARGET = { "mtext", "/startattack" }, STARTATTACK = { "mtext", "/startattack" },
    PETATTACK = { "mtext", "/petattack" }, PETFOLLOW = { "mtext", "/petfollow" }, PETSTAY = { "mtext", "/petstay" },
}
for i = 1, 4 do
    SECURE_CMD["TARGETPARTYMEMBER" .. i] = { "target", "party" .. i }
    SECURE_CMD["TARGETPARTYPET" .. i] = { "target", "partypet" .. i }
end

-- 動作條：按鍵指令 → 按鈕名稱
local BARS = {
    { cmd = "ACTIONBUTTON", frame = "ActionButton", label = "主動作條" },
    { cmd = "MULTIACTIONBAR1BUTTON", frame = "MultiBarBottomLeftButton", label = "左下動作條" },
    { cmd = "MULTIACTIONBAR2BUTTON", frame = "MultiBarBottomRightButton", label = "右下動作條" },
    { cmd = "MULTIACTIONBAR3BUTTON", frame = "MultiBarRightButton", label = "右側動作條" },
    { cmd = "MULTIACTIONBAR4BUTTON", frame = "MultiBarLeftButton", label = "右側動作條 2" },
}

-- 常用的遊戲功能（右鍵選單可選）
local CMD_GROUPS = {
    { label = "介面", list = { "TOGGLEBACKPACK", "OPENALLBAGS", "TOGGLECHARACTER0", "TOGGLESPELLBOOK", "TOGGLEPETBOOK",
        "TOGGLETALENTS", "TOGGLEQUESTLOG", "TOGGLEWORLDMAP", "TOGGLESOCIAL", "TOGGLEACHIEVEMENT", "TOGGLELFGPARENT",
        "TOGGLECALENDAR", "TOGGLEKEYRING", "TOGGLEGAMEMENU", "OPENCHAT", "REPLY", "SCREENSHOT", "TOGGLEUI" } },
    { label = "移動", list = { "MOVEFORWARD", "MOVEBACKWARD", "STRAFELEFT", "STRAFERIGHT", "TURNLEFT", "TURNRIGHT",
        "JUMP", "TOGGLEAUTORUN", "TOGGLERUN", "SITORSTAND", "TOGGLESHEATH" } },
    { label = "目標", list = { "TARGETNEARESTENEMY", "TARGETPREVIOUSENEMY", "TARGETNEARESTFRIEND", "TARGETSELF",
        "TARGETPARTYMEMBER1", "TARGETPARTYMEMBER2", "TARGETPARTYMEMBER3", "TARGETPARTYMEMBER4", "TARGETPET",
        "ASSISTTARGET", "INTERACTTARGET", "ATTACKTARGET", "PETATTACK" } },
}
-- 點鍵盤快捷列就能執行的介面功能（其他像移動、選目標是受保護的，只能用真的鍵盤按）
local RUNNABLE = {}
for _, c in ipairs(CMD_GROUPS[1].list) do RUNNABLE[c] = true end
RUNNABLE.TOGGLEUI = nil
for i = 1, 4 do RUNNABLE["TOGGLEBAG" .. i] = true end

-- 介面功能的圖示與簡稱
local CMD_ICON = {
    TOGGLEBACKPACK = "Interface\\Icons\\INV_Misc_Bag_08", OPENALLBAGS = "Interface\\Icons\\INV_Misc_Bag_08",
    TOGGLECHARACTER0 = "portrait", TOGGLESPELLBOOK = "Interface\\Icons\\INV_Misc_Book_09",
    TOGGLETALENTS = "Interface\\Icons\\Ability_Marksmanship", TOGGLEQUESTLOG = "Interface\\Icons\\INV_Misc_Note_01",
    TOGGLEWORLDMAP = "Interface\\Icons\\INV_Misc_Map_01",
}
local CMD_SHORT = {
    TOGGLEBACKPACK = "背包", OPENALLBAGS = "背包", TOGGLECHARACTER0 = "人物", TOGGLESPELLBOOK = "法術書",
    TOGGLEPETBOOK = "寵物書", TOGGLETALENTS = "天賦", TOGGLEQUESTLOG = "任務", TOGGLEWORLDMAP = "地圖",
    TOGGLESOCIAL = "社交", TOGGLEACHIEVEMENT = "成就", TOGGLELFGPARENT = "地城", TOGGLECALENDAR = "行事曆",
    TOGGLEKEYRING = "鑰匙", TOGGLEGAMEMENU = "選單", OPENCHAT = "聊天", REPLY = "回覆", SCREENSHOT = "截圖",
    TOGGLEUI = "隱藏UI", MOVEFORWARD = "前進", MOVEBACKWARD = "後退", STRAFELEFT = "左移", STRAFERIGHT = "右移",
    TURNLEFT = "左轉", TURNRIGHT = "右轉", JUMP = "跳", TOGGLEAUTORUN = "自動跑", TOGGLERUN = "走/跑",
    SITORSTAND = "坐下", TOGGLESHEATH = "武器", TARGETNEARESTENEMY = "選敵", TARGETPREVIOUSENEMY = "前個敵",
    TARGETNEARESTFRIEND = "選友", TARGETSELF = "自己", TARGETPARTYMEMBER1 = "隊友1", TARGETPARTYMEMBER2 = "隊友2",
    TARGETPARTYMEMBER3 = "隊友3", TARGETPARTYMEMBER4 = "隊友4", TARGETPET = "寵物", ASSISTTARGET = "協助",
    INTERACTTARGET = "互動", ATTACKTARGET = "攻擊", PETATTACK = "寵攻", CAMERAZOOMIN = "拉近", CAMERAZOOMOUT = "拉遠",
    OPENCHATSLASH = "/指令", TOGGLEWORLDSTATESCORES = "分數", TOGGLECOMBATLOG = "記錄",
}

-- 中文字串截短（以字為單位，不會切壞中文）
local function Short(s, n)
    local out, c = {}, 0
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        c = c + 1
        if c > n then break end
        out[#out + 1] = ch
    end
    return table.concat(out)
end

local function CmdName(cmd)
    return _G["BINDING_NAME_" .. cmd] or cmd
end
local function KeyName(key)
    return GetBindingText(key, "KEY_") or key
end

-- 動作條按鈕目前對應的動作格（主動作條會隨換頁、姿態改變）
local function ButtonAction(fr)
    if not fr then return end
    if type(fr.action) == "number" then return fr.action end
    local a = fr.GetAttribute and fr:GetAttribute("action")
    if type(a) == "number" then return a end
    if ActionButton_CalculateAction then
        local ok, v = pcall(ActionButton_CalculateAction, fr)
        if ok then return v end
    end
end

local function ActionName(slot)
    if not slot then return end
    local t, id, _, spellID = GetActionInfo(slot)
    if t == "spell" then
        local name = spellID and GetSpellInfo(spellID)
        -- 載具技能沒有法術書位置（編號 0），GetSpellName 會報錯：查不到就交給呼叫的人用 GetActionText
        if not name and id and id > 0 then
            local ok, n = pcall(GetSpellName, id, BOOKTYPE_SPELL)
            if ok then name = n end
        end
        return name
    elseif t == "item" then
        return GetItemInfo(id)
    elseif t == "macro" then
        return GetMacroInfo(id)
    end
end

------------------------------------------------------------
-- 坐騎／小寵物：3.3.5 的坐騎不在法術書裡，不能用 SetBindingSpell
--   每個坐騎一顆隱藏的安全按鈕（/cast 坐騎名稱），按鍵綁成 CLICK 那顆按鈕
------------------------------------------------------------
local MOUNT_PREFIX = "KeyBoardBarMount"
local function MountButton(spellID)
    local fname = MOUNT_PREFIX .. spellID
    local fr = _G[fname]
    if fr then return fr end
    if InCombatLockdown() then return end   -- 戰鬥中不能建立安全按鈕：脫戰重新整理時再建
    local sn = GetSpellInfo(spellID)
    if not sn then return end
    fr = CreateFrame("Button", fname, UIParent, "SecureActionButtonTemplate")
    fr:SetAttribute("type", "macro")
    fr:SetAttribute("macrotext", "/cast " .. sn)
    fr.kbbMount = spellID
    return fr
end
-- 登入時先把「有綁按鍵的坐騎」的按鈕建好（不然沒打開鍵盤快捷列前按那顆鍵不會有反應）
do
    local mev = CreateFrame("Frame")
    mev:RegisterEvent("PLAYER_LOGIN")
    mev:RegisterEvent("COMPANION_UPDATE")
    mev:RegisterEvent("UPDATE_BINDINGS")
    mev:RegisterEvent("PLAYER_REGEN_ENABLED")
    mev:SetScript("OnEvent", function()
        if InCombatLockdown() then return end
        for _, typ in ipairs({ "MOUNT", "CRITTER" }) do
            for i = 1, (GetNumCompanions(typ) or 0) do
                local _, _, sid = GetCompanionInfo(typ, i)
                if sid and not _G[MOUNT_PREFIX .. sid] and GetBindingKey("CLICK " .. MOUNT_PREFIX .. sid .. ":LeftButton") then
                    MountButton(sid)
                end
            end
        end
    end)
end
-- 這個坐騎／小寵物現在是不是召喚中
local function CompanionActive(spellID)
    for _, typ in ipairs({ "MOUNT", "CRITTER" }) do
        for i = 1, (GetNumCompanions(typ) or 0) do
            local _, _, sid, _, active = GetCompanionInfo(typ, i)
            if sid == spellID then return active and true or false end
        end
    end
    return false
end

------------------------------------------------------------
-- 這顆鍵（含修飾鍵）現在做什麼
------------------------------------------------------------
local function Resolve(key, skipSeq)
    local info = { key = key }
    -- SeqCast 序列（用覆蓋綁定，優先於一般按鍵設定；在載具上時序列按鍵會讓出來）
    if not skipSeq and SeqCastAPI and SeqCastAPI.KeyInfo then
        local name, label, icon, variant = SeqCastAPI.KeyInfo(key)
        if name then
            info.kind, info.seq, info.label, info.icon, info.variant = "seq", name, label, icon, variant
            local fr = _G[SeqCastAPI.ButtonName(name)]
            if fr then info.type, info.value = "click", fr end
            return info
        end
    end
    local action = GetBindingAction(key, true)
    if not action or action == "" then
        info.kind = "none"
        return info
    end
    info.action = action
    for _, bar in ipairs(BARS) do
        local n = tonumber(action:match("^" .. bar.cmd .. "(%d+)$"))
        if n then
            local fr = _G[bar.frame .. n]
            info.kind, info.frame, info.label = "slot", fr, bar.label .. " " .. n
            if fr then info.type, info.value = "click", fr end
            return info
        end
    end
    local n = tonumber(action:match("^SHAPESHIFTBUTTON(%d+)$"))
    if n then
        info.kind, info.form = "stance", n
        local fr = _G["ShapeshiftButton" .. n]
        if fr then info.type, info.value = "click", fr end
        return info
    end
    n = tonumber(action:match("^BONUSACTIONBUTTON(%d+)$"))
    if n then
        info.kind, info.pet = "pet", n
        local fr = _G["PetActionButton" .. n]
        if fr then info.type, info.value = "click", fr end
        return info
    end
    local sp = action:match("^SPELL (.+)$")
    if sp then
        info.kind, info.type, info.value = "spell", "spell", sp
        return info
    end
    local it = action:match("^ITEM (.+)$")
    if it then
        info.kind, info.type, info.value = "item", "item", it
        return info
    end
    local mc = action:match("^MACRO (.+)$")
    if mc then
        info.kind, info.type, info.value = "macro", "macro", mc
        return info
    end
    local cf = action:match("^CLICK ([^:]+)")
    if cf then
        local mid = tonumber(cf:match("^" .. MOUNT_PREFIX .. "(%d+)$"))
        if mid then
            local fr = MountButton(mid)
            info.kind, info.mount, info.label = "mount", mid, GetSpellInfo(mid) or ("坐騎 " .. mid)
            if fr then info.type, info.value, info.frame = "click", fr, fr end
            return info
        end
        info.kind = "click"
        local fr = _G[cf]
        if fr then info.type, info.value, info.frame = "click", fr, fr end
        info.label = cf
        return info
    end
    info.kind, info.cmd = "cmd", action
    local sc = SECURE_CMD[action]
    if sc then
        info.type, info.value = sc[1], sc[2]
    elseif not _G["BINDING_NAME_" .. action] and not RUNNABLE[action] then
        -- 綁到不存在的動作（例如沒裝 ElvUI 卻綁著 ELVUIBAR6BUTTON1）：按了不會有任何作用
        info.dead = true
    end
    return info
end

------------------------------------------------------------
-- 載具／附身：跟 SeqCast 一樣，數字鍵 1～6 和快捷列 1～6 原本的鍵＝載具技能 1～6
------------------------------------------------------------
local function VehicleState()
    if UnitHasVehicleUI and UnitHasVehicleUI("player") then return "vehicle" end
    if GetBonusBarOffset and GetBonusBarOffset() == 5 then return "possess" end
end
local function VehicleSlotOfKey(key)
    local n = tonumber(key)
    if n and n >= 1 and n <= 6 and key == tostring(n) then return n end
    for s = 1, 6 do
        local k1, k2 = GetBindingKey("ACTIONBUTTON" .. s)
        if key == k1 or key == k2 then return s end
    end
end
local function ResolveVehicle(key)
    local slot = VehicleSlotOfKey(key)
    if slot then
        -- 附身（心控等）用遊戲的「附身動作條」BonusActionButton（動作 121～）；
        --   不能用 ActionButton：裝了 ElvUI 這類動作條插件時，原本的 ActionButton 不會換頁，按下去還是你自己的技能
        local fr = (VehicleState() == "possess" and (_G["BonusActionButton" .. slot] or _G["ActionButton" .. slot]))
            or _G["VehicleMenuBarActionButton" .. slot]
        return { key = key, kind = "vehicle", vslot = slot, frame = fr, label = "載具技能 " .. slot,
            type = fr and "click", value = fr }
    end
    return Resolve(key, true)
end

-- 給人看的說明
local function Describe(info)
    local k = info.kind
    if k == "none" then return "|cff888888（沒有綁定）|r" end
    if k == "vehicle" then
        local slot = ButtonAction(info.frame)
        local name = slot and ActionName(slot)
        if not name and slot and HasAction(slot) then name = GetActionText(slot) end
        return "|cff66ff66" .. info.label .. "|r" .. (name and ("（" .. name .. "）") or "")
    end
    if k == "seq" then
        return "|cff66ccffSeqCast|r " .. info.label .. (info.variant and "（組合鍵版本）" or "")
    end
    if k == "slot" then
        local name = ActionName(ButtonAction(info.frame))
        return info.label .. (name and ("（" .. name .. "）") or "（空格）")
    end
    if k == "spell" then return "技能：" .. info.value end
    if k == "item" then return "物品：" .. info.value end
    if k == "macro" then return "巨集：" .. info.value end
    if k == "mount" then return "坐騎／寵物：" .. info.label end
    if k == "click" then return "點擊 " .. info.label end
    if info.dead then
        return "|cffff5555綁定的動作不存在：" .. info.action .. "|r\n|cffaaaaaa（按了不會有作用：在編輯模式把它拖到鍵盤外清除，或從法術書拖技能上來重新綁定）|r"
    end
    return CmdName(info.action)
end

-- 物品數量的顯示文字：用完＝紅色 0；有多個、或可堆疊／有次數的物品才顯示數字；其他回傳 nil
local function ItemCountText(item, n)
    n = n or 0
    if n == 0 then return "|cffff40400|r" end
    local stack = select(8, GetItemInfo(item)) or 1
    if n > 1 or stack > 1 then return n end
    return nil
end

-- 圖示、冷卻、可用狀態：icon, text, start, dur, enable, usable(1 可用/2 缺魔/nil 不可用), count, active
local function Visual(info)
    local k = info.kind
    local function slotVisual(slot)
        local tex = slot and GetActionTexture(slot)
        if not tex then return nil, "空" end
        local s, d, e = GetActionCooldown(slot)
        local ok, noMana = IsUsableAction(slot)
        local count
        if IsConsumableAction(slot) or IsStackableAction(slot) then count = GetActionCount(slot) end
        return tex, nil, s, d, e, ok and 1 or (noMana and 2 or nil), count,
            IsCurrentAction(slot) or IsAutoRepeatAction(slot)
    end
    if k == "slot" then
        return slotVisual(ButtonAction(info.frame))
    elseif k == "vehicle" then
        -- 載具、附身的技能都在動作 121～126（120＋第幾個）：直接讀，不靠按鈕本身有沒有換頁
        local slot
        if VehicleState() and GetActionTexture(120 + info.vslot) then slot = 120 + info.vslot end
        if not slot then slot = ButtonAction(info.frame) end
        if slot and GetActionTexture(slot) then return slotVisual(slot) end
        return nil, "載具" .. info.vslot
    elseif k == "stance" then
        local tex, _, active, castable = GetShapeshiftFormInfo(info.form)
        if not tex then return nil, "姿態" .. info.form end
        local s, d, e = GetShapeshiftFormCooldown(info.form)
        return tex, nil, s, d, e, castable and 1 or nil, nil, active
    elseif k == "pet" then
        local name, _, tex, isToken, active = GetPetActionInfo(info.pet)
        if not name then return nil, "寵物" .. info.pet end
        if isToken then tex = _G[tex] end
        local s, d, e = GetPetActionCooldown(info.pet)
        return tex, nil, s, d, e, 1, nil, active
    elseif k == "spell" then
        local _, _, tex = GetSpellInfo(info.value)
        local s, d, e = GetSpellCooldown(info.value)
        local ok, noMana = IsUsableSpell(info.value)
        return tex or "Interface\\Icons\\INV_Misc_QuestionMark", nil, s, d, e, ok and 1 or (noMana and 2 or nil)
    elseif k == "item" then
        local _, link, _, _, _, _, _, _, _, tex = GetItemInfo(info.value)
        local id = link and tonumber(link:match("item:(%d+)"))
        local s, d, e
        if id then s, d, e = GetItemCooldown(id) end
        local count = GetItemCount(info.value, nil, true)   -- 含使用次數（法力寶石 3 次）
        return tex or "Interface\\Icons\\INV_Misc_QuestionMark", nil, s, d, e, (count or 0) > 0 and 1 or nil,
            ItemCountText(id or info.value, count)
    elseif k == "macro" then
        local _, tex = GetMacroInfo(info.value)
        local spell = GetMacroSpell and GetMacroSpell(info.value)
        local s, d, e
        if spell then s, d, e = GetSpellCooldown(spell) end
        return tex, nil, s, d, e, 1
    elseif k == "mount" then
        local _, _, tex = GetSpellInfo(info.mount)
        return tex or "Interface\\Icons\\INV_Misc_QuestionMark", nil, nil, nil, nil, 1, nil, CompanionActive(info.mount)
    elseif k == "click" then
        local fr = info.frame
        if not fr then return nil, Short(info.label, 4) end
        local slot = ButtonAction(fr)
        if slot and GetActionTexture(slot) then return slotVisual(slot) end
        local ic = fr.icon or (fr:GetName() and _G[fr:GetName() .. "Icon"])
        local tex = ic and ic.GetTexture and ic:GetTexture()
        if tex then return tex, nil, nil, nil, nil, 1 end
        return nil, Short(info.label, 4)
    elseif k == "seq" then
        -- SeqCast 序列：顯示「現在按會放的技能」的圖示與冷卻
        local sp, tex, item
        if SeqCastAPI and SeqCastAPI.SeqDisplay then sp, tex, item = SeqCastAPI.SeqDisplay(info.seq) end
        local s, d, e, count
        local usable = 1
        if sp then
            s, d, e = GetSpellCooldown(sp)
            local ok, noMana = IsUsableSpell(sp)
            usable = ok and 1 or (noMana and 2 or nil)
        elseif item then
            -- 序列現在要用物品（/use 法力藍寶石）：冷卻、剩餘數量
            s, d, e = GetItemCooldown(item)
            local n = GetItemCount(item, nil, true) or 0
            if n == 0 then usable = nil end
            count = ItemCountText(item, n)
        end
        return tex or info.icon or "Interface\\Icons\\INV_Misc_QuestionMark", nil, s, d, e, usable, count
    elseif k == "cmd" then
        if info.dead then return nil, "|cffff5555無效|r" end
        local tex = CMD_ICON[info.cmd]
        if tex then return tex, nil, nil, nil, nil, 1 end
        return nil, CMD_SHORT[info.cmd] or Short(CmdName(info.cmd), 3)
    end
end

------------------------------------------------------------
-- 主視窗
------------------------------------------------------------
local f = CreateFrame("Frame", "KeyBoardBarFrame", UIParent)
f:SetFrameStrata("LOW") -- 低於所有介面視窗（法術書、人物、背包…）
f:SetClampedToScreen(true)
f:SetMovable(true)
f:EnableMouse(true)
f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
f:SetBackdropColor(0, 0, 0, 0.75)
f:SetBackdropBorderColor(0.6, 0.6, 0.6)
f:Hide()

local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", PAD + 2, -10)
title:SetText("鍵盤快捷列")
local layerText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
layerText:SetPoint("LEFT", title, "RIGHT", 10, 0)

local function SavePos()
    local point, _, rel, x, y = f:GetPoint()
    DB.pos = { point, rel, x, y }
end
f:SetScript("OnMouseDown", function(self, button)
    if button == "LeftButton" and not DB.locked then self:StartMoving() end
end)
f:SetScript("OnMouseUp", function(self)
    self:StopMovingOrSizing()
    SavePos()
end)

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 0, 0)
close:SetScript("OnClick", function()
    KeyBoardBar_Show(false)
    Print("已隱藏，輸入 /kb 或在「介面 > 插件 > 鍵盤快捷列」再打開。")
end)

-- 標題列的層切換按鈕
local tabs = {}
local TAB_LIST = { { "auto", "自動" }, { "", "一般" }, { "SHIFT-", "Shift" }, { "CTRL-", "Ctrl" }, { "ALT-", "Alt" }, { "VEH", "載具" } }
local lockBtn
-- 載具顯示：上載具／附身時自動切過去，下來自動切回；中途可以點其他分頁切回原本的按鍵
local vehicleView = false
local editMode = false      -- 編輯模式（拖曳鍵來搬動綁定）
local lastVehState

local function HeldMod()
    if IsAltKeyDown() then return "ALT-" end
    if IsControlKeyDown() then return "CTRL-" end
    if IsShiftKeyDown() then return "SHIFT-" end
    return ""
end
-- 實際的按鍵層（修改按鍵時用；載具顯示時是不加修飾鍵的那層）
local function ViewLayer()
    if vehicleView then return "" end
    if DB.layer == "auto" then return HeldMod() end
    return DB.layer
end
-- 顯示用的層（多了「載具」）
local function ViewKey()
    return vehicleView and "VEH" or ViewLayer()
end
local function GetInfo(b, vk)
    local info = b.infos[vk]
    if not info then
        if vk == "VEH" then info = ResolveVehicle(b.key) else info = Resolve(vk .. b.key) end
        b.infos[vk] = info
    end
    return info
end

local keys = {}     -- 可綁定的鍵（安全按鈕）
local modKeys = {}  -- 鍵盤上的 Shift／Ctrl／Alt
local pendingSecure = false
local lastLayer
local UpdateVisuals, Refresh
local RefreshTray

local function SetLayer(l)
    if l == "VEH" then
        vehicleView = true
        if not VehicleState() then Print("目前沒有在載具上：顯示的是載具技能的按鍵位置（數字鍵 1～6）。") end
    else
        vehicleView = false
        DB.layer = l
    end
    lastLayer = nil
    UpdateVisuals()
end

local cfgBtn = CreateFrame("Button", "KeyBoardBarCfg", f, "UIPanelButtonTemplate")
cfgBtn:SetWidth(44)
cfgBtn:SetHeight(18)
cfgBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -30, -7)
cfgBtn:SetText("設定")
cfgBtn:SetScript("OnClick", function() if KeyBoardBar_OpenOptions then KeyBoardBar_OpenOptions() end end)
lockBtn = CreateFrame("Button", "KeyBoardBarLock", f, "UIPanelButtonTemplate")
lockBtn:SetWidth(44)
lockBtn:SetHeight(18)
lockBtn:SetPoint("RIGHT", cfgBtn, "LEFT", -2, 0)
-- 編輯模式：拖曳鍵來搬動／交換綁定（SeqCast 序列也一起搬）
local editBtn = CreateFrame("Button", "KeyBoardBarEdit", f, "UIPanelButtonTemplate")
editBtn:SetWidth(44)
editBtn:SetHeight(18)
editBtn:SetPoint("RIGHT", lockBtn, "LEFT", -2, 0)
editBtn:SetText("編輯")
local prev = editBtn
for i = #TAB_LIST, 1, -1 do
    local t = TAB_LIST[i]
    local b = CreateFrame("Button", "KeyBoardBarTab" .. i, f, "UIPanelButtonTemplate")
    b:SetWidth(44)
    b:SetHeight(18)
    b:SetText(t[2])
    b:SetPoint("RIGHT", prev, "LEFT", i == #TAB_LIST and -8 or -2, 0)
    b:SetScript("OnClick", function() SetLayer(t[1]) end)
    b.layer = t[1]
    tabs[i] = b
    prev = b
end
lockBtn:SetScript("OnClick", function()
    DB.locked = not DB.locked
    lockBtn:SetText(DB.locked and "解鎖" or "鎖定")
    Print(DB.locked and "已鎖定位置。" or "已解鎖，可以拖曳移動。")
    if KeyBoardBar_SyncOptions then KeyBoardBar_SyncOptions() end
end)

------------------------------------------------------------
-- 鍵
------------------------------------------------------------
local function KeyLook(b, w, h)
    b:SetWidth(w * U - GAP)
    b:SetHeight((h or 1) * U - GAP)
    b:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    b:SetBackdropColor(0.12, 0.12, 0.12, 0.95)
    b:SetBackdropBorderColor(0.45, 0.45, 0.45)
    -- 文字放在上層（冷卻轉圈的上面）
    local ov = CreateFrame("Frame", nil, b)
    ov:SetAllPoints()
    ov:SetFrameLevel(b:GetFrameLevel() + 4)
    b.label = ov:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    b.label:SetPoint("TOPLEFT", 4, -3)
    b.text = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("CENTER", 0, -3)
    b.text:SetWidth(w * U - 6)
    b.count = ov:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -3, 3)
    -- 冷卻剩餘秒數（大字，置中）
    b.cdText = ov:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    b.cdText:SetPoint("CENTER", 0, 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")
    hl:SetPoint("TOPLEFT", 3, -3)
    hl:SetPoint("BOTTOMRIGHT", -3, 3)
end

local function ShowTooltip(b)
    local layer = ViewLayer()
    local info = GetInfo(b, ViewKey())
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    local k = info.kind
    local shown = false
    if k == "slot" or k == "vehicle" or (k == "click" and info.frame and ButtonAction(info.frame)) then
        local slot = ButtonAction(info.frame)
        if slot and HasAction(slot) then shown = GameTooltip:SetAction(slot) ~= false end
    elseif k == "spell" then
        local link = GetSpellLink(info.value)
        if link then GameTooltip:SetHyperlink(link) shown = true end
    elseif k == "item" then
        local _, link = GetItemInfo(info.value)
        if link then GameTooltip:SetHyperlink(link) shown = true end
    elseif k == "mount" then
        local link = GetSpellLink(info.mount)
        if link then GameTooltip:SetHyperlink(link) shown = true end
    elseif k == "stance" then
        GameTooltip:SetShapeshift(info.form)
        shown = true
    elseif k == "pet" then
        GameTooltip:SetPetAction(info.pet)
        shown = true
    end
    if not shown then GameTooltip:SetText(Describe(info), 1, 1, 1) else GameTooltip:AddLine(Describe(info), 0.8, 0.8, 0.8) end
    GameTooltip:AddLine("按鍵：" .. KeyName(layer .. b.key), 1, 0.82, 0)
    if editMode then
        GameTooltip:AddLine("編輯模式：拖曳這顆鍵到另一顆鍵＝互換（按住 Shift＝複製）", 1, 0.6, 0.2, true)
        GameTooltip:AddLine("拖到鍵盤外面＝清除　從法術書拖技能進來＝綁定", 1, 0.6, 0.2, true)
        GameTooltip:AddLine("SeqCast 序列也會一起搬（/sc 的按鍵同步改）", 0.4, 0.8, 1, true)
    else
        GameTooltip:AddLine("左鍵：執行　右鍵：修改這顆鍵", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("把技能／物品／巨集拖到這裡＝綁定", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

------------------------------------------------------------
-- 修改按鍵
------------------------------------------------------------
-- 編輯模式：把 src 的綁定搬到 dst（copy＝保留原本的；否則兩顆鍵互換）
--   一般綁定（技能、物品、巨集、動作條格、遊戲功能）和 SeqCast 序列都一起處理
local function MoveBinding(src, dst, copy)
    if InCombatLockdown() then Print("戰鬥中不能修改按鍵。") return end
    if src == dst then return end
    local srcSeq, dstSeq
    if SeqCastAPI and SeqCastAPI.KeyInfo then
        local n, label, _, variant = SeqCastAPI.KeyInfo(src)
        if n and variant then Print("「" .. label .. "」是序列的修飾鍵版本，請拖它原本那顆鍵。") return end
        srcSeq = n
        n, label, _, variant = SeqCastAPI.KeyInfo(dst)
        if n and variant then Print("目標是序列「" .. label .. "」的修飾鍵版本，請改拖到別顆鍵。") return end
        dstSeq = n
    end
    local srcAct, dstAct = GetBindingAction(src), GetBindingAction(dst)
    if srcAct == "" then srcAct = nil end
    if dstAct == "" then dstAct = nil end
    if not srcSeq and not srcAct then return end
    -- 先把序列從兩顆鍵上拿下來
    if srcSeq and not copy then SeqCastAPI.UnbindKey(src) end
    if dstSeq then SeqCastAPI.UnbindKey(dst) end
    -- 一般綁定
    if srcAct then SetBinding(dst, srcAct) elseif not srcSeq then SetBinding(dst) end
    if not copy then
        if dstAct then SetBinding(src, dstAct) else SetBinding(src) end
    end
    SaveBindings(GetCurrentBindingSet())
    -- 序列綁到新的鍵（互換時對方的序列綁回來）
    if srcSeq then SeqCastAPI.Bind(srcSeq, dst) end
    if dstSeq and not copy then SeqCastAPI.Bind(dstSeq, src) end
    if copy then
        Print(KeyName(src) .. " 複製到 " .. KeyName(dst) .. (srcSeq and "（序列只能綁一顆鍵，所以是搬過去）" or ""))
    else
        Print(KeyName(src) .. " 和 " .. KeyName(dst) .. " 互換")
    end
    Refresh()
end

-- 遊戲預設的綁定：暫時載入預設按鍵讀出來，再載回目前的設定（第一次用到時讀一次，之後查表）
local defaults
local function DefaultAction(key)
    if not defaults and not InCombatLockdown() then
        local set = GetCurrentBindingSet()
        SaveBindings(set)
        LoadBindings(DEFAULT_BINDINGS or 0)
        defaults = {}
        for i = 1, GetNumBindings() do
            local cmd, k1, k2 = GetBinding(i)
            if k1 then defaults[k1] = cmd end
            if k2 then defaults[k2] = cmd end
        end
        LoadBindings(set)
        -- 重新載入按鍵後，請 SeqCast 再套一次它的序列按鍵
        if SeqCastAPI and SeqCastAPI.ApplyBindings then SeqCastAPI.ApplyBindings() end
    end
    return defaults and defaults[key]
end

-- 這顆鍵回到遊戲預設（SeqCast 序列也一起拿掉）
local function ResetKey(key)
    if InCombatLockdown() then Print("戰鬥中不能修改按鍵。") return end
    if SeqCastAPI and SeqCastAPI.KeyInfo then
        local n, label, _, variant = SeqCastAPI.KeyInfo(key)
        if n and variant then
            Print("這個組合鍵是 SeqCast 序列「" .. label .. "」的修飾鍵版本，請在原本那顆鍵恢復預設。")
            return
        end
        if n then SeqCastAPI.UnbindKey(key) end
    end
    local def = DefaultAction(key)
    if def then SetBinding(key, def) else SetBinding(key) end
    SaveBindings(GetCurrentBindingSet())
    Print(KeyName(key) .. " 已恢復預設：" .. (def and CmdName(def) or "（沒有綁定）"))
    Refresh()
end

-- 拖到鍵盤外面：清除這顆鍵
local function ClearKey(key)
    if InCombatLockdown() then Print("戰鬥中不能修改按鍵。") return end
    if SeqCastAPI and SeqCastAPI.KeyInfo then
        local n, label, _, variant = SeqCastAPI.KeyInfo(key)
        if n and not variant then SeqCastAPI.UnbindKey(key) end
    end
    SetBinding(key)
    SaveBindings(GetCurrentBindingSet())
    Print("已清除 " .. KeyName(key) .. " 的綁定。")
    Refresh()
end

-- 拖曳時跟著游標的圖示
local dragIcon = CreateFrame("Frame", nil, UIParent)
dragIcon:SetFrameStrata("TOOLTIP")
dragIcon:SetWidth(32)
dragIcon:SetHeight(32)
dragIcon.tex = dragIcon:CreateTexture(nil, "OVERLAY")
dragIcon.tex:SetAllPoints()
dragIcon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
dragIcon:Hide()
dragIcon:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s + 18, y / s - 18)
end)
local dragSrc

local function SetKey(key, how, value)
    if InCombatLockdown() then
        Print("戰鬥中不能修改按鍵。")
        return
    end
    -- SeqCast 的序列按鍵會蓋過一般按鍵：改成別的功能時，先解除那個序列
    if how ~= "seq" and SeqCastAPI and SeqCastAPI.KeyInfo then
        local name, label, _, variant = SeqCastAPI.KeyInfo(key)
        if name then
            if variant then
                Print("這個組合鍵是 SeqCast 序列「" .. label .. "」的修飾鍵版本（Shift／Ctrl／Alt＋同一顆鍵），請在 SeqCast 裡改那個序列的按鍵。")
                return
            end
            SeqCastAPI.UnbindKey(key)
        end
    end
    if how == "seq" then
        SeqCastAPI.Bind(value, key)
        Refresh()
        return
    elseif how == "spell" then
        SetBindingSpell(key, value)
    elseif how == "item" then
        SetBindingItem(key, value)
    elseif how == "macro" then
        SetBindingMacro(key, value)
    elseif how == "mount" then
        local fr = MountButton(value)
        if not fr then Print("找不到這個坐騎。") return end
        SetBindingClick(key, fr:GetName())
    elseif how == "cmd" then
        SetBinding(key, value)
    else
        SetBinding(key)
    end
    SaveBindings(GetCurrentBindingSet())
    if how == "clear" then
        Print("已清除 " .. KeyName(key) .. " 的綁定。")
    else
        Print(KeyName(key) .. " → " .. Describe(Resolve(key)))
    end
    Refresh()
end

-- 拖曳放上來：技能、物品、巨集
local function DropOn(b)
    local key = ViewLayer() .. b.key
    local t, a1, a2 = GetCursorInfo()
    if not t then return end
    if t == "spell" then
        local name = GetSpellName(a1, a2)
        if name then SetKey(key, "spell", name) end
    elseif t == "item" then
        local name = GetItemInfo(a1)
        if name then SetKey(key, "item", name) end
    elseif t == "macro" then
        local name = GetMacroInfo(a1)
        if name then SetKey(key, "macro", name) end
    elseif t == "companion" then
        -- 從坐騎／小寵物頁拖過來：GetCursorInfo 回傳 "companion", 第幾個, "MOUNT"／"CRITTER"
        local _, _, sid = GetCompanionInfo(a2, a1)
        if sid then SetKey(key, "mount", sid) end
    else
        Print("這種東西不能直接綁定（可以先放到動作條上，再把那一格綁到這顆鍵）。")
        Refresh() -- 放回原本的施放設定
        return
    end
    ClearCursor()
    Refresh()
end

-- 給 SeqCast 用：SeqCast 按鍵面板的大圖示拖到這裡的某顆鍵上放開＝把整個序列綁到那顆鍵（目前顯示的那一層）
KeyBoardBarAPI = KeyBoardBarAPI or {}
function KeyBoardBarAPI.DropSequence(target, name)
    if not (target and target.key and target.infos and name) then return false end
    SetKey(ViewLayer() .. target.key, "seq", name)
    return true
end
-- 給 SeqCast 用：特殊列（圖騰、姿態、聖印…）的大圖示拖過來＝把那個技能綁到這顆鍵
function KeyBoardBarAPI.DropSpell(target, spell)
    if not (target and target.key and target.infos and spell) then return false end
    SetKey(ViewLayer() .. target.key, "spell", spell)
    return true
end

local menuFrame = CreateFrame("Frame", "KeyBoardBarMenu", UIParent, "UIDropDownMenuTemplate")
local function ShowMenu(b)
    local key = ViewLayer() .. b.key
    local info = Resolve(key)
    local menu = {}
    menu[#menu + 1] = { text = KeyName(key) .. "：" .. Describe(info), isTitle = true, notCheckable = true }
    -- SeqCast 序列
    if SeqCastAPI and SeqCastAPI.List then
        local sub = {}
        for _, s in ipairs(SeqCastAPI.List()) do
            local name = s.name
            sub[#sub + 1] = {
                text = s.label .. (s.key and ("  |cff888888(" .. KeyName(s.key) .. ")|r") or ""),
                icon = s.icon,
                checked = info.kind == "seq" and info.seq == name,
                func = function() SetKey(key, "seq", name) end,
            }
        end
        if #sub == 0 then sub[1] = { text = "（目前天賦沒有序列）", disabled = true, notCheckable = true } end
        menu[#menu + 1] = { text = "|cff66ccffSeqCast 序列|r", hasArrow = true, notCheckable = true, menuList = sub }
    end
    -- 動作條
    local bars = {}
    for _, bar in ipairs(BARS) do
        local sub = {}
        for i = 1, 12 do
            local cmd = bar.cmd .. i
            local slot = ButtonAction(_G[bar.frame .. i])
            local name = ActionName(slot)
            sub[#sub + 1] = {
                text = i .. "　" .. (name or "|cff888888（空格）|r"),
                icon = slot and GetActionTexture(slot) or nil,
                checked = info.action == cmd,
                func = function() SetKey(key, "cmd", cmd) end,
            }
        end
        bars[#bars + 1] = { text = bar.label, hasArrow = true, notCheckable = true, menuList = sub }
    end
    menu[#menu + 1] = { text = "動作條", hasArrow = true, notCheckable = true, menuList = bars }
    -- 遊戲功能
    for _, g in ipairs(CMD_GROUPS) do
        local sub = {}
        for _, cmd in ipairs(g.list) do
            if _G["BINDING_NAME_" .. cmd] then
                local c = cmd
                sub[#sub + 1] = {
                    text = CmdName(c), checked = info.action == c,
                    func = function() SetKey(key, "cmd", c) end,
                }
            end
        end
        menu[#menu + 1] = { text = g.label, hasArrow = true, notCheckable = true, menuList = sub }
    end
    local def = DefaultAction(key)
    menu[#menu + 1] = { text = "|cff66ff66恢復預設|r" .. (def and ("  |cff888888(" .. CmdName(def) .. ")|r") or "  |cff888888(預設沒有綁定)|r"),
        notCheckable = true, func = function() ResetKey(key) end }
    menu[#menu + 1] = { text = "|cffff6060清除這顆鍵|r", notCheckable = true, func = function() SetKey(key, "clear") end }
    menu[#menu + 1] = { text = "|cff888888提示：把技能／物品／巨集拖到鍵上就能綁定|r", notCheckable = true, disabled = true }
    menu[#menu + 1] = { text = "取消", notCheckable = true }
    EasyMenu(menu, menuFrame, "cursor", 0, 0, "MENU")
end

------------------------------------------------------------
-- 建立鍵盤
------------------------------------------------------------
local idx = 0
local allKeys = {} -- 所有鍵（含修飾鍵），排版用
local function MakeKey(key, w, h, group, col, row)
    idx = idx + 1
    local b
    if MODKEY[key] then
        b = CreateFrame("Button", "KeyBoardBarMod" .. idx, f)
        KeyLook(b, w, h)
        b.mod = MODKEY[key]
        b.text:SetText(KEYLABEL[key])
        b.text:SetFontObject("GameFontNormal")
        b:SetScript("OnClick", function(self)
            -- 點一下固定顯示這一層，再點一下回到「自動」
            SetLayer(DB.layer == self.mod and "auto" or self.mod)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(KEYLABEL[key] .. " 層")
            GameTooltip:AddLine("點一下：固定顯示 " .. KEYLABEL[key] .. "＋按鍵 的綁定；再點一下回到自動", 0.8, 0.8, 0.8, true)
            GameTooltip:AddLine("自動：按住 Shift／Ctrl／Alt 時會自動切換", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        modKeys[#modKeys + 1] = b
    else
        b = CreateFrame("Button", "KeyBoardBarKey" .. idx, f, "SecureActionButtonTemplate")
        KeyLook(b, w, h)
        b.key = key
        b.infos = {}
        b:RegisterForClicks("AnyUp")
        b:RegisterForDrag("LeftButton")
        local s = math.min(w * U, U) - GAP - 8
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetWidth(s)
        b.icon:SetHeight(s)
        b.icon:SetPoint("CENTER")
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.cd = CreateFrame("Cooldown", "KeyBoardBarKey" .. idx .. "Cooldown", b, "CooldownFrameTemplate")
        b.cd:SetAllPoints(b.icon)
        b.label:SetText(KEYLABEL[key] or key)
        -- 游標上拿著東西時點下去＝綁定（先清掉施放設定，避免順便放出技能）
        b:SetScript("PreClick", function(self)
            if GetCursorInfo() and not InCombatLockdown() then
                for _, p in pairs(PFX) do self:SetAttribute(p .. "type1", nil) end
                self.dropping = true
            end
        end)
        b:HookScript("OnClick", function(self, button)
            if self.dropping then
                self.dropping = nil
                DropOn(self)
                return
            end
            if button == "RightButton" then
                ShowMenu(self)
                return
            end
            if button ~= "LeftButton" or editMode then return end
            -- 介面功能（背包、人物…）：用遊戲的按鍵指令執行
            local info = self.infos[HeldMod()]
            if info and info.kind == "cmd" and RUNNABLE[info.cmd] then RunBinding(info.cmd) end
        end)
        b:SetScript("OnReceiveDrag", function(self) DropOn(self) end)
        -- 編輯模式：拖曳這顆鍵 → 放到別顆鍵＝互換（Shift＝複製），拖到鍵盤外＝清除
        b:SetScript("OnDragStart", function(self)
            if not editMode or InCombatLockdown() then return end
            local key = ViewLayer() .. self.key
            local info = Resolve(key)
            if info.kind == "none" then return end
            dragSrc = { btn = self, key = key, copy = IsShiftKeyDown() }
            local tex = Visual(info)
            dragIcon.tex:SetTexture(tex ~= "portrait" and tex or "Interface\\Icons\\INV_Misc_QuestionMark")
            dragIcon:Show()
            self:SetAlpha(0.4)
        end)
        b:SetScript("OnDragStop", function(self)
            dragIcon:Hide()
            self:SetAlpha(1)
            local src = dragSrc
            dragSrc = nil
            if not src then return end
            local target = GetMouseFocus()
            if target and target.key and target.infos and target ~= src.btn then
                MoveBinding(src.key, ViewLayer() .. target.key, src.copy or IsShiftKeyDown())
            elseif not MouseIsOver(f) then
                ClearKey(src.key)
            end
        end)
        b:SetScript("OnEnter", ShowTooltip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        keys[#keys + 1] = b
    end
    b.group, b.col, b.row = group, col, row
    allKeys[#allKeys + 1] = b
    return b
end

-- 主鍵盤（第 0 列＝Esc、F1–F12，群組 fn；其他列群組 main）
local maxW = 0
for row, list in ipairs(LAYOUT) do
    local col = 0
    for _, k in ipairs(list) do
        local w = k[2] or 1
        if k[1] then MakeKey(k[1], w, 1, row == 1 and "fn" or "main", col, row - 1) end
        col = col + w
    end
    if col > maxW then maxW = col end
end
-- 數字鍵盤：{ 按鍵, 欄, 列, 寬, 高 }（列對齊主鍵盤的數字列～空白鍵列）
local NUMPAD = {
    { "NUMLOCK", 0, 1 }, { "NUMPADDIVIDE", 1, 1 }, { "NUMPADMULTIPLY", 2, 1 }, { "NUMPADMINUS", 3, 1 },
    { "NUMPAD7", 0, 2 }, { "NUMPAD8", 1, 2 }, { "NUMPAD9", 2, 2 }, { "NUMPADPLUS", 3, 2, 1, 2 },
    { "NUMPAD4", 0, 3 }, { "NUMPAD5", 1, 3 }, { "NUMPAD6", 2, 3 },
    { "NUMPAD1", 0, 4 }, { "NUMPAD2", 1, 4 }, { "NUMPAD3", 2, 4 },
    { "NUMPAD0", 0, 5, 2 }, { "NUMPADDECIMAL", 2, 5 },
}
for _, k in ipairs(NUMPAD) do MakeKey(k[1], k[4] or 1, k[5] or 1, "num", k[2], k[3]) end
-- 滑鼠按鍵
for i, k in ipairs(MOUSE) do MakeKey(k, 1.5, 1, "mouse", 0, i) end
local numTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
numTitle:SetText("數字鍵盤")
local mouseTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
mouseTitle:SetText("滑鼠")

-- 依設定排版：功能鍵列、數字鍵盤、滑鼠鍵可以各自隱藏（戰鬥中不能動安全按鈕，脫離戰鬥再排）
local pendingLayout = false
local function Layout()
    if not DB then return end
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    pendingLayout = false
    local top = DB.showFn and 0 or 1 -- 不顯示功能鍵列時，全部往上移一列
    local xNum = maxW + 0.5
    local xMouse = DB.showNum and (xNum + 4.5) or xNum
    local right = maxW
    if DB.showNum then right = xNum + 4 end
    if DB.showMouse then right = xMouse + 1.5 end
    local function place(b, x)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + x * U, -(HEADER + (b.row - top) * U))
        b:Show()
    end
    for _, b in ipairs(allKeys) do
        local g = b.group
        if g == "fn" and not DB.showFn then
            b:Hide()
        elseif g == "num" and not DB.showNum then
            b:Hide()
        elseif g == "mouse" and not DB.showMouse then
            b:Hide()
        elseif g == "num" then
            place(b, xNum + b.col)
        elseif g == "mouse" then
            place(b, xMouse)
        else
            place(b, b.col)
        end
    end
    -- 小標題放在第 0 列（功能鍵列）的位置；功能鍵列隱藏時就不顯示
    numTitle:ClearAllPoints()
    numTitle:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + xNum * U, -(HEADER + 12))
    if DB.showNum and DB.showFn then numTitle:Show() else numTitle:Hide() end
    mouseTitle:ClearAllPoints()
    mouseTitle:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + xMouse * U, -(HEADER + 12))
    if DB.showMouse and DB.showFn then mouseTitle:Show() else mouseTitle:Hide() end
    f:SetWidth(PAD * 2 + right * U - GAP)
    f:SetHeight(HEADER + (#LAYOUT - top) * U + PAD - GAP)
    f:SetBackdropColor(0, 0, 0, DB.alpha)
    f:SetBackdropBorderColor(0.6, 0.6, 0.6, DB.alpha > 0.05 and 1 or 0)
end
------------------------------------------------------------
-- 更新
------------------------------------------------------------
local function ApplySecure()
    for _, b in ipairs(keys) do
        for mod, p in pairs(PFX) do
            local info = b.infos[mod]
            -- 先清掉舊的（例如原本是巨集名稱、現在改成巨集文字，舊的 macro 屬性會優先被用到）
            for _, a in ipairs(ATTR_ALL) do b:SetAttribute(p .. a .. "1", nil) end
            if info and info.type and info.value and not editMode then
                b:SetAttribute(p .. "type1", info.type == "mtext" and "macro" or info.type)
                b:SetAttribute(p .. ATTR[info.type] .. "1", info.value)
            else
                b:SetAttribute(p .. "type1", nil)
            end
        end
    end
    pendingSecure = false
end

function Refresh()
    if not DB then return end
    for _, b in ipairs(keys) do
        for mod in pairs(PFX) do b.infos[mod] = Resolve(mod .. b.key) end
        b.infos.VEH = nil
    end
    -- 戰鬥中不能改安全按鈕：脫離戰鬥再套用（顯示照樣更新）
    if InCombatLockdown() then pendingSecure = true else ApplySecure() end
    lastLayer = nil
    UpdateVisuals()
    if RefreshTray then RefreshTray() end
end

local function SetEditMode(v)
    if v and InCombatLockdown() then Print("戰鬥中不能進入編輯模式。") return end
    editMode = v and true or false
    if editMode then editBtn:LockHighlight() else editBtn:UnlockHighlight() end
    editBtn:SetText(editMode and "完成" or "編輯")
    if editMode then
        -- 順便打開法術書，方便直接把技能拖到鍵上
        if SpellBookFrame and not SpellBookFrame:IsShown() and ToggleSpellBook then ToggleSpellBook(BOOKTYPE_SPELL) end
        Print("編輯模式：拖曳鍵＝互換（Shift＝複製）、拖到鍵盤外＝清除、從法術書拖技能進來＝綁定。按「完成」結束。")
    end
    lastLayer = nil
    if InCombatLockdown() then pendingSecure = true else ApplySecure() end
    UpdateVisuals()
end
editBtn:SetScript("OnClick", function() SetEditMode(not editMode) end)
editBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("編輯模式")
    GameTooltip:AddLine("拖曳鍵盤上的鍵到另一顆鍵＝互換（按住 Shift＝複製），拖到外面＝清除。", 1, 1, 1, true)
    GameTooltip:AddLine("SeqCast 序列一起搬，/sc 的按鍵同步修改。編輯中點鍵不會施放。", 0.6, 0.8, 1, true)
    GameTooltip:Show()
end)
editBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

function UpdateVisuals()
    if not DB or not f:IsShown() then return end
    -- 上下載具／附身：自動切換（之後玩家可以自己切回）
    local vs = VehicleState()
    if vs ~= lastVehState then
        lastVehState = vs
        vehicleView = vs and true or false
        for _, b in ipairs(keys) do b.infos.VEH = nil end
    end
    local layer = ViewKey()
    if layer ~= lastLayer then
        lastLayer = layer
        local name
        if layer == "VEH" then
            name = (vs == "possess") and "附身技能" or "載具技能"
            layerText:SetText("顯示：" .. name .. (vs and "（自動）" or "（沒在載具上）"))
        else
            name = layer == "" and "一般" or layer:sub(1, -2):lower():gsub("^%l", string.upper)
            layerText:SetText("顯示：" .. name .. (DB.layer == "auto" and "（自動）" or "（固定）"))
        end
        for _, t in ipairs(tabs) do
            local on = (t.layer == "VEH") and vehicleView or (not vehicleView and t.layer == DB.layer)
            if on then t:LockHighlight() else t:UnlockHighlight() end
        end
        for _, m in ipairs(modKeys) do
            if m.mod == layer then m:SetBackdropBorderColor(1, 0.82, 0) else m:SetBackdropBorderColor(0.45, 0.45, 0.45) end
        end
    end
    for _, b in ipairs(keys) do
      if b:IsShown() then
        local info = GetInfo(b, layer)
        local tex, text, s, d, e, usable, count, active = Visual(info)
        if tex == "portrait" then
            SetPortraitTexture(b.icon, "player")
            b.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
            b.icon:Show()
        elseif tex then
            b.icon:SetTexture(tex)
            b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b.icon:Show()
        else
            b.icon:Hide()
        end
        b.text:SetText(tex and "" or (text or ""))
        if tex then
            if usable == 1 then
                b.icon:SetVertexColor(1, 1, 1)
            elseif usable == 2 then
                b.icon:SetVertexColor(0.5, 0.5, 1)
            else
                b.icon:SetVertexColor(0.4, 0.4, 0.4)
            end
        end
        -- 數量：數字（大於 0 才顯示）或物品的文字（用完時的紅色 0）
        if type(count) == "string" then b.count:SetText(count)
        else b.count:SetText(count and count > 0 and count or "") end
        local left = (s and d and s > 0 and d > 1.5) and (s + d - GetTime()) or 0
        if left > 0 then
            if b.cdS ~= s or b.cdD ~= d then
                CooldownFrame_SetTimer(b.cd, s, d, e or 1)
                b.cdS, b.cdD = s, d
            end
            if DB.cdNumbers ~= false then
                -- 1 分鐘以上顯示「分」，10 秒以下顯示小數；快好了變紅
                local txt
                if left >= 3600 then
                    txt = format("%dh", math.ceil(left / 3600))
                elseif left >= 60 then
                    txt = format("%dm", math.ceil(left / 60))
                elseif left >= 10 then
                    txt = format("%d", math.ceil(left))
                else
                    txt = format("%.1f", left)
                end
                b.cdText:SetText(txt)
                if left < 5 then
                    b.cdText:SetTextColor(1, 0.25, 0.25)
                elseif left < 60 then
                    b.cdText:SetTextColor(1, 1, 0.3)
                else
                    b.cdText:SetTextColor(0.9, 0.9, 0.9)
                end
            else
                b.cdText:SetText("")
            end
        elseif s and d and s > 0 and d > 0 and DB.gcdAnim ~= false then
            -- 公共冷卻（GCD）：只轉圈，不顯示數字
            if b.cdS ~= s or b.cdD ~= d then
                CooldownFrame_SetTimer(b.cd, s, d, e or 1)
                b.cdS, b.cdD = s, d
            end
            b.cdText:SetText("")
        else
            if b.cdS then
                b.cd:Hide()
                b.cdS, b.cdD = nil, nil
            end
            b.cdText:SetText("")
        end
        -- 邊框：SeqCast 序列＝藍、生效中＝黃、沒綁定＝暗
        local k = info.kind
        if editMode then
            b:SetBackdropBorderColor(1, 0.5, 0.1)
        elseif active then
            b:SetBackdropBorderColor(1, 0.82, 0)
        elseif k == "vehicle" then
            b:SetBackdropBorderColor(0.3, 1, 0.3)
        elseif k == "seq" then
            b:SetBackdropBorderColor(0.3, 0.6, 1)
        elseif k == "none" then
            b:SetBackdropBorderColor(0.25, 0.25, 0.25)
        else
            b:SetBackdropBorderColor(0.55, 0.55, 0.55)
        end
        b.label:SetTextColor(k == "none" and 0.45 or 0.85, k == "none" and 0.45 or 0.85, k == "none" and 0.45 or 0.85)
        if DB.hideLabels then b.label:Hide() else b.label:Show() end
        b:SetAlpha((DB.dimEmpty and k == "none") and 0.35 or 1)
      end
    end
end

------------------------------------------------------------
-- 給其他插件用：滑鼠放開的位置是哪一顆鍵（含目前顯示的 Shift／Ctrl／Alt 層）
--   /sc 的序列圖示拖到這裡＝綁定那顆鍵
------------------------------------------------------------
function KeyBoardBar_KeyOf(frame)
    while frame do
        if frame.key and frame.infos then return ViewLayer() .. frame.key end
        frame = frame.GetParent and frame:GetParent()
    end
    -- 滑鼠焦點抓不到時：直接看游標在哪一顆鍵上
    if f:IsVisible() then
        for _, b in ipairs(keys) do
            if b:IsVisible() and MouseIsOver(b) then return ViewLayer() .. b.key end
        end
    end
end

------------------------------------------------------------
-- 序列托盤：/sc 勾了「不綁鍵上鍵盤」的序列，放在鍵盤下方一排
--   左鍵＝施放（跟按鍵一樣）；拖到鍵上＝綁定那顆鍵
------------------------------------------------------------
local tray = CreateFrame("Frame", "KeyBoardBarTray", f)
tray:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, 2)
tray:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, 2)
tray:SetHeight(40)
tray:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
tray:SetBackdropColor(0, 0, 0, 0.75)
tray:SetBackdropBorderColor(0.3, 0.6, 1)
tray:Hide()
local trayTitle = tray:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
trayTitle:SetPoint("LEFT", 8, 0)
trayTitle:SetText("序列")
local trayBtns = {}
local trayPending = false
local trayDrag

local function TrayButton(i)
    local b = trayBtns[i]
    if b then return b end
    b = CreateFrame("Button", "KeyBoardBarTray" .. i, tray, "SecureActionButtonTemplate")
    b:SetWidth(30)
    b:SetHeight(30)
    b:SetPoint("LEFT", trayTitle, "RIGHT", 6 + (i - 1) * 34, 0)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.key = nil -- 不是鍵（避免被當成鍵盤上的鍵）
    b.keyText = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    b.keyText:SetPoint("TOPRIGHT", -1, -1)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("|cff66ccffSeqCast|r " .. (self.label or ""))
        GameTooltip:AddLine(self.bound and ("按鍵：" .. KeyName(self.bound)) or "還沒綁按鍵", 1, 0.82, 0)
        GameTooltip:AddLine("左鍵：施放　拖到鍵盤上的某顆鍵：綁定那顆鍵", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not self.seq then return end
        trayDrag = self.seq
        dragIcon.tex:SetTexture(self.icon:GetTexture())
        dragIcon:Show()
    end)
    b:SetScript("OnDragStop", function(self)
        dragIcon:Hide()
        local name = trayDrag
        trayDrag = nil
        if not name then return end
        local key = KeyBoardBar_KeyOf(GetMouseFocus())
        if key and SeqCastAPI and SeqCastAPI.Bind then
            SeqCastAPI.Bind(name, key)
            Print(format("「%s」綁到 %s。", self.label or name, KeyName(key)))
        else
            Print("要拖到鍵盤上的某一顆鍵再放開，才會綁定。")
        end
    end)
    trayBtns[i] = b
    return b
end

function RefreshTray()
    if not DB then return end
    if InCombatLockdown() then trayPending = true return end
    trayPending = false
    local list = {}
    if SeqCastAPI and SeqCastAPI.List then
        for _, s in ipairs(SeqCastAPI.List()) do
            if s.tray then list[#list + 1] = s end
        end
    end
    for i, s in ipairs(list) do
        local b = TrayButton(i)
        b.seq, b.label, b.bound = s.name, s.label, s.key
        b.icon:SetTexture(s.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.keyText:SetText(s.key and KeyName(s.key) or "")
        b:SetAttribute("type1", "click")
        b:SetAttribute("clickbutton1", _G[SeqCastAPI.ButtonName(s.name)])
        b:Show()
    end
    for i = #list + 1, #trayBtns do trayBtns[i]:Hide() end
    if #list > 0 then tray:Show() else tray:Hide() end
end
local trayEv = CreateFrame("Frame")
trayEv:RegisterEvent("PLAYER_REGEN_ENABLED")
trayEv:SetScript("OnEvent", function() if trayPending then RefreshTray() end end)

local elapsed = 0
f:SetScript("OnUpdate", function(self, el)
    elapsed = elapsed + el
    -- 修飾鍵一變就馬上換層；其他（冷卻、可用）每 0.2 秒
    if elapsed < 0.2 and ViewKey() == lastLayer then return end
    elapsed = 0
    UpdateVisuals()
end)
f:SetScript("OnShow", function() Refresh() end)

------------------------------------------------------------
-- 顯示／隱藏、鎖定（鍵盤上有安全按鈕，戰鬥中不能顯示／隱藏，脫離戰鬥再做）
------------------------------------------------------------
local pendingShow
function KeyBoardBar_Show(v)
    DB.shown = v and true or false
    if InCombatLockdown() then
        pendingShow = DB.shown
        Print("戰鬥中不能顯示／隱藏，脫離戰鬥後自動處理。")
        return
    end
    if v then f:Show() else f:Hide() end
end
local function SetLocked(v)
    DB.locked = v and true or false
    lockBtn:SetText(DB.locked and "解鎖" or "鎖定")
end
local function ApplyScale(s)
    -- 以中心為準縮放，視窗不會跑掉
    DB.scale = s
    f:SetScale(s)
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_MACROS", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED",
    "UPDATE_SHAPESHIFT_FORMS", "PET_BAR_UPDATE", "BAG_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
    ev:RegisterEvent(e)
end
local refreshQueued = false
local function QueueRefresh()
    -- 同一瞬間很多事件（換頁會觸發十幾個）只更新一次
    if refreshQueued then return end
    refreshQueued = true
    local t = 0
    ev:SetScript("OnUpdate", function(self, el)
        t = t + el
        if t < 0.1 then return end
        self:SetScript("OnUpdate", nil)
        refreshQueued = false
        Refresh()
    end)
end
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= "KeyBoardBar" then return end
        KeyBoardBarDB = KeyBoardBarDB or {}
        DB = KeyBoardBarDB
        if DB.shown == nil then DB.shown = true end
        DB.layer = DB.layer or "auto"
        DB.scale = DB.scale or 0.8
        if DB.showFn == nil then DB.showFn = true end
        if DB.showNum == nil then DB.showNum = true end
        if DB.showMouse == nil then DB.showMouse = true end
        DB.alpha = DB.alpha or 0.75
        f:SetScale(DB.scale)
        Layout()
        f:ClearAllPoints()
        if DB.pos then
            f:SetPoint(DB.pos[1], UIParent, DB.pos[2], DB.pos[3], DB.pos[4])
        else
            f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 160)
        end
        lockBtn:SetText(DB.locked and "解鎖" or "鎖定")
        -- 跟 SeqCast 互通：SeqCast 改按鍵時這裡跟著更新
        if SeqCastAPI and SeqCastAPI.Register then SeqCastAPI.Register(QueueRefresh) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if DB.shown then f:Show() end
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingLayout then Layout() end
        if pendingShow ~= nil then
            local v = pendingShow
            pendingShow = nil
            KeyBoardBar_Show(v)
        end
        if not pendingSecure then return end
    end
    QueueRefresh()
end)

------------------------------------------------------------
-- 設定介面（介面 > 插件 > 鍵盤快捷列）
------------------------------------------------------------
local opt = CreateFrame("Frame", "KeyBoardBarOptions", UIParent)
opt.name = "鍵盤快捷列"
opt:Hide()

local optTitle = opt:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
optTitle:SetPoint("TOPLEFT", 16, -16)
optTitle:SetText("鍵盤快捷列")
local optSub = opt:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
optSub:SetPoint("TOPLEFT", optTitle, "BOTTOMLEFT", 0, -8)
optSub:SetWidth(580)
optSub:SetJustifyH("LEFT")
optSub:SetText("用鍵盤的樣子顯示遊戲裡每一顆鍵的功能。左鍵＝執行，右鍵＝修改這顆鍵，把技能／物品／巨集拖到鍵上＝綁定。按住 Shift／Ctrl／Alt 會顯示組合鍵那一層。")

local controls = {}
local function OptCheck(text, tip, y, get, set)
    local name = "KeyBoardBarOpt" .. (#controls + 1)
    local cb = CreateFrame("CheckButton", name, opt, "OptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 16, y)
    _G[name .. "Text"]:SetText(text)
    cb.tooltipText = tip
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    cb.sync = function() cb:SetChecked(get()) end
    controls[#controls + 1] = cb
    return cb
end
local function OptSlider(text, y, minV, maxV, step, get, set, fmt)
    local name = "KeyBoardBarOpt" .. (#controls + 1)
    local s = CreateFrame("Slider", name, opt, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", 24, y)
    s:SetWidth(240)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    _G[name .. "Low"]:SetText(fmt(minV))
    _G[name .. "High"]:SetText(fmt(maxV))
    local function label(v) _G[name .. "Text"]:SetText(text .. "：" .. fmt(v)) end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        label(v)
        if not self.syncing then set(v) end
    end)
    s.sync = function()
        s.syncing = true
        s:SetValue(get())
        label(get())
        s.syncing = false
    end
    controls[#controls + 1] = s
    return s
end
local function Relayout()
    if InCombatLockdown() then Print("戰鬥中不能改排版，脫離戰鬥後自動套用。") end
    Layout()
    Refresh()
end

OptCheck("顯示鍵盤快捷列", "關掉後可以輸入 /kb 再打開。", -70,
    function() return DB.shown end, function(v) KeyBoardBar_Show(v) end)
OptCheck("鎖定位置", "鎖定後不能拖曳移動（標題列上也有「鎖定」按鈕）。", -96,
    function() return DB.locked end, function(v) SetLocked(v) end)
OptCheck("顯示功能鍵列（Esc、F1～F12）", nil, -132,
    function() return DB.showFn end, function(v) DB.showFn = v Relayout() end)
OptCheck("顯示數字鍵盤", nil, -158,
    function() return DB.showNum end, function(v) DB.showNum = v Relayout() end)
OptCheck("顯示滑鼠按鍵（中鍵、側鍵、滾輪）", nil, -184,
    function() return DB.showMouse end, function(v) DB.showMouse = v Relayout() end)
OptCheck("沒有綁定的鍵變淡", "讓有功能的鍵比較明顯。", -210,
    function() return DB.dimEmpty end, function(v) DB.dimEmpty = v Refresh() end)
OptCheck("顯示鍵名（左上角的 Q、W、E…）", nil, -236,
    function() return not DB.hideLabels end, function(v) DB.hideLabels = not v Refresh() end)
OptCheck("顯示冷卻數字（剩幾秒）", "冷卻中的鍵中間顯示剩餘時間；轉圈的陰影一直都有。", -262,
    function() return DB.cdNumbers ~= false end, function(v) DB.cdNumbers = v Refresh() end)
OptCheck("顯示公共冷卻（GCD）轉圈", "放完技能後每顆鍵都轉一圈公共冷卻（不顯示數字）。/sc 的「面板外觀」也可以切換。", -288,
    function() return DB.gcdAnim ~= false end, function(v) DB.gcdAnim = v Refresh() end)

OptSlider("大小", -316, 0.5, 1.5, 0.05, function() return DB.scale end, function(v) ApplyScale(v) end,
    function(v) return format("%d%%", v * 100 + 0.5) end)
OptSlider("背景不透明度", -371, 0, 1, 0.05, function() return DB.alpha end,
    function(v) DB.alpha = v Layout() end, function(v) return format("%d%%", v * 100 + 0.5) end)

local function OptButton(text, w, x, y, fn)
    local b = CreateFrame("Button", "KeyBoardBarOpt" .. (#controls + 1) .. "Btn", opt, "UIPanelButtonTemplate")
    b:SetWidth(w)
    b:SetHeight(22)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end
OptButton("重設位置與大小", 130, 16, -416, function()
    DB.pos = nil
    ApplyScale(0.8)
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 160)
    KeyBoardBar_SyncOptions()
    Print("已重設位置與大小。")
end)
OptButton("重新讀取按鍵", 130, 152, -416, function()
    Refresh()
    Print("已重新讀取所有按鍵。")
end)

local optHelp = opt:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
optHelp:SetPoint("TOPLEFT", 16, -456)
optHelp:SetWidth(580)
optHelp:SetJustifyH("LEFT")
optHelp:SetText("邊框顏色：|cff66ccff藍色|r＝SeqCast 序列　|cffffd100黃色|r＝生效中（目前姿態、自動攻擊…）　暗＝沒有綁定\n" ..
    "戰鬥中不能修改按鍵、不能顯示／隱藏或改排版（遊戲限制），點擊施放照常。\n" ..
    "移動、選目標這類功能只能用真的鍵盤按，點快捷列不會執行（可以拿來綁鍵）。\n" ..
    "指令：/kb 顯示／隱藏　/kb lock 鎖定　/kb scale 0.8 大小　/kb reset 重設　/kb config 打開這個設定")

function KeyBoardBar_SyncOptions()
    if not DB then return end
    for _, c in ipairs(controls) do c.sync() end
end
opt:SetScript("OnShow", KeyBoardBar_SyncOptions)
InterfaceOptions_AddCategory(opt)

function KeyBoardBar_OpenOptions()
    -- 3.3.5 第一次開常常停在別的分頁，叫兩次才會跳到這裡
    InterfaceOptionsFrame_OpenToCategory(opt)
    InterfaceOptionsFrame_OpenToCategory(opt)
end

------------------------------------------------------------
-- 指令
------------------------------------------------------------
------------------------------------------------------------
-- 其他角色（像 ElvUI）：套用其他帳號／角色的按鍵設定與外觀設定
--   資料由遊戲資料夾裡的 SeqCastSync 工具產生（KeyBoardBarShared）
--   按鍵：先恢復遊戲預設，再套用那個角色改過的按鍵（跟遊戲存檔的方式一樣）
--   套用前會備份目前的按鍵，可以還原
------------------------------------------------------------
do
    local ALLKEYS
    local function AllKeys()
        if ALLKEYS then return ALLKEYS end
        ALLKEYS = {}
        local base = { "ESCAPE", "TAB", "CAPSLOCK", "SPACE", "ENTER", "BACKSPACE", "`", "-", "=", "[", "]", "\\",
            ";", "'", ",", ".", "/", "INSERT", "DELETE", "HOME", "END", "PAGEUP", "PAGEDOWN", "UP", "DOWN", "LEFT",
            "RIGHT", "NUMLOCK", "NUMPADDIVIDE", "NUMPADMULTIPLY", "NUMPADMINUS", "NUMPADPLUS", "NUMPADDECIMAL",
            "BUTTON1", "BUTTON2", "BUTTON3", "BUTTON4", "BUTTON5", "MOUSEWHEELUP", "MOUSEWHEELDOWN", "PRINTSCREEN" }
        for i = 0, 9 do base[#base + 1] = tostring(i); base[#base + 1] = "NUMPAD" .. i end
        for i = 1, 12 do base[#base + 1] = "F" .. i end
        for c = 65, 90 do base[#base + 1] = string.char(c) end
        for _, m in ipairs({ "", "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-" }) do
            for _, k in ipairs(base) do ALLKEYS[#ALLKEYS + 1] = m .. k end
        end
        return ALLKEYS
    end

    -- 目前所有按鍵：{ {key, command}, ... }
    local function CurrentBindings()
        local out, seen = {}, {}
        for i = 1, GetNumBindings() do
            local cmd, k1, k2 = GetBinding(i)
            for _, k in ipairs({ k1, k2 }) do
                if k and not seen[k] then
                    seen[k] = true
                    out[#out + 1] = { k, cmd }
                end
            end
        end
        for _, k in ipairs(AllKeys()) do
            if not seen[k] then
                local a = GetBindingAction(k)
                if a and a ~= "" then
                    seen[k] = true
                    out[#out + 1] = { k, a }
                end
            end
        end
        return out
    end

    local function ApplyList(list)
        for _, b in ipairs(list) do
            local k, cmd = b[1], b[2]
            local sp, it, mc = cmd:match("^SPELL (.+)$"), cmd:match("^ITEM (.+)$"), cmd:match("^MACRO (.+)$")
            local cf, cb = cmd:match("^CLICK ([^:]+):?(.*)$")
            if cmd == "NONE" then
                SetBinding(k)
            elseif sp then
                SetBindingSpell(k, sp)
            elseif it then
                SetBindingItem(k, it)
            elseif mc then
                SetBindingMacro(k, mc)
            elseif cf then
                SetBindingClick(k, cf, cb ~= "" and cb or nil)
            else
                SetBinding(k, cmd)
            end
        end
    end

    local function ApplyBinds(e)
        if InCombatLockdown() then
            Print("戰鬥中不能修改按鍵。")
            return
        end
        -- 備份（已經有備份就保留最早那份）
        if not DB.bindBackup then DB.bindBackup = CurrentBindings() end
        LoadBindings(DEFAULT_BINDINGS or 0)
        ApplyList(e.binds or {})
        SaveBindings(GetCurrentBindingSet())
        Print(format("已套用 %s 的按鍵（%d 個改過的按鍵）。要恢復請按「還原套用前的按鍵」。",
            table.concat(e.chars or {}, "、"), #(e.binds or {})))
        Refresh()
    end

    local function RestoreBinds()
        if InCombatLockdown() then
            Print("戰鬥中不能修改按鍵。")
            return
        end
        local b = DB.bindBackup
        if not b then
            Print("沒有可以還原的按鍵（還沒套用過其他角色的按鍵）。")
            return
        end
        -- 先把目前的全部清掉，再放回備份（備份是當時「全部」的按鍵）
        for _, x in ipairs(CurrentBindings()) do SetBinding(x[1]) end
        ApplyList(b)
        SaveBindings(GetCurrentBindingSet())
        DB.bindBackup = nil
        Print(format("已還原 %d 個按鍵。", #b))
        Refresh()
    end

    local LOOK_KEYS = { "scale", "alpha", "showFn", "showNum", "showMouse", "dimEmpty", "hideLabels", "cdNumbers", "layer", "locked", "pos" }
    local function ApplyLook(e)
        local src = e.db
        if type(src) ~= "table" then
            Print("那個帳號沒有鍵盤快捷列的外觀設定（還沒用過鍵盤快捷列）。")
            return
        end
        for _, k in ipairs(LOOK_KEYS) do
            local v = src[k]
            if type(v) == "table" then
                local c = {}
                for kk, vv in pairs(v) do c[kk] = vv end
                v = c
            end
            if v ~= nil then DB[k] = v end
        end
        ApplyScale(DB.scale or 0.8)
        f:ClearAllPoints()
        if DB.pos then
            f:SetPoint(DB.pos[1], UIParent, DB.pos[2], DB.pos[3], DB.pos[4])
        else
            f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 160)
        end
        SetLocked(DB.locked)
        Layout()
        Refresh()
        if KeyBoardBar_SyncOptions then KeyBoardBar_SyncOptions() end
        Print("已套用外觀設定（大小、位置、顯示項目）。")
    end

    -- 設定頁：介面 > 插件 > 鍵盤快捷列 > 其他角色
    local p2 = CreateFrame("Frame", "KeyBoardBarOptionsShared", UIParent)
    p2.name = "其他角色"
    p2.parent = opt.name
    p2:Hide()

    local t = p2:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText("其他角色的設定")
    local d = p2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -6)
    d:SetWidth(580)
    d:SetJustifyH("LEFT")
    d:SetText("選一個角色，把它的按鍵或外觀套用過來（包含其他帳號）。\n" ..
        "|cff888888資料要先同步：關掉遊戲 → 執行遊戲資料夾裡的 SeqCastSync_Launch.bat（同步完會自動開遊戲）。|r")

    local ROWS = 16
    local rowBtns, entries, sel = {}, {}, nil
    local me = ""
    local empty = p2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", 24, -90)
    empty:SetText("|cffff8800還沒有資料。請關掉遊戲，執行遊戲資料夾裡的 SeqCastSync_Launch.bat。|r")

    local function UpdateRows()
        for i = 1, ROWS do
            local b = rowBtns[i]
            local e = entries[i]
            if e then
                local names = table.concat(e.chars or {}, "、")
                local mine = false
                for _, c in ipairs(e.chars or {}) do if c == me then mine = true end end
                b.text:SetText(names .. (mine and "　|cff66ccff（你）|r" or ""))
                b.right:SetText(format("|cff888888帳號 %s｜%s｜%d 個改過的按鍵｜%s|r", e.acc or "?", e.source or "",
                    #(e.binds or {}), e.synced or ""))
                if e == sel then b.sel:Show() else b.sel:Hide() end
                b:Show()
            else
                b:Hide()
            end
        end
        if #entries == 0 then empty:Show() else empty:Hide() end
    end

    for i = 1, ROWS do
        local b = CreateFrame("Button", nil, p2)
        b:SetWidth(580)
        b:SetHeight(18)
        b:SetPoint("TOPLEFT", 16, -80 - (i - 1) * 19)
        b.sel = b:CreateTexture(nil, "BACKGROUND")
        b.sel:SetAllPoints()
        b.sel:SetTexture(0.2, 0.5, 1, 0.3)
        b.sel:Hide()
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", 4, 0)
        b.text:SetWidth(270)
        b.text:SetJustifyH("LEFT")
        b.right = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        b.right:SetPoint("RIGHT", -4, 0)
        b.right:SetJustifyH("RIGHT")
        b:SetScript("OnClick", function()
            sel = entries[i]
            UpdateRows()
        end)
        rowBtns[i] = b
    end

    StaticPopupDialogs["KEYBOARDBAR_APPLY_BINDS"] = {
        text = "用「%s」的按鍵取代你目前的按鍵設定？\n\n會先恢復遊戲預設，再套用那個角色改過的按鍵。套用前會自動備份，可以還原。",
        button1 = YES,
        button2 = NO,
        OnAccept = function(self, data) ApplyBinds(data) end,
        timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
    }

    local function Btn(text, w, x, fn)
        local b = CreateFrame("Button", nil, p2, "UIPanelButtonTemplate")
        b:SetWidth(w)
        b:SetHeight(22)
        b:SetPoint("TOPLEFT", x, -80 - ROWS * 19 - 10)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        return b
    end
    local function NeedSel()
        if not sel then Print("請先在清單選一個角色。") end
        return sel
    end
    Btn("套用按鍵", 110, 16, function()
        local e = NeedSel()
        if not e then return end
        local dlg = StaticPopup_Show("KEYBOARDBAR_APPLY_BINDS", table.concat(e.chars or {}, "、"))
        if dlg then dlg.data = e end
    end)
    Btn("套用外觀設定", 120, 132, function()
        local e = NeedSel()
        if e then ApplyLook(e) end
    end)
    Btn("還原套用前的按鍵", 150, 258, RestoreBinds)

    p2:SetScript("OnShow", function()
        me = (UnitName("player") or "") .. " - " .. (GetRealmName() or "")
        wipe(entries)
        if type(KeyBoardBarShared) == "table" then
            for _, e in ipairs(KeyBoardBarShared) do entries[#entries + 1] = e end
        end
        table.sort(entries, function(a, b) return (a.acc or "") < (b.acc or "") end)
        while #entries > ROWS do table.remove(entries) end
        sel = nil
        UpdateRows()
    end)
    InterfaceOptions_AddCategory(p2)
end

------------------------------------------------------------
-- 小地圖按鈕（原版小地圖按鈕素材）
--   左鍵：顯示／隱藏鍵盤快捷列　右鍵：打開設定　拖曳：沿著小地圖移動
------------------------------------------------------------
do
    local mm = CreateFrame("Button", "KeyBoardBarMinimapButton", Minimap)
    mm:SetWidth(31)
    mm:SetHeight(31)
    mm:SetFrameStrata("MEDIUM")
    mm:SetFrameLevel(8)
    mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local border = mm:CreateTexture(nil, "OVERLAY")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    local bg = mm:CreateTexture(nil, "BACKGROUND")
    bg:SetWidth(20)
    bg:SetHeight(20)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = mm:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(17)
    icon:SetHeight(17)
    icon:SetTexture("Interface\\Icons\\INV_Gizmo_02")
    icon:SetPoint("TOPLEFT", 7, -6)
    mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mm:RegisterForDrag("LeftButton")
    mm:Hide()

    -- 半徑跟著小地圖大小（DragonUI 等插件的小地圖大小不一樣）
    local function UpdatePos()
        local a = math.rad(DB.minimapAngle or 160)
        local r = (Minimap:GetWidth() or 140) / 2 + 10
        mm:ClearAllPoints()
        mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end

    mm:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            DB.minimapAngle = math.deg(math.atan2(py / s - my, px / s - mx))
            UpdatePos()
        end)
    end)
    mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mm:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            KeyBoardBar_OpenOptions()
        else
            KeyBoardBar_Show(not DB.shown)
        end
    end)
    mm:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("鍵盤快捷列")
        GameTooltip:AddLine("左鍵：顯示／隱藏", 1, 1, 1)
        GameTooltip:AddLine("右鍵：設定", 1, 1, 1)
        GameTooltip:AddLine("拖曳：移動按鈕", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    mm:SetScript("OnLeave", function() GameTooltip:Hide() end)

    function KeyBoardBar_UpdateMinimap()
        if not DB then return end
        if DB.minimapHide then mm:Hide() else mm:Show() end
        UpdatePos()
    end

    -- 設定頁：顯示小地圖按鈕（放在「顯示鍵盤快捷列」右邊）
    local cb = CreateFrame("CheckButton", "KeyBoardBarOptMinimap", opt, "OptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 300, -70)
    KeyBoardBarOptMinimapText:SetText("顯示小地圖按鈕")
    cb:SetScript("OnClick", function(self)
        DB.minimapHide = not self:GetChecked()
        KeyBoardBar_UpdateMinimap()
    end)
    cb.sync = function() cb:SetChecked(not DB.minimapHide) end
    controls[#controls + 1] = cb

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent", function() KeyBoardBar_UpdateMinimap() end)
end

SLASH_KEYBOARDBAR1 = "/kb"
SLASH_KEYBOARDBAR2 = "/keybar"
SlashCmdList.KEYBOARDBAR = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local cmd, arg = msg:match("^(%S*)%s*(.*)$")
    if cmd == "" then
        KeyBoardBar_Show(not DB.shown)
    elseif cmd == "lock" then
        SetLocked(not DB.locked)
        Print(DB.locked and "已鎖定位置。" or "已解鎖，可以拖曳移動。")
    elseif cmd == "scale" then
        local s = tonumber(arg)
        if s and s >= 0.4 and s <= 2 then
            ApplyScale(s)
            Print("大小：" .. s)
        else
            Print("用法：/kb scale 0.8（0.4 ~ 2）")
        end
    elseif cmd == "reset" then
        DB.pos = nil
        ApplyScale(0.8)
        f:ClearAllPoints()
        f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 160)
        Print("已重設位置與大小。")
    elseif cmd == "config" or cmd == "opt" or cmd == "set" then
        KeyBoardBar_OpenOptions()
    else
        Print("/kb 顯示／隱藏　/kb lock 鎖定／解鎖　/kb scale 0.8 大小　/kb reset 重設位置　/kb config 設定")
    end
    KeyBoardBar_SyncOptions()
end