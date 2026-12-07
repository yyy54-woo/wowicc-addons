-- SeqCast 核心：GSE 風格的巨集序列（3.3.5a）
-- 每按一次 /click SeqCast_名稱，就執行序列中的下一個步驟。
-- 步驟本身是普通巨集文字，所以可以使用所有巨集條件 [combat] [harm] [mod:shift] [stance:1] ... 來偵測狀態。
local ADDON, ns = ...

local PREFIX = "SeqCast_"
ns.PREFIX = PREFIX

-- 訊息紀錄：SeqCast 印到聊天框的訊息也記一份（/sc msg 開視窗看）
ns.LogLines = {}
local function Print(msg)
    msg = tostring(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99SeqCast|r: " .. msg)
    local plain = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    table.insert(ns.LogLines, date("%H:%M:%S") .. " " .. plain)
    if #ns.LogLines > 400 then table.remove(ns.LogLines, 1) end
    if ns.LogFrame and ns.LogFrame:IsShown() then ns.LogFrame.Refresh() end
end
ns.Print = Print

local function trim(s)
    return (s:match("^%s*(.-)%s*$"))
end
ns.trim = trim

local DEFAULTS = {
    seqs = {},               -- 不再內建範例序列（用「範本」建立）
    alerts = {},             -- [技能名稱 或 "技能ID"] = { msg = "提示文字", sound = true }
    log = {},                -- 看過的怪物技能
    showTargetCasts = true,  -- 目標施法時顯示（可否打斷）
    showFocusCasts = true,   -- 專注目標施法時顯示
    interruptSound = false,  -- 目標/專注施放可打斷技能時播放音效
    resetOnCombatEnd = true, -- 脫離戰鬥後序列回到第 1 步
    locked = true,
    scale = 1,
    dbm = false,             -- DBM 聯動（可選）
    dbmSpecialOnly = true,   -- 只轉發 DBM 特別警告
    dbmSound = false,        -- DBM 自己會播音效，預設不重複
    dbmPrewarn = 0,          -- DBM 計時條結束前 N 秒預警（0 = 關）
    minimapAngle = 200,
    minimapHide = false,
    interruptSeq = "",       -- 打斷用的序列（可打斷提示會顯示它的按鍵）
    keyPanel = true,         -- 顯示浮動按鍵提示視窗
    primarySeq = "",         -- 主要序列（按鍵面板平常恆亮的那行）
    keyProfile = {},         -- 按鍵配置：[用途] = 按鍵，所有天賦共用
    dots = {},               -- [序列名稱] = { debuff = "活體爆彈", refresh = 秒 }：目標缺 DoT 時該行發亮
}

------------------------------------------------------------
-- 序列解析
-- 格式 A：每一行都是一個步驟
-- 格式 B：用 @pre / @step / @post 分段（@pre/@post 會加在每個步驟的前/後）
------------------------------------------------------------
-- 中文巨集指令（/施放、/連續施法、/隨機施法、/使用…）換成英文，序列預測、圖示、檢查才看得懂
--   遊戲本身兩種都能執行；對照表從遊戲的 SLASH_ 全域變數讀，不用自己翻
local SLASH_EN = { CAST = "cast", CASTSEQUENCE = "castsequence", CASTRANDOM = "castrandom", USE = "use",
    USERANDOM = "userandom", STOPMACRO = "stopmacro", STARTATTACK = "startattack", STOPATTACK = "stopattack",
    STOPCASTING = "stopcasting", TARGETENEMY = "targetenemy", TARGET = "target", FOCUS = "focus", CLICK = "click",
    CANCELAURA = "cancelaura", CANCELFORM = "cancelform", PETATTACK = "petattack", EQUIP = "equip" }
local slashMap
local function NormalizeSlash(text)
    if not slashMap then
        slashMap = {}
        for key, en in pairs(SLASH_EN) do
            for i = 1, 12 do
                local v = _G["SLASH_" .. key .. i]
                if type(v) == "string" then slashMap[v:lower()] = "/" .. en end
            end
        end
    end
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local lead, slash, rest = line:match("^(%s*)(/%S+)(.*)$")
        local en = slash and slashMap[slash:lower()]
        out[#out + 1] = en and (lead .. en .. rest) or line
    end
    return table.concat(out, "\n")
end
ns.NormalizeSlash = NormalizeSlash

function ns.ParseSequence(text)
    local seq = { steps = {} }
    text = NormalizeSlash(((text or ""):gsub("\r", "")))
    -- 一鍵巨集（像一般巨集一樣，每按一下整段一起執行）：
    --   有 #showtooltip，或用了 /castsequence、/castrandom，而且沒有用 @step 分段 → 整段算一個步驟
    if not (text:find("@step") or text:find("@pre") or text:find("@post") or text:find("@confirm") or text:find("@確認"))
        and (text:find("^%s*#show") or text:find("\n%s*#show") or text:find("/castsequence") or text:find("/castrandom")) then
        local lines = {}
        for line in (text .. "\n"):gmatch("(.-)\n") do
            line = trim(line)
            if line ~= "" and not line:find("^#") then lines[#lines + 1] = line end
        end
        if #lines > 0 then table.insert(seq.steps, table.concat(lines, "\n")) end
        seq.oneKey = true
        return seq
    end
    if text:find("@step") or text:find("@pre") or text:find("@post") or text:find("@confirm") or text:find("@確認") then
        local mode, buf = nil, {}
        local confirm = {}   -- [第幾步] = true：這一步要「放出才換」
        local preStep, preConfirm = {}, {}   -- @prestep：每步前面加、每按一下換下一個；@preconfirm：每步前面加、放出去才換
        local postStep, postConfirm = {}, {} -- @poststep／@postconfirm：同上，加在每步後面
        local lists = { prestep = preStep, preconfirm = preConfirm, poststep = postStep, postconfirm = postConfirm }
        local function flush()
            local body = trim(table.concat(buf, "\n"))
            if body ~= "" then
                if lists[mode] then
                    for l in (body .. "\n"):gmatch("(.-)\n") do
                        l = trim(l)
                        if l ~= "" then table.insert(lists[mode], l) end
                    end
                elseif mode == "pre" then
                    seq.pre = body
                elseif mode == "post" then
                    seq.post = body
                elseif mode == "step" or mode == "confirm" then
                    table.insert(seq.steps, body)
                    if mode == "confirm" then confirm[#seq.steps] = true end
                end
            end
            wipe(buf)
        end
        for line in (text .. "\n"):gmatch("(.-)\n") do
            local h = line:match("^%s*@(%S+)%s*$")
            -- @reset 條件：放出才換（@confirm 等）什麼時候回到第一個；例：@reset target/combat、@reset 10
            local rv = line:match("^%s*@reset%s+(%S+)%s*$") or line:match("^%s*@重置%s+(%S+)%s*$")
            if rv then
                rv = rv:gsub("換目標", "target"):gsub("脫戰", "combat"):gsub("脫離戰鬥", "combat")
                seq.reset = rv
            elseif h then
                flush()
                h = h:lower()
                if h == "確認" then h = "confirm" end
                if h == "前置輪流" then h = "prestep" end
                if h == "前置確認" then h = "preconfirm" end
                if h == "後置輪流" then h = "poststep" end
                if h == "後置確認" then h = "postconfirm" end
                if h == "pre" or h == "post" or h == "step" or h == "confirm" or lists[h] then
                    mode = h
                else
                    mode = nil
                end
            elseif mode then
                table.insert(buf, line)
            end
        end
        flush()
        -- 混合模式：連在一起的 @confirm 步驟合成一個 /castsequence（遊戲內建：技能真的放出去才換下一個）
        --   一般 @step：每按一下就換（放不出來也跳過）
        --   @confirm：輪到時放那一組裡「還沒放出去的那個」，沒放出去下一輪再補，不會被跳過
        if next(confirm) then
            -- 夾在兩段 @confirm 中間的一般步驟（只有一行 /cast，例如起手式中間的猛虎之怒）：
            --   也併進同一個 castsequence，整串照順序放（不然會在兩段之間每按一下輪流）
            local i0 = 1
            while i0 <= #seq.steps do
                if not confirm[i0] and confirm[i0 - 1] then
                    local j = i0
                    while j <= #seq.steps and not confirm[j] do j = j + 1 end
                    if confirm[j] then
                        local ok = true
                        for k = i0, j - 1 do
                            local s = trim(seq.steps[k])
                            if s:find("\n") or not s:lower():find("^/cast%s") then ok = false end
                        end
                        if ok then for k = i0, j - 1 do confirm[k] = true end end
                    end
                    i0 = j
                else
                    i0 = i0 + 1
                end
            end
            local out, i = {}, 1
            while i <= #seq.steps do
                if confirm[i] then
                    local spells, cond = {}, nil
                    while i <= #seq.steps and confirm[i] do
                        for line in (seq.steps[i] .. "\n"):gmatch("(.-)\n") do
                            local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
                            if cmd and (cmd:lower() == "cast" or cmd:lower() == "use") then
                                local clause = args:match("^([^;]*)") or ""
                                -- 全部的條件組都要留（[@mouseover,harm][harm]：只留第一組會變成沒指著敵人就不放）
                                local bs = {}
                                for b in clause:gmatch("%b[]") do bs[#bs + 1] = b end
                                local c = table.concat(bs)
                                local sp = trim((clause:gsub("%b[]", "")))
                                if sp ~= "" then
                                    spells[#spells + 1] = sp
                                    if not cond and c ~= "" then cond = c end
                                end
                                break
                            end
                        end
                        i = i + 1
                    end
                    if #spells > 0 then
                        out[#out + 1] = "/castsequence " .. (cond and (cond .. " ") or "") .. "reset=" .. (seq.reset or "combat") .. " " .. table.concat(spells, ", ")
                    end
                else
                    out[#out + 1] = seq.steps[i]
                    i = i + 1
                end
            end
            seq.steps = out
            seq.mixed = true
        end
        -- 一行巨集裡的第一個技能（給 @preconfirm 合成 castsequence 用）
        local function FirstSpell(line)
            local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
            if not (cmd and (cmd:lower() == "cast" or cmd:lower() == "use")) then return nil end
            local clause = args:match("^([^;]*)") or ""
            local bs = {}
            for b in clause:gmatch("%b[]") do bs[#bs + 1] = b end
            return trim((clause:gsub("%b[]", ""))), (#bs > 0 and table.concat(bs) or nil)
        end
        -- @preconfirm／@postconfirm：合成一行 /castsequence，放在每一步前面／後面（放出去才換下一個）
        local function ConfirmLine(list)
            local spells, cond = {}, nil
            for _, l in ipairs(list) do
                local sp, c = FirstSpell(l)
                if sp and sp ~= "" then
                    spells[#spells + 1] = sp
                    cond = cond or c
                end
            end
            if #spells == 0 then return nil end
            return "/castsequence " .. (cond and (cond .. " ") or "") .. "reset=" .. (seq.reset or "combat") .. " " .. table.concat(spells, ", ")
        end
        local csPre, csPost = ConfirmLine(preConfirm), ConfirmLine(postConfirm)
        if csPre then seq.pre = seq.pre and (csPre .. "\n" .. seq.pre) or csPre end
        if csPost then seq.post = seq.post and (seq.post .. "\n" .. csPost) or csPost end
        -- @prestep／@poststep：每一步前面／後面加「輪到的那一行」（每按一下換下一行，跟步驟一起輪）
        --   行數跟步驟數不一樣時，展開成最小公倍數，讓每種組合都會輪到（最多 60 步）
        if (#preStep > 0 or #postStep > 0) and #seq.steps > 0 then
            local function gcd(a, b) while b > 0 do a, b = b, a % b end return a end
            local function lcm(a, b) return a * b / gcd(a, b) end
            local S, Pn, Qn = #seq.steps, math.max(#preStep, 1), math.max(#postStep, 1)
            local n = math.min(60, lcm(lcm(S, Pn), Qn))
            local out, icon = {}, {}
            for k = 1, n do
                local main = seq.steps[(k - 1) % S + 1]
                local txt = main
                if #preStep > 0 then txt = preStep[(k - 1) % Pn + 1] .. "\n" .. txt end
                if #postStep > 0 then txt = txt .. "\n" .. postStep[(k - 1) % Qn + 1] end
                out[k] = txt
                icon[k] = main
            end
            seq.steps = out
            seq.iconText = icon
        end
    else
        for line in (text .. "\n"):gmatch("(.-)\n") do
            line = trim(line)
            if line ~= "" then table.insert(seq.steps, line) end
        end
    end
    return seq
end

------------------------------------------------------------
-- 安全按鈕：在受限環境中（戰鬥中也可運作）切換到下一步
------------------------------------------------------------
local header = CreateFrame("Frame", "SeqCastHeader", UIParent, "SecureHandlerBaseTemplate")

-- 修飾鍵：用 SHIFT-V 這種組合鍵觸發時，遊戲會把 Shift「用掉」，巨集裡的 [mod:shift] 會判斷成沒按。
-- 所以組合鍵各自用不同的「按鈕名稱」觸發（ShiftKey／CtrlKey／AltKey），
-- 並事先替每一步準備好「按住 Shift／Ctrl／Alt 時」的版本（把修飾鍵條件先算好）。
local SNIPPET = [[
    local n = self:GetAttribute("numsteps") or 0
    if n == 0 then return false end
    local step = self:GetAttribute("step") or 1
    if step > n then step = 1 end
    local v = (button == "ShiftKey" and "S") or (button == "CtrlKey" and "C") or (button == "AltKey" and "A") or ""
    local text = self:GetAttribute("seqmacro" .. v .. step) or self:GetAttribute("seqmacro" .. step)
    local pre = self:GetAttribute("pretext" .. v) or self:GetAttribute("pretext")
    local post = self:GetAttribute("posttext" .. v) or self:GetAttribute("posttext")
    if pre then text = pre .. "\n" .. text end
    if post then text = text .. "\n" .. post end
    self:SetAttribute("macrotext", text)
    self:SetAttribute("*macrotext*", text)
    self:SetAttribute("step", step % n + 1)
]]

-- 把巨集裡的修飾鍵條件先算好：mod＝"shift"／"ctrl"／"alt"（表示按住這個鍵）
--   成立的修飾鍵條件拿掉；不成立的整組換成不可能成立的 [help,harm]
local MODVARIANTS = { { "S", "shift" }, { "C", "ctrl" }, { "A", "alt" } }
function ns.FixMods(text, mod)
    if not text or not text:find("mod", 1, true) then return text end
    return (text:gsub("%[([^%]]*)%]", function(inner)
        local toks, ok = {}, true
        for tok in (inner .. ","):gmatch("([^,]*),") do
            local t = trim(tok)
            local lt = t:lower()
            local neg, kind, arg = lt:match("^(n?o?)(mod%a*):?(.*)$")
            if kind == "mod" or kind == "modifier" then
                local has = false
                if arg == "" then
                    has = true -- [mod]：按住任何修飾鍵
                else
                    for m in (arg .. "/"):gmatch("([^/]*)/") do
                        if m == mod or m == "l" .. mod or m == "r" .. mod then has = true end
                    end
                end
                if neg == "no" then has = not has end
                if not has then ok = false end
            elseif t ~= "" then
                toks[#toks + 1] = t
            end
        end
        if not ok then return "[help,harm]" end
        return "[" .. table.concat(toks, ",") .. "]"
    end))
end

local pending = {}

function ns.ValidName(name)
    return name and #name <= 24 and name:match("^[%a_][%w_]*$") ~= nil
end

-- 「放出才換」模式：把每一步的技能合成一行 /castsequence
--   遊戲內建的 castsequence 只有在技能真的施放成功時才換下一個；換目標或脫離戰鬥時從頭開始
--   需要修飾鍵（Shift/Alt/Ctrl）的子句會保留成另外一行
function ns.ToCastSequence(seq)
    local spells, cond, modParts = {}, nil, {}
    for i, s in ipairs(seq.steps) do
        for line in (s .. "\n"):gmatch("(.-)\n") do
            local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
            if cmd and cmd:lower() == "cast" then
                for clause in (args .. ";"):gmatch("([^;]*);") do
                    local brackets = {}
                    for b in clause:gmatch("%b[]") do brackets[#brackets + 1] = b end
                    local c = table.concat(brackets)
                    local sp = trim((clause:gsub("%b[]", "")))
                    if sp ~= "" then
                        if c:find("mod:") then
                            if i == 1 then modParts[#modParts + 1] = c .. " " .. sp end
                        else
                            spells[#spells + 1] = sp
                            cond = cond or c
                        end
                    end
                end
            end
        end
    end
    if #spells < 2 then return seq end
    local steps = {}
    local c = cond or ""
    if #modParts > 0 then
        -- 有修飾鍵用法：先處理修飾鍵，沒按修飾鍵才走 castsequence
        steps[1] = "/cast " .. table.concat(modParts, "; ") .. "\n/castsequence " ..
            (c ~= "" and c:gsub("^%[", "[nomod,") or "[nomod]") .. " reset=target/combat " .. table.concat(spells, ", ")
    else
        steps[1] = "/castsequence " .. (c ~= "" and (c .. " ") or "") .. "reset=target/combat " .. table.concat(spells, ", ")
    end
    return { pre = seq.pre, post = seq.post, steps = steps }
end

------------------------------------------------------------
-- 「上次施放的目標」（[@last]）：大地之盾、聖光信標這類放在固定隊友身上的技能
--   做法同 TotemTimers：從戰鬥紀錄記下你施放成功的對象名字，
--   再把巨集裡的 @last 換成那個人在隊伍中的單位（例如 party2、raid7）。
--   戰鬥中不能改按鈕，所以換人後會在脫離戰鬥時更新；隊伍變動時也會重新對應。
------------------------------------------------------------
function ns.UnitByName(name)
    if not name then return end
    if UnitName("player") == name then return "player" end
    local n = GetNumRaidMembers()
    if n > 0 then
        for i = 1, n do
            if UnitName("raid" .. i) == name then return "raid" .. i end
        end
    else
        for i = 1, 4 do
            if UnitExists("party" .. i) and UnitName("party" .. i) == name then return "party" .. i end
        end
    end
end

function ns.UsesLast(d)
    return d and d.text and d.text:find("@last", 1, true) ~= nil
end

-- 把 [@last,...] 換成記住的隊友；沒有記住或不在隊伍裡就拿掉這組條件
function ns.ResolveLast(d, text)
    if not text or not text:find("@last", 1, true) then return text end
    local unit = ns.UnitByName(d and d.lastTarget)
    return (text:gsub("%[@last([^%]]*)%]", function(rest)
        if unit then return "[@" .. unit .. rest .. "]" end
        return ""
    end))
end

-- 戰鬥紀錄：你施放成功時呼叫（Alerts.lua）
-- 右鍵點（面板大圖示／小圖示／序列按鈕）＝這一次對目前目標放、不記住：點下去時記下時間，之後 1.5 秒內施放成功的不記
function ns.MarkNoRecord() ns.noRecordT = GetTime() end
function ns.OnPlayerCast(spell, dstName)
    if not spell or not dstName or not SeqCastDB then return end
    if ns.noRecordT and GetTime() - ns.noRecordT < 1.5 then
        ns.noRecordT = nil
        return
    end
    local changed = false
    for name, d in pairs(SeqCastDB.seqs) do
        if ns.UsesLast(d) and d.text:find(spell, 1, true) then
            d.trackSpell = spell
            if d.lastTarget ~= dstName then
                d.lastTarget = dstName
                changed = true
                Print(format("記住「%s」的目標：|cff00ff00%s|r%s", ns.SequenceLabel(name), dstName,
                    InCombatLockdown() and "（脫離戰鬥後按鍵才會改成這個人）" or ""))
                ns.ApplySequence(name) -- 戰鬥中會自動延到脫離戰鬥
            end
        end
    end
    ns.RefreshKeys()
end

-- 隊伍成員變動：重新對應「上次的目標」在隊伍中的位置
function ns.ReapplyLast()
    for name, d in pairs(SeqCastDB.seqs) do
        if ns.UsesLast(d) and d.lastTarget then ns.ApplySequence(name) end
    end
end

function ns.ApplySequence(name)
    if InCombatLockdown() then
        pending[name] = true
        Print("戰鬥中無法修改按鈕，脫離戰鬥後會自動套用：" .. name)
        return false
    end
    pending[name] = nil
    local data = SeqCastDB.seqs[name]
    local b = _G[PREFIX .. name]
    if not b then
        if not data then return true, 0 end
        b = CreateFrame("Button", PREFIX .. name, UIParent, "SecureActionButtonTemplate")
        b:SetAttribute("type", "macro")
        b:SetAttribute("*type*", "macro") -- 用 ShiftKey 這類按鈕名稱觸發時也找得到
        -- 按下按鍵的瞬間就觸發（不是放開時）：Shift／Alt／Ctrl 一定還按著，[mod:shift] 才判斷得準，也反應比較快
        b:RegisterForClicks("AnyDown")
        SecureHandlerWrapScript(b, "OnClick", header, SNIPPET)
        b.seqName = name
        b:HookScript("OnClick", function(_, button) if button == "RightButton" then ns.MarkNoRecord() end end)
        b:HookScript("OnClick", function(self, button)
            if not SeqCastDB.debug then return end
            Print("[debug] 觸發方式：" .. tostring(button) ..
                ((button == "ShiftKey" or button == "CtrlKey" or button == "AltKey") and "（組合鍵，使用預先算好的版本）" or ""))
            local n = self:GetAttribute("numsteps") or 0
            local nextStep = self:GetAttribute("step") or 1
            local ran = (nextStep - 2) % math.max(n, 1) + 1
            local raw = self:GetAttribute("macrotext") or ""
            local text = (raw ~= "" and raw or "（空）"):gsub("\n", " | ")
            Print(format("[debug] %s 執行第 %d/%d 步：%s", self.seqName, ran, n, text))
            -- 按下去那一刻的修飾鍵狀態，以及每一行 /cast 判斷出來要放什麼
            Print(format("[debug]   按住：Shift=%s Ctrl=%s Alt=%s",
                IsShiftKeyDown() and "是" or "否", IsControlKeyDown() and "是" or "否", IsAltKeyDown() and "是" or "否"))
            for line in (raw .. "\n"):gmatch("(.-)\n") do
                local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
                if cmd and (cmd:lower() == "cast" or cmd:lower() == "use" or cmd:lower() == "castsequence") then
                    local action = SecureCmdOptionParse(args)
                    Print("[debug]   " .. line .. "  →  " .. (action and action ~= "" and ("|cff00ff00" .. action .. "|r") or "|cff888888（條件不符，不放）|r"))
                    -- castsequence：遊戲記的「下一個要放第幾個」（按完之後的位置）
                    if cmd:lower() == "castsequence" and action and action ~= "" and QueryCastSequence then
                        local ok, idx, _, sp = pcall(QueryCastSequence, action)
                        if ok then Print(format("[debug]     序列位置：下一個是第 %s 個（%s）", tostring(idx), tostring(sp))) end
                    end
                end
            end
        end)
    end
    -- 注意：不能用 "macro1" 這類名稱，安全按鈕模板左鍵時會把 "macro1" 當成巨集名稱執行
    local old = b:GetAttribute("numsteps") or 0
    for i = 1, old do
        b:SetAttribute("seqmacro" .. i, nil)
        b:SetAttribute("macro" .. i, nil)
        for _, mv in ipairs(MODVARIANTS) do b:SetAttribute("seqmacro" .. mv[1] .. i, nil) end
    end
    local seq = data and ns.ParseSequence(ns.ExpandWeapons(ns.ResolveLast(data, data.text))) or { steps = {} }
    if data and data.mode == "seq" then seq = ns.ToCastSequence(seq) end
    -- 讀條提前按：每一步前面加 /stopcasting。在施法條紅色區域（伺服器其實已經放完、畫面還沒讀完）按下去，
    --   下一個技能馬上送出，不用等畫面讀完；太早按會打斷正在讀的技能，所以預設關
    if data and #seq.steps > 0 and SeqCastDB.earlySend then
        seq.pre = "/stopcasting" .. (seq.pre and ("\n" .. seq.pre) or "")
    end
    for i, s in ipairs(seq.steps) do
        b:SetAttribute("seqmacro" .. i, s)
        -- 組合鍵版本：只有用到修飾鍵條件時才需要（沒用到就沿用一般版本）
        for _, mv in ipairs(MODVARIANTS) do
            local fixed = ns.FixMods(s, mv[2])
            b:SetAttribute("seqmacro" .. mv[1] .. i, fixed ~= s and fixed or nil)
        end
    end
    b:SetAttribute("numsteps", #seq.steps)
    b:SetAttribute("pretext", seq.pre)
    b:SetAttribute("posttext", seq.post)
    for _, mv in ipairs(MODVARIANTS) do
        local fp, fo = ns.FixMods(seq.pre, mv[2]), ns.FixMods(seq.post, mv[2])
        b:SetAttribute("pretext" .. mv[1], fp ~= seq.pre and fp or nil)
        b:SetAttribute("posttext" .. mv[1], fo ~= seq.post and fo or nil)
    end
    b:SetAttribute("step", 1)
    b:SetAttribute("macrotext", nil)
    return true, #seq.steps
end

------------------------------------------------------------
-- 職業分組：每個序列有 class（例如 "MAGE"），nil＝通用
-- 按鍵面板只顯示目前職業的序列；主序列、打斷序列也依職業分開記
------------------------------------------------------------
function ns.MyClass()
    local _, c = UnitClass("player")
    return c
end

function ns.ClassLabel(class)
    if not class or class == "" then return "通用" end
    local names = LOCALIZED_CLASS_NAMES_MALE or {}
    return names[class] or class
end

function ns.SeqForMyClass(name)
    local d = SeqCastDB.seqs[name]
    return d and (not d.class or d.class == ns.MyClass())
end

-- 目前天賦：啟用中的天賦組裡投點最多的天賦樹（1～3）；天賦資料還沒載入時回傳 nil
-- 換地圖（讀取畫面）時遊戲會暫時讀不到天賦；這時沿用上次讀到的，避免天賦專用的按鍵被拿掉
local cachedSpec
function ns.CurrentSpec()
    local group = GetActiveTalentGroup and GetActiveTalentGroup() or 1
    local best, bestPts = nil, 0
    for i = 1, (GetNumTalentTabs() or 0) do
        local _, _, pts = GetTalentTabInfo(i, false, false, group)
        if pts and pts > bestPts then best, bestPts = i, pts end
    end
    if best then cachedSpec = best end
    return best or cachedSpec
end

-- 天賦樹名稱（自己職業用遊戲內名稱，其他職業顯示「天賦 N」）
function ns.SpecLabel(class, spec)
    if not spec then return "所有天賦" end
    if class == ns.MyClass() then
        local name = GetTalentTabInfo(spec)
        if name then return name end
    end
    return "天賦 " .. spec
end

-- 序列在目前角色、目前天賦是否啟用（職業對、且天賦對或不限天賦）
function ns.SeqIsActive(name)
    local d = SeqCastDB.seqs[name]
    if not d then return false end
    if d.class and d.class ~= ns.MyClass() then return false end
    if d.spec then
        local cur = ns.CurrentSpec()
        return cur ~= nil and d.spec == cur
    end
    return true
end

-- 分組鍵：「職業:天賦」，例如 "MAGE:2"；通用＝":0"
function ns.GroupKey(d)
    return (d.class or "") .. ":" .. (d.spec or 0)
end

function ns.GroupLabel(key)
    local class, spec = key:match("^(.-):(%d+)$")
    spec = tonumber(spec)
    if not class or class == "" then return "通用（所有職業）" end
    return ns.ClassLabel(class) .. "－" .. ns.SpecLabel(class, spec ~= 0 and spec or nil)
end

-- 主序列依「職業:天賦」分開記（沒有天賦專用的就用職業的）
function ns.GetPrimarySeq()
    local by = SeqCastDB.primaryByClass or {}
    local cls, spec = ns.MyClass(), ns.CurrentSpec()
    for _, k in ipairs({ cls .. ":" .. (spec or 0), cls }) do
        local p = by[k]
        if p and SeqCastDB.seqs[p] and ns.SeqIsActive(p) then return p end
    end
    local p = SeqCastDB.primarySeq
    if p and p ~= "" and ns.SeqIsActive(p) then return p end
end

function ns.SetPrimarySeq(name, class, spec)
    SeqCastDB.primaryByClass = SeqCastDB.primaryByClass or {}
    local d = SeqCastDB.seqs[name]
    class = class or (d and d.class) or ns.MyClass()
    if spec == nil then spec = (d and d.spec) or ns.CurrentSpec() end
    SeqCastDB.primaryByClass[class .. ":" .. (spec or 0)] = name
end

-- 換技能的方式："rot"＝每按一下換（預設）；"seq"＝放出才換（castsequence）
function ns.SetSequenceMode(name, mode)
    local d = SeqCastDB.seqs[name]
    if not d then return end
    d.mode = (mode == "seq") and "seq" or nil
    ns.ApplySequence(name)
    ns.RefreshKeys()
end

function ns.SetSequenceSpec(name, spec)
    local d = SeqCastDB.seqs[name]
    if d then
        d.spec = spec
        ns.ApplyActiveBindings()
        ns.RefreshKeys()
    end
end

function ns.GetInterruptSeq()
    local by = SeqCastDB.interruptByClass or {}
    local s = by[ns.MyClass()]
    if s and s ~= "" then return s end
    s = SeqCastDB.interruptSeq
    if s and s ~= "" and ns.SeqForMyClass(s) then return s end
end

function ns.SetInterruptSeq(name, class)
    SeqCastDB.interruptByClass = SeqCastDB.interruptByClass or {}
    SeqCastDB.interruptByClass[class or ns.MyClass()] = name
end

function ns.SetSequenceClass(name, class)
    local d = SeqCastDB.seqs[name]
    if d then
        d.class = (class ~= "" and class) or nil
        if not d.class then d.spec = nil end
        ns.ApplyActiveBindings()
        ns.RefreshKeys()
    end
end

-- spec：nil＝沿用舊值（新序列預設目前天賦）；false＝所有天賦；1～3＝指定天賦
function ns.SaveSequence(name, text, class, spec)
    local old = SeqCastDB.seqs[name]
    local cls = class or (old and old.class)
    if not old and not class then cls = ns.MyClass() end
    local sp
    if spec == false then
        sp = nil
    elseif spec then
        sp = spec
    elseif old then
        sp = old.spec
    else
        sp = ns.CurrentSpec()
    end
    SeqCastDB.seqs[name] = { text = text, key = old and old.key, class = cls, spec = sp,
        label = old and old.label, role = old and old.role, mode = old and old.mode,
        classChecked = true, specChecked = true, roleChecked = true }
    local ok, n = ns.ApplySequence(name)
    ns.RefreshKeys()
    return ok, n
end

------------------------------------------------------------
-- 用途與按鍵配置：每個序列有一個用途（role），按鍵配置記「用途 → 按鍵」
-- 所有天賦、所有職業共用同一套配置，換天賦不用重綁
------------------------------------------------------------
ns.ROLES = {
    { key = "main", label = "主輸出（一直連按）" },
    { key = "dot1", label = "DoT／debuff 1" },
    { key = "dot2", label = "DoT／debuff 2" },
    { key = "proc1", label = "觸發 1" },
    { key = "proc2", label = "觸發 2" },
    { key = "burst", label = "爆發" },
    { key = "burst2", label = "爆發 2" },
    { key = "mana1", label = "回魔 1" },
    { key = "mana2", label = "回魔 2" },
    { key = "interrupt", label = "打斷" },
    { key = "aoe", label = "範圍" },
    { key = "aoe2", label = "範圍 2" },
    { key = "extra1", label = "其他 1" },
    { key = "extra2", label = "其他 2" },
    { key = "extra3", label = "其他 3" },
}

function ns.RoleLabel(role)
    for _, r in ipairs(ns.ROLES) do
        if r.key == role then return r.label end
    end
    return "未指定"
end

function ns.SetSequenceRole(name, role)
    local d = SeqCastDB.seqs[name]
    if not d then return end
    d.role = (role ~= "" and role) or nil
    if d.role == "interrupt" then ns.EnsureInterruptRules() end
    -- 配置裡這個用途已經有按鍵、而序列還沒按鍵 → 直接套用
    local k = d.role and SeqCastDB.keyProfile[d.role]
    if k and not d.key then
        d.key = k
        ns.ApplyActiveBindings()
    end
    ns.RefreshKeys()
end

-- 各職業的打斷技能（技能 ID）：「技能可用」填這一串＝學會的任何一個冷卻好了就算
--   戰士 拳擊、盾擊；盜賊 腳踢；法師 法術反制；薩滿 風切；DK 心靈冰凍、絞殺；牧師 沉默；
--   獵人 沉默射擊；術士 法術封鎖（地獄獵犬）；德魯伊 野性衝鋒－熊、重擊；聖騎士 制裁之錘；血精靈 奧流之術
ns.ALL_KICKS = { 6552, 72, 1766, 2139, 57994, 47528, 47476, 15487, 34490, 19647, 16979, 5211, 853, 28730 }
function ns.AllKicks()
    local t = {}
    for i, v in ipairs(ns.ALL_KICKS) do t[i] = v end
    return t
end

-- 打斷鍵預設亮燈條件：目標／專注正在施放可以打斷的法術，而且打斷技能冷卻好了
-- 只補「還沒有亮燈條件」的打斷序列，不會蓋掉自己改過的
function ns.EnsureInterruptRules()
    SeqCastDB.dots = SeqCastDB.dots or {}
    for name, d in pairs(SeqCastDB.seqs) do
        if d.role == "interrupt" and not SeqCastDB.dots[name] then
            SeqCastDB.dots[name] = { all = true, interrupt = true, ready = ns.AllKicks() }
        end
    end
end

-- 預設觸發提示（Templates.lua 的 ns.DEFAULT_PROCS）：只補自己職業的
--   規則鍵＝buff 編號；對應序列＝那個技能的單一技能範本（例如 War_1464 猛擊）
--   已經有的規則：沒有對應序列、或對應的序列不存在了 → 改成預設的；有自己指定的就不動
--   刪掉的預設規則不會再補回來（procDefSeen 記著補過哪些）
function ns.EnsureDefaultProcs()
    local my = ns.MyClass()
    if not (my and ns.DEFAULT_PROCS) then return end
    SeqCastDB.alerts = SeqCastDB.alerts or {}
    SeqCastDB.procDefSeen = SeqCastDB.procDefSeen or {}
    local seen = SeqCastDB.procDefSeen
    for _, p in ipairs(ns.DEFAULT_PROCS) do
        if p[1] == my then
            local msg = GetSpellInfo(p[4])
            for _, id in ipairs(p[3]) do
                local k = tostring(id)
                if msg and GetSpellInfo(id) then
                    local ex = SeqCastDB.alerts[k]
                    if not ex then
                        if not seen[k] then
                            SeqCastDB.alerts[k] = { msg = msg, seq = p.seq, sound = true, minStacks = p[5], def = true }
                        end
                    elseif not ex.seq or not SeqCastDB.seqs[ex.seq] then
                        ex.seq, ex.def = p.seq, true
                        if not ex.minStacks then ex.minStacks = p[5] end
                        if not ex.msg or ex.msg == "" or ex.msg == "注意！" then ex.msg = msg end
                    end
                    seen[k] = true
                end
            end
        end
    end
end

-- 所有職業的打斷序列（用途＝打斷、或設成某職業的打斷序列）都套用：
--   目標／專注施放可打斷的法術 ＋ 任一打斷技能冷卻好了；其他已經勾的條件保留
function ns.ApplyKickRuleAll()
    SeqCastDB.dots = SeqCastDB.dots or {}
    local names = {}
    for name, d in pairs(SeqCastDB.seqs) do
        if d.role == "interrupt" then names[name] = true end
    end
    for _, n in pairs(SeqCastDB.interruptByClass or {}) do
        if SeqCastDB.seqs[n] then names[n] = true end
    end
    if SeqCastDB.interruptSeq and SeqCastDB.seqs[SeqCastDB.interruptSeq] then names[SeqCastDB.interruptSeq] = true end
    local count = 0
    for name in pairs(names) do
        local r = SeqCastDB.dots[name] or {}
        r.all = true
        r.interrupt = true
        r.ready = ns.AllKicks()
        SeqCastDB.dots[name] = r
        count = count + 1
    end
    ns.RefreshKeys()
    return count
end

-- 依按鍵配置更新有用途的序列
--   old[用途]＝這個用途原本的按鍵：用舊鍵的、或還沒按鍵的序列換成新鍵
--   同一個天賦裡同用途有好幾個（例如颶風、星殞術都是範圍）：只給一個，其他自己設的按鍵不動
--   沒給 old（例如全部重新套用）：還沒按鍵的才補
function ns.ApplyKeyProfile(old)
    if InCombatLockdown() then
        Print("戰鬥中無法套用按鍵配置。")
        return
    end
    old = old or {}
    local names = {}
    for name in pairs(SeqCastDB.seqs) do names[#names + 1] = name end
    table.sort(names)
    local function Taken(d, k)
        for _, d3 in pairs(SeqCastDB.seqs) do
            if d3 ~= d and d3.key == k and (d3.class or "") == (d.class or "")
                and (not d3.spec or not d.spec or d3.spec == d.spec) then return true end
        end
        return false
    end
    local n = 0
    for _, name in ipairs(names) do
        local d = SeqCastDB.seqs[name]
        if d.role then
            local want = SeqCastDB.keyProfile[d.role]
            local o = old[d.role]
            if d.key ~= want and ((o and d.key == o) or not d.key) then
                if not want then
                    d.key = nil
                    n = n + 1
                elseif not Taken(d, want) then
                    d.key = want
                    n = n + 1
                elseif o and d.key == o then
                    d.key = nil   -- 舊鍵不再屬於這個用途，新鍵這個天賦已經有別的序列用了
                    n = n + 1
                end
            end
        end
    end
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
    Print(format("已依按鍵配置更新 %d 個序列（所有天賦）。", n))
end

-- 通知按鍵提示視窗更新
function ns.RefreshKeys()
    if ns.Keys and ns.Keys.Refresh then ns.Keys.Refresh() end
end

-- 序列綁定的按鍵文字（未綁定回傳 nil）
function ns.SeqKeyText(name)
    local d = name and SeqCastDB.seqs[name]
    return d and d.key and ns.KeyText(d.key) or nil
end

------------------------------------------------------------
-- 按鍵綁定（使用「覆蓋綁定」Override Binding）
--   * 每次登入、切換天賦時由 SeqCast 自己套用，優先於一般按鍵設定
--   * 不會寫進遊戲的按鍵設定，所以不會被其他插件（例如 ElvUI）登入時蓋掉
--   * 解除後，那顆鍵原本的功能會自動恢復
-- 用到修飾鍵條件的序列，同時綁 Shift/Ctrl/Alt 組合
------------------------------------------------------------
local MODS = { "", "SHIFT-", "CTRL-", "ALT-" }
local MOD_BUTTONS = { "LeftButton", "ShiftKey", "CtrlKey", "AltKey" }
-- 綁定擁有者是「安全狀態框架」：進入載具／附身時（戰鬥中也可以）序列按鍵全部讓出來，
-- 改把 1～6（和遊戲原本的快捷列 1～6 按鍵）綁到載具技能；離開載具再恢復序列按鍵。
local bindOwner = CreateFrame("Frame", "SeqCastBindOwner", UIParent, "SecureHandlerStateTemplate")
local BIND_SNIPPET = [[
    self:ClearBindings()
    local st = self:GetAttribute("state-seqvehicle")
    if st == "vehicle" or st == "possess" then
        -- 載具用載具列按鈕；附身（心控、龍）用遊戲的附身動作條 BonusActionButton
        --   （不用主快捷列 ActionButton：裝了 ElvUI 這類動作條插件時它不會換頁，按下去還是自己的技能）
        local prefix = (st == "vehicle") and "VehicleMenuBarActionButton" or "BonusActionButton"
        for i = 1, self:GetAttribute("vcount") or 0 do
            self:SetBindingClick(true, self:GetAttribute("vkey" .. i), prefix .. self:GetAttribute("vslot" .. i))
        end
    else
        for i = 1, self:GetAttribute("bcount") or 0 do
            self:SetBindingClick(true, self:GetAttribute("bkey" .. i), self:GetAttribute("bbtn" .. i), self:GetAttribute("bmouse" .. i))
        end
    end
]]
bindOwner:SetAttribute("_onstate-seqvehicle", BIND_SNIPPET)
RegisterStateDriver(bindOwner, "seqvehicle", "[vehicleui] vehicle; [bonusbar:5] possess; none")

function ns.KeyText(key)
    return key and (GetBindingText(key, "KEY_") or key) or nil
end

-- 只清掉記錄（實際的覆蓋綁定由 ApplyActiveBindings 統一重建）
function ns.UnbindSequenceKey(name)
    local data = SeqCastDB.seqs[name]
    if data then data.key = nil end
end

local function NeedMods(d)
    return (d.text or ""):find("mod") ~= nil
end

function ns.BindSequenceKey(name, key)
    if InCombatLockdown() then
        Print("戰鬥中無法綁定按鍵。")
        return
    end
    local data = SeqCastDB.seqs[name]
    if not data then
        Print("找不到序列：" .. tostring(name))
        return
    end
    local label = ns.SequenceLabel(name)
    local oldKey = data.key
    data.key = nil
    if key then
        if ns.SeqIsActive(name) then
            -- 目前天賦裡已經用這顆鍵的其他序列，讓出按鍵
            for other, od in pairs(SeqCastDB.seqs) do
                if other ~= name and od.key == key and ns.SeqIsActive(other) then
                    od.key = nil
                    Print("「" .. ns.SequenceLabel(other) .. "」原本也用 " .. ns.KeyText(key) .. "，已解除。")
                end
            end
            local old = GetBindingAction(key)
            data.key = key
            Print(format("已把「%s」綁定到 %s%s。", label, ns.KeyText(key), NeedMods(data) and "（含 Shift/Ctrl/Alt 組合）" or ""))
            if old and old ~= "" and not old:find(PREFIX, 1, true) then
                Print("（暫時蓋過原本的「" .. (_G["BINDING_NAME_" .. old] or old) .. "」，解除綁定後會恢復）")
            end
        else
            -- 不是目前天賦的序列：先記下，切換到那個天賦時才生效
            data.key = key
            Print(format("「%s」記住按鍵 %s，切換到「%s」天賦時才會生效。", label, ns.KeyText(key),
                ns.SpecLabel(data.class, data.spec)))
        end
    else
        Print("已解除「" .. label .. "」的按鍵綁定。")
    end
    ns.SyncRoleKey(name, key, oldKey)
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
end

-- 有用途的序列綁定按鍵時，同步到按鍵配置與「同用途」的其他序列（其他天賦）
--   同一個天賦裡同用途的其他序列（例如颶風、星殞術都是範圍）不動：各自可以有自己的按鍵
--   （跟這顆鍵相同的，BindSequenceKey 已經處理過）
--   其他天賦：原本跟這個序列用同一顆舊鍵的跟著換；還沒有按鍵的，那個天賦裡這顆鍵沒人用才補上
function ns.SyncRoleKey(name, key, oldKey)
    local d = SeqCastDB.seqs[name]
    if not d or not d.role then return end
    SeqCastDB.keyProfile[d.role] = key
    local function Taken(od2, k)
        for n3, d3 in pairs(SeqCastDB.seqs) do
            if d3 ~= od2 and d3.key == k and (d3.class or "") == (od2.class or "")
                and (not d3.spec or not od2.spec or d3.spec == od2.spec) then return true end
        end
        return false
    end
    local synced = 0
    for other, od in pairs(SeqCastDB.seqs) do
        if other ~= name and od.role == d.role and od.key ~= key and not ns.SeqIsActive(other) then
            if (oldKey and od.key == oldKey and not (key and Taken(od, key))) or (not od.key and key and not Taken(od, key)) then
                od.key = key
                synced = synced + 1
            end
        end
    end
    if synced > 0 and key then
        Print(format("已同步到其他天賦的「%s」（%d 個序列），按鍵配置也一併更新。", ns.RoleLabel(d.role), synced))
    end
end

-- 重建所有覆蓋綁定：登入、切換天賦、改按鍵時呼叫（戰鬥中延後到脫離戰鬥）
local pendingBind = false
local lastSpec
function ns.ApplyActiveBindings()
    if InCombatLockdown() then
        pendingBind = true
        return
    end
    pendingBind = false
    ClearOverrideBindings(bindOwner)
    local bcount = 0
    -- 清掉舊版寫進一般按鍵設定的 SeqCast 綁定（只會在升級後第一次真的有東西要清）
    local cleaned = false
    for name, d in pairs(SeqCastDB.seqs) do
        if d.key then
            local action = "CLICK " .. PREFIX .. name .. ":LeftButton"
            for _, m in ipairs(MODS) do
                if GetBindingAction(m .. d.key) == action then
                    SetBinding(m .. d.key)
                    cleaned = true
                end
            end
        end
    end
    if cleaned then SaveBindings(GetCurrentBindingSet()) end

    local spec = ns.CurrentSpec()
    local count = 0
    for name, d in pairs(SeqCastDB.seqs) do
        -- 天賦資料還沒載入時，先只綁「不限天賦」的序列
        if d.key and ns.SeqIsActive(name) and (spec or not d.spec) then
            count = count + 1
            for i, m in ipairs(MODS) do
                if i == 1 or NeedMods(d) then
                    -- 組合鍵用不同的按鈕名稱觸發，序列才知道按了哪個修飾鍵（遊戲會把組合鍵的 Shift「用掉」）
                    bcount = bcount + 1
                    bindOwner:SetAttribute("bkey" .. bcount, m .. d.key)
                    bindOwner:SetAttribute("bbtn" .. bcount, PREFIX .. name)
                    bindOwner:SetAttribute("bmouse" .. bcount, MOD_BUTTONS[i])
                end
            end
        end
    end
    bindOwner:SetAttribute("bcount", bcount)
    -- 載具技能 1～6：數字鍵 1～6，加上遊戲按鍵設定裡快捷列 1～6 原本的鍵
    local vcount, seen = 0, {}
    for slot = 1, 6 do
        for _, key in ipairs({ tostring(slot), GetBindingKey("ACTIONBUTTON" .. slot) }) do
            if key and not seen[key] then
                seen[key] = true
                vcount = vcount + 1
                bindOwner:SetAttribute("vkey" .. vcount, key)
                bindOwner:SetAttribute("vslot" .. vcount, slot)
            end
        end
    end
    bindOwner:SetAttribute("vcount", vcount)
    -- 依目前狀態（一般／載具）套用
    bindOwner:Execute(BIND_SNIPPET)
    if spec and lastSpec and lastSpec ~= spec then
        Print(format("已切換到「%s」天賦，套用 %d 個序列按鍵。", ns.SpecLabel(ns.MyClass(), spec), count))
    end
    if spec then lastSpec = spec end
    -- 通知其他插件（鍵盤快捷列）按鍵變了
    if SeqCastAPI then
        for _, fn in ipairs(SeqCastAPI.listeners) do pcall(fn) end
    end
end
ns.EnsureBindings = ns.ApplyActiveBindings

------------------------------------------------------------
-- 清除遊戲原有的按鍵設定（SeqCast 的序列按鍵不受影響）
--   清之前先備份到 SeqCastDB.bindBackup，可以一鍵還原
--   一定保留：Esc（遊戲選單）、滑鼠左右鍵（選取／轉鏡頭）
--   keepMove＝true 時另外保留：移動、跳、自動跑、鏡頭縮放、聊天（Enter、/）
------------------------------------------------------------
do
-- 只清「快捷列」的按鍵：動作條各格、寵物／姿態列、換頁，以及直接綁技能／物品／巨集的鍵
--   人物、背包、地圖、移動、聊天、選單等遊戲功能鍵都保留
local ACTION_PATTERNS = {
    "^ACTIONBUTTON%d+$", "^MULTIACTIONBAR%dBUTTON%d+$", "^BONUSACTIONBUTTON%d+$", "^SHAPESHIFTBUTTON%d+$",
    "^ACTIONPAGE%d+$", "^NEXTACTIONPAGE$", "^PREVIOUSACTIONPAGE$",
    "^SPELL ", "^ITEM ", "^MACRO ",
    "^ELVUIBAR%d+BUTTON%d+$", "^CLICK BT4Button", "^CLICK ElvUI_Bar", "^CLICK DominosActionButton",
}
local function IsActionBinding(cmd)
    if not cmd then return false end
    for _, pat in ipairs(ACTION_PATTERNS) do
        if cmd:find(pat) then return true end
    end
    return false
end
local ALWAYS = { TOGGLEGAMEMENU = true, CAMERAORSELECTORMOVE = true, TURNORACTION = true }
local MOVE = {
    MOVEFORWARD = true, MOVEBACKWARD = true, STRAFELEFT = true, STRAFERIGHT = true, TURNLEFT = true,
    TURNRIGHT = true, JUMP = true, TOGGLEAUTORUN = true, TOGGLERUN = true, MOVEANDSTEER = true,
    CAMERAZOOMIN = true, CAMERAZOOMOUT = true, OPENCHAT = true, OPENCHATSLASH = true, REPLY = true,
    SCREENSHOT = true, SITORSTAND = true, PITCHUP = true, PITCHDOWN = true,
}
-- 所有可能的按鍵（用來找出直接綁技能／物品／巨集的鍵，這些不在 GetBinding 清單裡）
local KEYS = {}
do
    local base = { "ESCAPE", "TAB", "CAPSLOCK", "SPACE", "ENTER", "BACKSPACE", "`", "-", "=", "[", "]", "\\",
        ";", "'", ",", ".", "/", "INSERT", "DELETE", "HOME", "END", "PAGEUP", "PAGEDOWN", "UP", "DOWN", "LEFT",
        "RIGHT", "NUMLOCK", "NUMPADDIVIDE", "NUMPADMULTIPLY", "NUMPADMINUS", "NUMPADPLUS", "NUMPADDECIMAL",
        "BUTTON3", "BUTTON4", "BUTTON5", "MOUSEWHEELUP", "MOUSEWHEELDOWN", "PRINTSCREEN" }
    for i = 0, 9 do base[#base + 1] = tostring(i); base[#base + 1] = "NUMPAD" .. i end
    for i = 1, 12 do base[#base + 1] = "F" .. i end
    for c = 65, 90 do base[#base + 1] = string.char(c) end
    local mods = { "", "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-" }
    for _, m in ipairs(mods) do
        for _, k in ipairs(base) do KEYS[#KEYS + 1] = m .. k end
    end
end

-- 目前所有一般按鍵綁定：{ {key, command}, ... }
local function AllBindings()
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
    for _, k in ipairs(KEYS) do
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

function ns.ClearGameBindings(keepMove)
    if InCombatLockdown() then
        Print("戰鬥中不能修改按鍵。")
        return
    end
    local all = AllBindings()
    -- 備份（已經有備份就保留最早那份，避免清了兩次之後備份變成空的）
    if not SeqCastDB.bindBackup or #SeqCastDB.bindBackup == 0 then
        SeqCastDB.bindBackup = all
    end
    local cleared, kept = 0, 0
    for _, b in ipairs(all) do
        local k, cmd = b[1], b[2]
        -- SeqCast 自己的序列按鍵不在這裡（用覆蓋綁定），不會被清掉
        if ALWAYS[cmd] or not IsActionBinding(cmd) then
            kept = kept + 1
        else
            SetBinding(k)
            cleared = cleared + 1
        end
    end
    SaveBindings(GetCurrentBindingSet())
    ns.ApplyActiveBindings()
    Print(format("已清除 %d 個快捷列按鍵（人物、背包、移動、聊天等 %d 個功能鍵保留）。SeqCast 的序列按鍵照常。要恢復請按「還原原有按鍵」。",
        cleared, kept))
end

function ns.RestoreGameBindings()
    if InCombatLockdown() then
        Print("戰鬥中不能修改按鍵。")
        return
    end
    local b = SeqCastDB.bindBackup
    if not b or #b == 0 then
        Print("沒有備份可以還原（還沒清除過）。")
        return
    end
    local n = 0
    for _, x in ipairs(b) do
        local k, cmd = x[1], x[2]
        local sp, it, mc = cmd:match("^SPELL (.+)$"), cmd:match("^ITEM (.+)$"), cmd:match("^MACRO (.+)$")
        local cf, cb = cmd:match("^CLICK ([^:]+):?(.*)$")
        if sp then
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
        n = n + 1
    end
    SaveBindings(GetCurrentBindingSet())
    SeqCastDB.bindBackup = nil
    ns.ApplyActiveBindings()
    Print(format("已還原 %d 個原有按鍵。", n))
end
end -- 清除原有按鍵區塊結束

------------------------------------------------------------
-- 給其他插件用的介面（鍵盤快捷列會用來顯示／修改 SeqCast 的按鍵）
------------------------------------------------------------
SeqCastAPI = { listeners = {} }
-- 有新的監聽者：按鍵變動時會被呼叫
function SeqCastAPI.Register(fn) table.insert(SeqCastAPI.listeners, fn) end
function SeqCastAPI.ButtonName(name) return PREFIX .. name end
-- 建立／覆蓋一個序列（DragonUI Plus 戰鬥紀錄「送到 /sc」用）
function SeqCastAPI.SaveSequence(name, text, class, spec) return ns.SaveSequence(name, text, class, spec) end
-- 重新套用序列按鍵（鍵盤快捷列讀遊戲預設按鍵時會重新載入按鍵）
function SeqCastAPI.ApplyBindings() return ns.ApplyActiveBindings() end
-- 序列現在會放的技能、圖示、物品（顯示冷卻用）
function SeqCastAPI.SeqDisplay(name)
    if ns.Keys and ns.Keys.SeqDisplay and SeqCastDB.seqs[name] then return ns.Keys.SeqDisplay(name) end
end
-- 這顆鍵（可含 SHIFT-／CTRL-／ALT-）目前是哪個序列：回傳 名稱, 顯示名稱, 圖示, 是否為修飾鍵版本
function SeqCastAPI.KeyInfo(key)
    if not (SeqCastDB and SeqCastDB.seqs and key) then return end
    local spec = ns.CurrentSpec()
    for name, d in pairs(SeqCastDB.seqs) do
        if d.key and ns.SeqIsActive(name) and (spec or not d.spec) then
            if d.key == key then return name, ns.SequenceLabel(name), ns.SequenceIcon(name), false end
        end
    end
    -- 組合鍵：序列用到修飾鍵條件時，Shift/Ctrl/Alt＋那顆鍵也是它
    local mod, base = key:match("^(%u+%-)(.+)$")
    if mod and (mod == "SHIFT-" or mod == "CTRL-" or mod == "ALT-") then
        for name, d in pairs(SeqCastDB.seqs) do
            if d.key == base and ns.SeqIsActive(name) and (spec or not d.spec) and NeedMods(d) then
                return name, ns.SequenceLabel(name), ns.SequenceIcon(name), true
            end
        end
    end
end
-- 目前天賦可用的序列清單（依顯示名稱排序）
function SeqCastAPI.List()
    local out = {}
    if not (SeqCastDB and SeqCastDB.seqs) then return out end
    for name in pairs(SeqCastDB.seqs) do
        if ns.SeqIsActive(name) then
            out[#out + 1] = { name = name, label = ns.SequenceLabel(name), icon = ns.SequenceIcon(name),
                key = SeqCastDB.seqs[name].key, tray = SeqCastDB.seqs[name].kbTray and true or nil }
        end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end
local function RefreshEditor()
    if ns.Editor and ns.Editor.RefreshSeqList and SeqCastEditor and SeqCastEditor:IsShown() then
        ns.Editor.RefreshSeqList()
        if ns.Editor.RefreshKeyText then ns.Editor.RefreshKeyText() end
    end
end
-- 通知鍵盤快捷列重新整理（序列托盤、圖示改了）
function SeqCastAPI.Notify()
    for _, fn in ipairs(SeqCastAPI.listeners) do pcall(fn) end
end
function SeqCastAPI.Bind(name, key)

    ns.BindSequenceKey(name, key)
    RefreshEditor()
end
-- 解除用這顆鍵的序列（只解除「直接綁這顆鍵」的；修飾鍵版本不動）
function SeqCastAPI.UnbindKey(key)
    local name, _, _, variant = SeqCastAPI.KeyInfo(key)
    if name and not variant then
        ns.BindSequenceKey(name, nil)
        RefreshEditor()
        return true
    end
end

function ns.HasPendingBind() return pendingBind end

function ns.DeleteSequence(name)
    if SeqCastDB.seqs[name] then SeqCastDB.seqs[name].key = nil end
    SeqCastDB.seqs[name] = nil
    ns.ApplySequence(name) -- 清空按鈕（全域名稱無法刪除，只是變成空序列）
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
end

-- 刪除這個帳號的全部序列（含亮燈條件、主序列／打斷設定；觸發提示裡指向序列的對應也拿掉）
function ns.DeleteAllSequences()
    if InCombatLockdown() then
        Print("戰鬥中不能刪除序列，脫離戰鬥後再試。")
        return 0
    end
    local names = {}
    for name in pairs(SeqCastDB.seqs) do names[#names + 1] = name end
    for _, name in ipairs(names) do
        SeqCastDB.seqs[name].key = nil
        SeqCastDB.seqs[name] = nil
        if SeqCastDB.dots then SeqCastDB.dots[name] = nil end
        ns.ApplySequence(name) -- 清空按鈕
    end
    for _, r in pairs(SeqCastDB.alerts or {}) do
        if type(r) == "table" then r.seq = nil end
    end
    SeqCastDB.primaryByClass = {}
    SeqCastDB.interruptByClass = {}
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
    return #names
end

-- 診斷：按鈕狀態＋找出法術書裡沒有的技能名稱
function ns.Diagnose(name)
    name = trim(name or "")
    if name == "" then
        local any = false
        for n in pairs(SeqCastDB.seqs) do
            any = true
            ns.Diagnose(n)
        end
        if not any then Print("沒有任何序列。") end
        return
    end
    local data = SeqCastDB.seqs[name]
    if not data then
        Print("找不到序列：" .. name .. "（名稱要完全一樣，含大小寫）")
        return
    end
    Print("|cffffd200== 診斷 " .. name .. " ==|r")
    local b = _G[PREFIX .. name]
    if not b then
        Print("|cffff2020按鈕不存在|r：請在 /sc 按一次「儲存並套用」（非戰鬥中）。")
    else
        Print(format("按鈕正常：共 %d 步，下一次執行第 %d 步。", b:GetAttribute("numsteps") or 0, b:GetAttribute("step") or 1))
    end
    if data.key then
        if ns.SeqIsActive(name) then
            Print("按鍵：" .. ns.KeyText(data.key) .. "（SeqCast 優先綁定，每次登入自動套用）")
            -- 每個組合鍵實際會觸發什麼（含 SeqCast 的優先綁定）
            local mine = "CLICK " .. PREFIX .. name .. ":LeftButton"
            for _, m in ipairs(MODS) do
                local k = m .. data.key
                local act = GetBindingAction(k, true) or ""
                Print(format("  %s → %s", ns.KeyText(k),
                    act:find("CLICK " .. PREFIX .. name .. ":", 1, true) == 1 and ("|cff00ff00這個序列|r（" .. act:match(":(.+)$") .. "）") or (act ~= "" and ("|cffff8000" .. act .. "|r") or "|cff888888（沒有綁定）|r")))
            end
        else
            Print("按鍵：" .. ns.KeyText(data.key) .. "（不是目前職業／天賦，切換過去才會生效）")
        end
    else
        Print("|cffff2020尚未綁定按鍵|r：3.3.5a 快捷列巨集無法觸發序列，請在 /sc 按「綁定按鍵」。")
    end
    local seq = ns.ParseSequence(data.text)
    -- 長度限制：一個步驟（含 @pre/@post）最多 1023 位元組，其中每一行最多 255 位元組（中文一字 3 位元組）
    local longest, longLine = 0, 0
    for _, s in ipairs(seq.steps) do
        local full = s
        if seq.pre then full = seq.pre .. "\n" .. full end
        if seq.post then full = full .. "\n" .. seq.post end
        if #full > longest then longest = #full end
        for line in (full .. "\n"):gmatch("(.-)\n") do
            if #line > longLine then longLine = #line end
        end
    end
    if longest > 1023 then
        Print(format("|cffff2020最長的步驟有 %d 位元組，超過 1023 不會執行|r，請精簡 @pre/@post 或拆成好幾個步驟。", longest))
    end
    if longLine > 255 then
        Print(format("|cffff2020有一行 %d 位元組，超過 255 那一行不會執行|r（中文一字 3 位元組），請拆成兩行。", longLine))
    end
    if seq.oneKey then Print("這是「一鍵巨集」：每按一下整段一起執行（跟遊戲一般巨集一樣）。") end
    local bad, seen = {}, {}
    local function scan(text)
        if not text then return end
        for line in (text .. "\n"):gmatch("(.-)\n") do
            local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
            if cmd and (cmd:lower() == "cast" or cmd:lower() == "castsequence") then
                args = args:gsub("reset=%S+", "")
                for clause in (args .. ";"):gmatch("([^;]*);") do
                    clause = clause:gsub("%b[]", "")
                    for spell in (clause .. ","):gmatch("([^,]*),") do
                        spell = trim(spell):gsub("^!", ""):gsub("%(.-%)$", "")
                        spell = trim(spell)
                        if spell ~= "" and not seen[spell] then
                            seen[spell] = true
                            if not GetSpellInfo(spell) then bad[#bad + 1] = spell end
                        end
                    end
                end
            end
        end
    end
    scan(seq.pre)
    scan(seq.post)
    for _, s in ipairs(seq.steps) do scan(s) end
    if #bad == 0 then
        Print("|cff00ff00所有技能名稱都在你的法術書裡。|r")
    else
        Print("|cffff2020法術書裡找不到這些技能|r（名稱不同或尚未學會/沒點天賦）：")
        Print("  " .. table.concat(bad, "、"))
        Print("修正：/sc 打開序列，刪掉該名稱，游標留在原處，Shift+點擊法術書裡的技能，再按「儲存並套用」。")
    end
end

function ns.FindTemplate(key)
    key = (key or ""):lower()
    for _, t in ipairs(ns.TEMPLATES or {}) do
        if t.key:lower() == key then return t end
    end
end

-- 卸下／穿回武器（全職業通用範本）：主手、副手、遠程（含聖物、圖騰、魔印、飛刀）
--   卸下時記住每一格是哪一把（含附魔寶石的完整連結，每個角色分開記），穿回時照記錄找背包裡同一把穿回原本的格子
local WEAPON_SLOTS = { 16, 17, 18 }
local function WeaponKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end
-- 戰鬥中插件不能搬背包裡的東西（PickupContainerItem 會被擋），所以按鍵裡的這兩行在套用時換成巨集本身的指令：
--   卸下：巨集裡的 /run 只用遊戲函式（不碰插件的東西），戰鬥中也算玩家自己操作
--   穿回：/equipslot 格子 物品名稱（名稱來自平常自動記住的武器，換武器後脫離戰鬥時更新按鍵）
local UNEQUIP_LINES = "/run SCWF={} for i=0,4 do local n,t=GetContainerNumFreeSlots(i) SCWF[i]=t==0 and n or 0 end\n" ..
    "/run local f,b=SCWF,0 for s=16,18 do while b<5 and f[b]<1 do b=b+1 end if b<5 and GetInventoryItemLink(\"player\",s) then " ..
    "PickupInventoryItem(s) if b>0 then PutItemInBag(19+b) else PutItemInBackpack() end f[b]=f[b]-1 end end\n" ..
    "/run SeqCast_WeaponMsg(\"off\")"
function ns.ExpandWeapons(text)
    if not text or not text:find("SeqCast_", 1, true) then return text end
    text = text:gsub("/run SeqCast_UnequipWeapons%(%)", function() return UNEQUIP_LINES end)
    text = text:gsub("/run SeqCast_EquipWeapons%(%)", function()
        local rec = SeqCastDB.weaponSets and SeqCastDB.weaponSets[WeaponKey()] or {}
        local t = {}
        for _, s in ipairs(WEAPON_SLOTS) do
            local name = rec[s] and rec[s]:match("%[(.-)%]")
            if name then t[#t + 1] = "/equipslot " .. s .. " " .. name end
        end
        t[#t + 1] = "/run SeqCast_WeaponMsg(\"on\")"
        return table.concat(t, "\n")
    end)
    return text
end
function SeqCast_WeaponMsg(kind)
    local rec = SeqCastDB.weaponSets and SeqCastDB.weaponSets[WeaponKey()]
    if not rec or not next(rec) then
        if kind == "on" then Print("還沒有武器記錄：穿著武器時會自動記住，之後才穿得回去。") end
        return
    end
    local t = {}
    for _, s in ipairs(WEAPON_SLOTS) do if rec[s] then t[#t + 1] = rec[s] end end
    if kind == "off" then
        Print("卸下武器：" .. table.concat(t, "、") .. "（按「穿回武器」全部穿回去）")
    else
        Print("穿回武器：" .. table.concat(t, "、"))
    end
end

-- 平常自動記住身上的武器（格子變空的時候不清掉，穿回時才找得到）；記錄變了就更新「穿回武器」的按鍵
local weaponDirty
local function UsesEquip()
    for name, d in pairs(SeqCastDB.seqs or {}) do
        if d.text and d.text:find("SeqCast_EquipWeapons", 1, true) then return true end
    end
end
local function ApplyEquipSeqs()
    weaponDirty = nil
    for name, d in pairs(SeqCastDB.seqs or {}) do
        if d.text and d.text:find("SeqCast_EquipWeapons", 1, true) then ns.ApplySequence(name) end
    end
end
local function RecordWeapons()
    if not SeqCastDB then return end
    SeqCastDB.weaponSets = SeqCastDB.weaponSets or {}
    local rec = SeqCastDB.weaponSets[WeaponKey()] or {}
    SeqCastDB.weaponSets[WeaponKey()] = rec
    local changed
    for _, s in ipairs(WEAPON_SLOTS) do
        local link = GetInventoryItemLink("player", s)
        if link and rec[s] ~= link then rec[s] = link changed = true end
    end
    if changed and UsesEquip() then
        if InCombatLockdown() then weaponDirty = true else ApplyEquipSeqs() end
    end
end
local weaponWatch = CreateFrame("Frame")
weaponWatch:RegisterEvent("PLAYER_LOGIN")
weaponWatch:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
weaponWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
weaponWatch:SetScript("OnEvent", function(self, event, slot)
    if event == "PLAYER_REGEN_ENABLED" then
        if weaponDirty then ApplyEquipSeqs() end
    elseif event == "PLAYER_LOGIN" or (slot and slot >= 16 and slot <= 18) then
        RecordWeapons()
    end
end)

function SeqCast_UnequipWeapons()
    if InCombatLockdown() then Print("戰鬥中請用按鍵（序列）卸下武器；直接打 /run 會被遊戲擋下。") return end
    if CursorHasItem() then ClearCursor() end
    -- 一般背包的空格（不放箭袋、靈魂袋、草藥袋這類專用袋）
    local free = {}
    for bag = 0, NUM_BAG_SLOTS do
        local _, bagType = GetContainerNumFreeSlots(bag)
        if bagType == 0 then
            for slot = 1, GetContainerNumSlots(bag) do
                if not GetContainerItemLink(bag, slot) then free[#free + 1] = { bag, slot } end
            end
        end
    end
    local rec, n = {}, 0
    for _, s in ipairs(WEAPON_SLOTS) do
        local link = GetInventoryItemLink("player", s)
        if link then
            local spot = table.remove(free, 1)
            if not spot then
                Print("|cffff4040背包沒有空位|r：" .. link .. " 沒有卸下。")
            else
                rec[s] = link
                PickupInventoryItem(s)
                PickupContainerItem(spot[1], spot[2])
                n = n + 1
            end
        end
    end
    if n > 0 then
        SeqCastDB.weaponSets = SeqCastDB.weaponSets or {}
        -- 這次沒卸到的格子（本來就空著）保留上次的記錄
        local old = SeqCastDB.weaponSets[WeaponKey()] or {}
        for _, s in ipairs(WEAPON_SLOTS) do if rec[s] then old[s] = rec[s] end end
        SeqCastDB.weaponSets[WeaponKey()] = old
        local t = {}
        for _, s in ipairs(WEAPON_SLOTS) do if rec[s] then t[#t + 1] = rec[s] end end
        Print("已卸下武器：" .. table.concat(t, "、") .. "（按「穿回武器」全部穿回去）")
    else
        Print("身上沒有武器可以卸下。")
    end
end
function SeqCast_EquipWeapons()
    local rec = SeqCastDB.weaponSets and SeqCastDB.weaponSets[WeaponKey()]
    if not rec or not next(rec) then Print("還沒有武器記錄：先用一次「卸下武器」。") return end
    if CursorHasItem() then ClearCursor() end
    local used, n, missing = {}, 0, {}
    for _, s in ipairs(WEAPON_SLOTS) do
        local link = rec[s]
        if link and GetInventoryItemLink("player", s) ~= link then
            local found
            for bag = 0, NUM_BAG_SLOTS do
                for slot = 1, GetContainerNumSlots(bag) do
                    if not found and not used[bag .. ":" .. slot] and GetContainerItemLink(bag, slot) == link then found = { bag, slot } end
                end
            end
            if found then
                used[found[1] .. ":" .. found[2]] = true
                PickupContainerItem(found[1], found[2])
                EquipCursorItem(s)
                n = n + 1
            else
                missing[#missing + 1] = link
            end
        end
    end
    if n > 0 then Print("已穿回 " .. n .. " 件武器。") end
    if #missing > 0 then Print("|cffff4040背包裡找不到|r：" .. table.concat(missing, "、")) end
    if n == 0 and #missing == 0 then Print("記錄的武器都已經穿在身上了。") end
end

-- 遊戲的錯誤語音（「技能還沒準備好」「我還不能那麼做」「能量不足」…連按序列時一直講）和畫面中間的紅色錯誤字
--   muteErrorSpeech：true＝關、false＝開、nil＝沒設定過（不動遊戲原本的設定）
function ns.ApplyErrorMute()
    if SeqCastDB.muteErrorSpeech ~= nil then
        SetCVar("Sound_EnableErrorSpeech", SeqCastDB.muteErrorSpeech and "0" or "1")
    end
    if UIErrorsFrame then
        if SeqCastDB.hideErrorText then
            UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE")
        else
            UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
        end
    end
end

-- 這個子句是不是「一定要按修飾鍵才會放」：每一組條件都要求按 Shift/Alt/Ctrl 才算
-- （例如大地之盾 [mod:shift,...][mod:shift,...][@last][help]：有不需要修飾鍵的組，所以不算）
function ns.ClauseNeedsMod(clause)
    local total, needs = 0, 0
    for b in clause:gmatch("%b[]") do
        total = total + 1
        if b:gsub("nomod:?[%w/]*", ""):find("mod") then needs = needs + 1 end
    end
    return total > 0 and needs == total
end

-- 範本文字裡的 {技能ID} 換成遊戲內的本地化技能名稱（不怕翻譯不同）
function ns.ResolveText(text)
    return (text:gsub("{(%d+)}", function(id)
        return GetSpellInfo(tonumber(id)) or ("{" .. id .. "}")
    end))
end

-- 把範本的提示規則複製到設定（技能 ID 清單也複製）
function ns.CopyTemplateDots(t)
    SeqCastDB.dots = SeqCastDB.dots or {}
    for _, d in ipairs(t.dots or {}) do
      local cur = SeqCastDB.dots[d.seq]
      if not (cur and cur.all) then -- 使用者自訂過亮燈條件的不覆蓋
        local c = {}
        for k, v in pairs(d) do
            if k ~= "seq" then
                if type(v) == "table" then
                    c[k] = {}
                    for i, x in ipairs(v) do c[k][i] = x end
                else
                    c[k] = v
                end
            end
        end
        SeqCastDB.dots[d.seq] = c
      end
    end
end

-- 回傳 "ok" / "exists"（已有同名序列且未指定 force）/ nil（找不到）
function ns.ImportTemplate(key, force, quiet)
    local t = ns.FindTemplate(key)
    if not t then
        Print("找不到範本：" .. tostring(key) .. "（/sc template 查看清單）")
        return
    end
    -- 「一整列」的範本（姿態列、光環列、守護列、寵物列…）：不建序列，只是讓按鍵面板顯示那一列
    if t.extraRow then
        SeqCastDB.panelExtras = SeqCastDB.panelExtras or {}
        SeqCastDB.panelExtras[t.extraRow] = true
        if not quiet then
            Print(format("按鍵面板會顯示「%s」（同一行裡點小圖示施放；面板右鍵 →「面板顯示項目」可以關掉）。", t.title))
            ns.RefreshKeys()
        end
        return "ok", t
    end
    -- 「組合包」範本（沒有自己的文字，只負責一次建立好幾個序列）
    if t.text then
        if SeqCastDB.seqs[t.key] and not force then return "exists", t end
        ns.SaveSequence(t.key, ns.ResolveText(t.text), t.class, t.spec or false)
        if t.panel then SeqCastDB.seqs[t.key].panel = true end
        -- 全職業通用範本：固定圖示、名稱
        local icon = t.icon or (t.iconItem and GetItemIcon and GetItemIcon(t.iconItem)) or t.iconFallback
        if icon then SeqCastDB.seqs[t.key].icon = icon SeqCastDB.seqs[t.key].iconFixed = true end
        if t.label then SeqCastDB.seqs[t.key].label = t.label end
        if t.allClass then
            local d = SeqCastDB.seqs[t.key]
            d.class, d.spec = nil, nil
            d.classChecked, d.specChecked, d.roleChecked = true, true, true
            if ns.ApplySequence then ns.ApplySequence(t.key) end
        end
        if t.mode then ns.SetSequenceMode(t.key, t.mode) end -- 「放出才換」（castsequence）
    end
    local function markInterrupt(tt)
        if tt.interrupt then
            local by = SeqCastDB.interruptByClass or {}
            if not by[tt.class] or by[tt.class] == "" then ns.SetInterruptSeq(tt.key, tt.class) end
        end
    end
    markInterrupt(t)
    if t.bundle then ns.SetPrimarySeq(t.key, t.class) end -- 主序列：按鍵面板平常恆亮
    -- 一併建立觸發／爆發／打斷序列（已存在則保留使用者的版本）
    local created = {}
    for _, bk in ipairs(t.bundle or {}) do
        local bt = ns.FindTemplate(bk)
        -- needSpell：天賦技能，目前沒學會就不建立（例如沒點絕望禱言），避免面板出現用不到的問號
        if bt and bt.needSpell and bt.class == ns.MyClass() then
            local n = GetSpellInfo(bt.needSpell)
            if not (n and GetSpellInfo(n)) then bt = nil end
        end
        if bt then
            if not SeqCastDB.seqs[bt.key] then
                ns.SaveSequence(bt.key, ns.ResolveText(bt.text), bt.class, bt.spec or false)
                -- 不用綁鍵也顯示在面板（例如聖騎士保命技能：直接用滑鼠點面板施放）
                if bt.panel then SeqCastDB.seqs[bt.key].panel = true end
                if bt.mode then ns.SetSequenceMode(bt.key, bt.mode) end
                created[#created + 1] = bt.key
            end
            markInterrupt(bt)
        end
    end
    ns.CopyTemplateDots(t)
    -- 用途＋按鍵配置：序列還沒按鍵時，用配置裡這個用途的按鍵
    for _, k in ipairs({ t.key, unpack(t.bundle or {}) }) do
        local tt, d = ns.FindTemplate(k), SeqCastDB.seqs[k]
        if tt and d then
            d.role = d.role or tt.role
            d.roleChecked = true
            local pk = d.role and SeqCastDB.keyProfile[d.role]
            -- 同一個用途的按鍵已經被同職業（天賦重疊）的別的序列用掉了，就不搶（例如一次匯入好幾個範圍技能）
            if pk and not d.key then
                local taken = false
                for n2, d2 in pairs(SeqCastDB.seqs) do
                    if n2 ~= k and d2.key == pk and (d2.class or "") == (d.class or "")
                        and (not d2.spec or not d.spec or d2.spec == d.spec) then taken = true end
                end
                if not taken then d.key = pk end
            end
        end
    end
    local added = 0
    for k, r in pairs(t.alerts or {}) do
        local ex = SeqCastDB.alerts[k]
        if not ex then
            SeqCastDB.alerts[k] = { msg = r.msg, seq = r.seq, sound = r.sound ~= false }
            added = added + 1
        elseif r.seq and not ex.seq then
            ex.seq, ex.msg = r.seq, r.msg -- 舊版規則升級成「對應按鍵」
        end
    end
    if quiet then return "ok", t end   -- 一次匯入一整組：最後再統一更新、統一提示
    Print(format("已匯入「%s」→ 序列 %s%s。", t.title, t.key,
        added > 0 and format("，並新增 %d 條觸發提示", added) or ""))
    if #created > 0 then
        Print("一併建立：" .. table.concat(created, "、") .. "。請在 /sc 替每個序列按「綁定按鍵」。")
    end
    ns.EnsureInterruptRules()
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
    -- 主序列還沒有按鍵（例如新帳號、按鍵配置是空的）→ 提醒，不然按不出來
    if t.role == "main" and not SeqCastDB.seqs[t.key].key then
        Print("|cffff8000這個帳號還沒設定按鍵，序列按不出來！|r請到 /sc →「按鍵配置」分頁按「套用建議配置」（或自己設定），設定一次所有職業和天賦通用。")
    end
    return "ok", t
end

------------------------------------------------------------
-- 配置檔：匯出成一串文字（可以複製到別的帳號／電腦），或匯入、存成本帳號的快照
------------------------------------------------------------
local EXPORT_TABLES = { "seqs", "alerts", "dots", "keyProfile", "primaryByClass", "interruptByClass",
    "listOrder", "panelOrder", "panelExtras", "lastExtra", "panelAssign", "extraBigMode", "extraCfg", "panelLayout",
    "floatList", "floatCfg" }   -- 獨立快捷（中鍵拖出來的按鈕）和它的設定：跟序列一起存、一起匯出
local EXPORT_SETTINGS = { "showTargetCasts", "showFocusCasts", "interruptSound", "resetOnCombatEnd", "scale",
    "dbm", "dbmSpecialOnly", "dbmSound", "dbmPrewarn", "keyPanel", "procCenter", "showAlertFrame",
    "panelClick", "editMode", "keyPanelScale" }
local PROFILE_HEAD = "SEQCAST1"

-- 把表格寫成 Lua 文字（只寫字串／數字／布林）；| 換成 \124，貼到輸入框不會被當成顏色碼
local function Ser(v, out)
    local t = type(v)
    if t == "table" then
        out[#out + 1] = "{"
        for k, val in pairs(v) do
            local kt, vt = type(k), type(val)
            if (kt == "string" or kt == "number") and (vt == "table" or vt == "string" or vt == "number" or vt == "boolean") then
                out[#out + 1] = "["
                Ser(k, out)
                out[#out + 1] = "]="
                Ser(val, out)
                out[#out + 1] = ","
            end
        end
        out[#out + 1] = "}"
    elseif t == "string" then
        local s = format("%q", v):gsub("\\\n", "\\n"):gsub("|", "\\124")
        out[#out + 1] = s
    else
        out[#out + 1] = tostring(v)
    end
end

local function CopyTable(t)
    local c = {}
    for k, v in pairs(t) do c[k] = (type(v) == "table") and CopyTable(v) or v end
    return c
end

-- onlyClass：只匯出這個職業（和通用）的序列
function ns.ExportProfile(onlyClass)
    local data = {}
    for _, k in ipairs(EXPORT_TABLES) do
        data[k] = CopyTable(SeqCastDB[k] or {})
    end
    for _, k in ipairs(EXPORT_SETTINGS) do data[k] = SeqCastDB[k] end
    -- 帳號專屬、每次會變的資料不匯出（上次的目標名字）
    for _, d in pairs(data.seqs) do
        d.lastTarget, d.trackSpell = nil, nil
    end
    if onlyClass then
        for name, d in pairs(data.seqs) do
            if d.class and d.class ~= onlyClass then
                data.seqs[name] = nil
                data.dots[name] = nil
            end
        end
    end
    local n = 0
    for _ in pairs(data.seqs) do n = n + 1 end
    local out = {}
    Ser({ v = 1, class = onlyClass, data = data }, out)
    return PROFILE_HEAD .. table.concat(out), n
end

-- replace＝true：完全取代目前設定；false：合併（同名的序列、規則用匯入的覆蓋）
function ns.ImportProfile(str, replace)
    str = trim(str or "")
    if str:sub(1, #PROFILE_HEAD) ~= PROFILE_HEAD then
        Print("|cffff4040這不是 SeqCast 的配置文字|r（開頭應該是 " .. PROFILE_HEAD .. "）。")
        return false
    end
    local fn, err = loadstring("return " .. str:sub(#PROFILE_HEAD + 1))
    if not fn then
        Print("|cffff4040配置文字不完整或被改壞了：|r" .. tostring(err))
        return false
    end
    setfenv(fn, {}) -- 空環境：只能建立表格，不能執行任何遊戲功能
    local ok, payload = pcall(fn)
    if not ok or type(payload) ~= "table" or type(payload.data) ~= "table" then
        Print("|cffff4040配置文字讀取失敗。|r")
        return false
    end
    return ns.ApplyProfileData(payload.data, replace)
end

-- 套用一份設定資料（匯入文字、或其他帳號的設定都走這裡）
function ns.ApplyProfileData(data, replace)
    -- 獨立快捷：指向不存在的序列的那幾顆不要
    if type(data.floatList) == "table" then
        for i = #data.floatList, 1, -1 do
            local fl = data.floatList[i]
            if type(fl) ~= "table" or (fl.seq and not ((data.seqs and data.seqs[fl.seq]) or SeqCastDB.seqs[fl.seq])) then
                table.remove(data.floatList, i)
            end
        end
    end
    for _, k in ipairs(EXPORT_TABLES) do
        local src = type(data[k]) == "table" and data[k] or {}
        if k == "floatList" and not replace then
            -- 合併時：匯入的有獨立快捷才整組換掉（清單沒辦法一顆一顆合併位置）
            if #src > 0 then SeqCastDB[k] = src end
        elseif replace then
            SeqCastDB[k] = src
        else
            SeqCastDB[k] = SeqCastDB[k] or {}
            for kk, vv in pairs(src) do SeqCastDB[k][kk] = vv end
        end
    end
    for _, k in ipairs(EXPORT_SETTINGS) do
        if data[k] ~= nil then SeqCastDB[k] = data[k] end
    end
    -- 重新套用：按鈕、按鍵、面板
    local n = 0
    for name in pairs(SeqCastDB.seqs) do
        ns.ApplySequence(name)
        n = n + 1
    end
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
    if ns.Keys and ns.Keys.Floats then ns.Keys.Floats.Rebuild() end
    Print(format("已%s配置：目前共有 %d 個序列。", replace and "取代成匯入的" or "合併匯入的", n) ..
        (InCombatLockdown() and "（戰鬥中，按鈕會在脫離戰鬥後更新）" or ""))
    return true
end

-- 本帳號的配置快照
function ns.SaveProfile(name)
    name = trim(name or "")
    if name == "" then
        Print("請輸入配置名稱。")
        return
    end
    SeqCastDB.profiles = SeqCastDB.profiles or {}
    local str, n = ns.ExportProfile(nil)
    SeqCastDB.profiles[name] = { text = str, time = date("%Y-%m-%d %H:%M"), count = n }
    Print(format("已把目前設定存成配置「%s」（%d 個序列）。", name, n))
end

function ns.LoadProfile(name)
    local p = SeqCastDB.profiles and SeqCastDB.profiles[name]
    if not p then return end
    if ns.ImportProfile(p.text, true) then Print("已載入配置「" .. name .. "」。") end
end

------------------------------------------------------------
-- 其他帳號的設定（像 ElvUI 選別的角色的設定檔）
--   遊戲不允許插件讀別的帳號的存檔，所以用「同步工具」在開遊戲前把所有帳號的 SeqCast 設定
--   收集到插件資料夾的 Shared.lua（所有帳號共用插件資料夾），這裡讀 SeqCastShared
--   每個帳號登入時記下有哪些角色（SeqCastDB.chars），清單才看得到角色名字
------------------------------------------------------------
function ns.CharKey()
    return (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
end

-- 配置檔（可以切換）：序列、按鍵、輪循、亮燈規則、警示、面板外觀、各項設定整份存在 SeqCastDB.sets[名稱]
--   每個角色選一個（SeqCastDB.charSet[角色 - 伺服器]）；預設是用角色名稱命名、自己一份
--   登入時換成那一份，登出時存回去；用的是匯出配置的那些項目（EXPORT_TABLES、EXPORT_SETTINGS）
local function CharCopy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = CharCopy(x) end
    return o
end
-- 全新空白的一份（設定用預設值，序列、按鍵、規則全部清空）
local function BlankSet()
    local d = {}
    for _, k in ipairs(EXPORT_TABLES) do d[k] = {} end
    for _, k in ipairs(EXPORT_SETTINGS) do d[k] = CharCopy(DEFAULTS[k]) end
    return d
end
local function CurrentCopy()
    local d = {}
    for _, k in ipairs(EXPORT_TABLES) do d[k] = CharCopy(SeqCastDB[k] or {}) end
    for _, k in ipairs(EXPORT_SETTINGS) do d[k] = CharCopy(SeqCastDB[k]) end
    return d
end
function ns.PointToSet(name)
    local d = SeqCastDB.sets[name]
    for _, k in ipairs(EXPORT_TABLES) do
        if type(d[k]) ~= "table" then
            -- 獨立快捷的設定原本不在配置檔裡：第一次就把原本的搬進來
            d[k] = (k == "floatCfg" and type(SeqCastDB[k]) == "table") and SeqCastDB[k] or {}
        end
        SeqCastDB[k] = d[k]
    end
    for _, k in ipairs(EXPORT_SETTINGS) do
        if d[k] ~= nil then SeqCastDB[k] = d[k] end
    end
    ns.activeSet = name
    -- 切換配置檔：獨立快捷也換成那一份（登入前不用，登入時會建一次）
    if ns.Keys and ns.Keys.Floats and IsLoggedIn and IsLoggedIn() then ns.Keys.Floats.Rebuild() end
end
function ns.LoadCharData()
    local me = ns.CharKey()
    SeqCastDB.sets = SeqCastDB.sets or {}
    SeqCastDB.charSet = SeqCastDB.charSet or {}
    -- 上一版「每個角色一份」的資料：變成以角色命名的配置檔
    if type(SeqCastDB.charData) == "table" then
        for ck, cd in pairs(SeqCastDB.charData) do
            if type(cd) == "table" and not SeqCastDB.sets[ck] then SeqCastDB.sets[ck] = cd end
            SeqCastDB.charSet[ck] = SeqCastDB.charSet[ck] or ck
        end
        SeqCastDB.charData = nil
    end
    local name = SeqCastDB.charSet[me]
    if not name or type(SeqCastDB.sets[name]) ~= "table" then
        name = me
        if type(SeqCastDB.sets[name]) ~= "table" then
            -- 這個角色第一次用：從目前的設定複製一份（之後就各改各的）
            SeqCastDB.sets[name] = CurrentCopy()
            ns.charDataNew = true
        end
        SeqCastDB.charSet[me] = name
    end
    ns.PointToSet(name)
end
-- 目前的設定存回使用中的配置檔（匯入「取代」會換掉整張表，所以存的時候重新指一次）
function ns.SaveActiveSet()
    local d = SeqCastDB and SeqCastDB.sets and ns.activeSet and SeqCastDB.sets[ns.activeSet]
    if not d then return end
    for _, k in ipairs(EXPORT_TABLES) do d[k] = SeqCastDB[k] end
    for _, k in ipairs(EXPORT_SETTINGS) do d[k] = SeqCastDB[k] end
end
ns.SaveCharData = ns.SaveActiveSet

function ns.SetNames()
    local t = {}
    for n in pairs(SeqCastDB.sets or {}) do t[#t + 1] = n end
    table.sort(t)
    return t
end
-- 配置檔資訊：序列數、哪些角色在用
function ns.SetInfo(name)
    local d = SeqCastDB.sets and SeqCastDB.sets[name]
    local n = 0
    for _ in pairs(d and d.seqs or {}) do n = n + 1 end
    local users = {}
    for ck, sn in pairs(SeqCastDB.charSet or {}) do
        if sn == name then users[#users + 1] = (ck:match("^(.-) %- ") or ck) end
    end
    table.sort(users)
    return { count = n, users = table.concat(users, "、") }
end
function ns.SwitchSet(name)
    if InCombatLockdown() then Print("戰鬥中不能切換配置檔，脫離戰鬥後再試。") return false end
    if type(SeqCastDB.sets[name]) ~= "table" then Print("找不到配置檔：" .. tostring(name)) return false end
    if name == ns.activeSet then return true end
    ns.SaveActiveSet()
    local old = {}
    for n in pairs(SeqCastDB.seqs or {}) do old[n] = true end
    ns.PointToSet(name)
    SeqCastDB.charSet[ns.CharKey()] = name
    -- 舊配置檔才有的序列：清掉按鈕和按鍵；新的全部重新套用
    for n in pairs(old) do if not SeqCastDB.seqs[n] then ns.ApplySequence(n) end end
    local count = 0
    for n in pairs(SeqCastDB.seqs) do ns.ApplySequence(n) count = count + 1 end
    ns.ApplyActiveBindings()
    ns.RefreshKeys()
    Print(format("已切換到配置檔「%s」（%d 個序列）。", name, count))
    return true
end
local function ValidName(name)
    name = trim(name or "")
    if name == "" then Print("請輸入配置檔名稱。") return nil end
    if SeqCastDB.sets[name] then Print("已經有叫「" .. name .. "」的配置檔了。") return nil end
    return name
end
-- mode＝"blank"：全新空白；"copy"：複製目前這份
function ns.NewSet(name, mode)
    name = ValidName(name)
    if not name then return nil end
    ns.SaveActiveSet()
    SeqCastDB.sets[name] = (mode == "copy") and CurrentCopy() or BlankSet()
    Print(format("已建立配置檔「%s」（%s）。", name, mode == "copy" and "複製目前的設定" or "全新空白"))
    return name
end
function ns.DeleteSet(name)
    if name == ns.activeSet then Print("正在使用的配置檔不能刪除，先切換到別的。") return false end
    if not SeqCastDB.sets[name] then return false end
    SeqCastDB.sets[name] = nil
    -- 用這個配置檔的其他角色：下次登入改用自己名字的那份
    for ck, sn in pairs(SeqCastDB.charSet or {}) do
        if sn == name then SeqCastDB.charSet[ck] = nil end
    end
    Print("已刪除配置檔「" .. name .. "」。")
    return true
end
function ns.RenameSet(old, new)
    new = ValidName(new)
    if not new or not SeqCastDB.sets[old] then return nil end
    SeqCastDB.sets[new], SeqCastDB.sets[old] = SeqCastDB.sets[old], nil
    for ck, sn in pairs(SeqCastDB.charSet or {}) do
        if sn == old then SeqCastDB.charSet[ck] = new end
    end
    if ns.activeSet == old then ns.activeSet = new end
    Print(format("配置檔「%s」改名為「%s」。", old, new))
    return new
end
-- 匯入成一個新的配置檔並切換過去
function ns.ImportAsNewSet(str, name)
    name = ValidName(name)
    if not name then return false end
    if InCombatLockdown() then Print("戰鬥中不能匯入，脫離戰鬥後再試。") return false end
    ns.SaveActiveSet()
    SeqCastDB.sets[name] = BlankSet()
    if not ns.SwitchSet(name) then return false end
    if not ns.ImportProfile(str, true) then return false end
    ns.SaveActiveSet()
    return true
end
function ns.RecordChar()
    SeqCastDB.chars = SeqCastDB.chars or {}
    local _, cls = UnitClass("player")
    SeqCastDB.chars[ns.CharKey()] = { class = cls, time = date("%Y-%m-%d %H:%M") }
end

-- 清單：{ acc, db, chars = { {name, class}, ... }, synced, mine }
function ns.SharedAccounts()
    local out = {}
    if type(SeqCastShared) ~= "table" then return out end
    local me = ns.CharKey()
    for acc, db in pairs(SeqCastShared) do
        if type(db) == "table" then
            local chars, mine = {}, false
            for key, info in pairs(db.chars or {}) do
                chars[#chars + 1] = { name = key, class = type(info) == "table" and info.class or nil }
                if key == me then mine = true end
            end
            table.sort(chars, function(a, b) return a.name < b.name end)
            local n = 0
            for _ in pairs(db.seqs or {}) do n = n + 1 end
            out[#out + 1] = { acc = acc, db = db, chars = chars, count = n, mine = mine,
                synced = SeqCastSharedInfo and SeqCastSharedInfo[acc] }
        end
    end
    table.sort(out, function(a, b) return a.acc < b.acc end)
    return out
end

-- 從其他帳號匯入：onlyClass＝只要這個職業（和通用）的序列；replace＝完全取代
function ns.ImportShared(acc, replace, onlyClass)
    local db = type(SeqCastShared) == "table" and SeqCastShared[acc]
    if type(db) ~= "table" then
        Print("找不到帳號 " .. tostring(acc) .. " 的設定（請先執行同步工具）。")
        return false
    end
    local data = {}
    for _, k in ipairs(EXPORT_TABLES) do data[k] = CopyTable(db[k] or {}) end
    for _, k in ipairs(EXPORT_SETTINGS) do data[k] = db[k] end
    for _, d in pairs(data.seqs) do d.lastTarget, d.trackSpell = nil, nil end
    if onlyClass then
        for name, d in pairs(data.seqs) do
            if d.class and d.class ~= onlyClass then
                data.seqs[name] = nil
                data.dots[name] = nil
            end
        end
    end
    local ok = ns.ApplyProfileData(data, replace)
    if ok then Print("已從帳號 " .. acc .. " 匯入設定。") end
    return ok
end

-- 登入時記下這個角色（給其他帳號的清單顯示角色名字）
do
    local rc = CreateFrame("Frame")
    rc:RegisterEvent("PLAYER_LOGIN")
    rc:SetScript("OnEvent", function() if SeqCastDB then ns.RecordChar() end end)
end

-- 從序列取出代表圖示：第 1 步中第一個不需要修飾鍵的 /cast 技能
function ns.SequenceIcon(name)
    local data = SeqCastDB.seqs[name]
    if not data then return end
    if data.icon then return data.icon end -- 自己選的圖示（/sc →「圖示…」）
    local seq = ns.ParseSequence(data.text)
    local first = seq.steps[1]
    if not first then return end
    for line in (first .. "\n"):gmatch("(.-)\n") do
        local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
        cmd = cmd and cmd:lower()
        if cmd == "cast" or cmd == "castsequence" or cmd == "use" then
            for clause in (args .. ";"):gmatch("([^;]*);") do
                local cond = clause:match("%[(.-)%]") or ""
                if not ns.ClauseNeedsMod(clause) then
                    local spell = clause:gsub("%b[]", ""):gsub("reset=%S+", "")
                    spell = trim(spell:match("^([^,]*)") or "")
                    if spell ~= "" and not tonumber(spell) then
                        local _, _, tex = GetSpellInfo(spell)
                        if tex then return tex end
                    end
                end
            end
        end
    end
end

-- 序列的顯示名稱：自訂顯示名稱 → 範本標題（去掉縮排符號）→ 巨集名稱
function ns.SequenceLabel(name)
    local d = SeqCastDB.seqs[name]
    if d and d.label and d.label ~= "" then return d.label end
    local t = ns.FindTemplate(name)
    if t and t.key == name then
        local title = t.title:gsub("^　└ ", "")
        -- 去掉「職業－」前綴（分組標題已經有職業）
        local p = title:find("－", 1, true)
        if p and p <= 13 then title = title:sub(p + 3) end
        return title
    end
    return name
end

function ns.ResetSteps()
    if InCombatLockdown() then return end
    for name in pairs(SeqCastDB.seqs) do
        local b = _G[PREFIX .. name]
        if b then b:SetAttribute("step", 1) end
    end
end

function ns.CreateMacroFor(name)
    name = trim(name or "")
    if not SeqCastDB.seqs[name] then
        Print("找不到序列：" .. name)
        return
    end
    if InCombatLockdown() then
        Print("戰鬥中無法建立巨集。")
        return
    end
    Print("|cffff8000注意：3.3.5a 的巨集不能再呼叫巨集，放在快捷列的 /click 巨集不會施法。請改用「綁定按鍵」（/sc bind " .. name .. " 按鍵）。|r")
    local mname = name:sub(1, 16)
    if GetMacroIndexByName(mname) > 0 then
        Print("巨集「" .. mname .. "」已存在，內容應為：/click " .. PREFIX .. name)
        return
    end
    local _, numChar = GetNumMacros()
    if numChar >= (MAX_CHARACTER_MACROS or 18) then
        Print("角色巨集已滿，請手動建立巨集：/click " .. PREFIX .. name)
        return
    end
    CreateMacro(mname, 1, "/click " .. PREFIX .. name, 1, 1)
    Print("已建立角色巨集「" .. mname .. "」，輸入 /m 把它拖到快捷列。")
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local function DeepCopy(t)
    local c = {}
    for k, v in pairs(t) do
        c[k] = (type(v) == "table") and DeepCopy(v) or v
    end
    return c
end

-- 天賦資料：登入時伺服器可能還沒送到（讀不到天賦），每秒重試，讀到就套用按鍵與面板
local specWatch = CreateFrame("Frame")
local specKnown, specElapsed, specTries = nil, 0, 0
specWatch:Hide()
specWatch:SetScript("OnUpdate", function(self, elapsed)
    specElapsed = specElapsed + elapsed
    if specElapsed < 1 then return end
    specElapsed = 0
    specTries = specTries + 1
    local spec = ns.CurrentSpec()
    if spec then
        self:Hide()
        if spec ~= specKnown or self.force then
            specKnown = spec
            self.force = nil
            ns.ApplyActiveBindings()
            ns.RefreshKeys()
            if ns.Editor and ns.Editor.RefreshSeqList and SeqCastEditor and SeqCastEditor:IsShown() then
                ns.Editor.RefreshSeqList()
            end
        end
    elseif specTries > 120 then
        self:Hide() -- 兩分鐘還讀不到就放棄（沒有點天賦的角色）
    end
end)
-- 開始等天賦資料；讀到後一定重新套用一次按鍵和面板（就算天賦跟之前一樣）
function ns.WatchSpec()
    specElapsed, specTries = 0, 0
    specWatch.force = true
    specWatch:Show()
end

local core = CreateFrame("Frame")
core:RegisterEvent("ADDON_LOADED")
core:RegisterEvent("PLAYER_LOGIN")
core:RegisterEvent("PLAYER_REGEN_ENABLED")
core:RegisterEvent("PLAYER_TALENT_UPDATE")
core:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
core:RegisterEvent("CHARACTER_POINTS_CHANGED")
core:RegisterEvent("PARTY_MEMBERS_CHANGED")
core:RegisterEvent("RAID_ROSTER_UPDATE")
core:RegisterEvent("PLAYER_ENTERING_WORLD")
core:SetScript("OnEvent", function(self, event, arg1)
    if event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
        if SeqCastDB then ns.ReapplyLast() end
        return
    end
    if event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "CHARACTER_POINTS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        if not SeqCastDB then return end
        -- 換地圖後（或天賦還沒讀到）：等天賦資料到了再完整套用一次按鍵和面板
        if event == "PLAYER_ENTERING_WORLD" or not ns.CurrentSpec() then ns.WatchSpec() end
        ns.ApplyActiveBindings()
        ns.RefreshKeys()
        if ns.Editor and ns.Editor.RefreshSeqList and SeqCastEditor and SeqCastEditor:IsShown() then
            ns.Editor.RefreshSeqList()
        end
        return
    end
    if event == "ADDON_LOADED" and arg1 == ADDON then
        local fresh = (SeqCastDB == nil)
        SeqCastDB = SeqCastDB or {}
        for k, v in pairs(DEFAULTS) do
            if SeqCastDB[k] == nil then
                if type(v) == "table" then
                    SeqCastDB[k] = fresh and DeepCopy(v) or {}
                else
                    SeqCastDB[k] = v
                end
            end
        end
        -- 每個角色自己一套（序列、按鍵、亮燈規則、面板外觀、各項設定）：存在 SeqCastDB.charData[角色 - 伺服器]
        --   同帳號同職業的角色不再共用；第一次登入的角色從目前的設定複製一份開始
        ns.LoadCharData()
        -- 一次性：刪掉舊版自動建立的範例序列 Example（內容沒改過才刪，改過的保留）
        if not SeqCastDB.exampleRemovedV1 then
            local ex = SeqCastDB.seqs and SeqCastDB.seqs.Example
            if ex and ex.text == "@pre\n/startattack [harm,nodead]\n@step\n/cast [harm,nodead] 英勇打擊\n@step\n/cast [harm,nodead] 撕裂\n@step\n/cast [harm,nodead,mod:shift] 雷霆一擊; [harm,nodead] 英勇打擊" then
                SeqCastDB.seqs.Example = nil
            end
            SeqCastDB.exampleRemovedV1 = true
        end
        -- 舊版範本修正：鏡像 → 幻鏡之像；移除佔長度的清除錯誤行（巨集上限 255 位元組）
        -- 舊序列補上職業分組（範本序列用範本的職業）
        SeqCastDB.primaryByClass = SeqCastDB.primaryByClass or {}
        SeqCastDB.interruptByClass = SeqCastDB.interruptByClass or {}
        SeqCastDB.collapsed = SeqCastDB.collapsed or {}
        for name, data in pairs(SeqCastDB.seqs) do
            if data.text then
                data.text = data.text:gsub("%] 鏡像", "] 幻鏡之像"):gsub("\n@post\n/script UIErrorsFrame:Clear%(%)%s*$", "")
            end
            if data.class == nil and not data.classChecked then
                local t = ns.FindTemplate(name)
                if t and t.key == name then data.class = t.class end
                data.classChecked = true
            end
            -- 舊序列補上天賦分組（範本序列用範本的天賦；自訂的維持「所有天賦」）
            if not data.specChecked then
                local t = ns.FindTemplate(name)
                if t and t.key == name then data.spec = t.spec end
                data.specChecked = true
            end
            -- 補上用途（範本序列用範本的用途）
            if not data.roleChecked then
                local t = ns.FindTemplate(name)
                if t and t.key == name then data.role = t.role end
                data.roleChecked = true
            end
        end
        -- 按鍵配置：用現有序列的按鍵補齊（第一次升級時）
        SeqCastDB.keyProfile = SeqCastDB.keyProfile or {}
        for _, data in pairs(SeqCastDB.seqs) do
            if data.role and data.key and not SeqCastDB.keyProfile[data.role] then
                SeqCastDB.keyProfile[data.role] = data.key
            end
        end
        -- 提示規則跟著範本更新（範本改版後不用重新匯入）
        SeqCastDB.dots = SeqCastDB.dots or {}
        for _, t in ipairs(ns.TEMPLATES or {}) do
            if t.dots and SeqCastDB.seqs[t.key] then ns.CopyTemplateDots(t) end
        end
        ns.EnsureInterruptRules()
        -- 一次性：大地之盾、聖光信標、崇聖護盾升級成「上次施放的目標」版本（範本新文字＋亮燈規則）
        if not SeqCastDB.lastV1 then
            for _, key in ipairs({ "ShaES", "PalBeacon", "PalSacred" }) do
                local d, t = SeqCastDB.seqs[key], ns.FindTemplate(key)
                if d and t and not ns.UsesLast(d) then
                    d.text = ns.ResolveText(t.text)
                    SeqCastDB.dots[key] = nil -- 讓下面重新從範本帶入規則
                end
            end
            for _, t in ipairs(ns.TEMPLATES or {}) do
                if t.dots and SeqCastDB.seqs[t.key] then ns.CopyTemplateDots(t) end
            end
            SeqCastDB.lastV1 = true
        end
        -- 一次性：上次目標的技能改成「Shift＋按才換人」（避免滑鼠不小心滑過別人就換對象）
        if not SeqCastDB.lastV2 then
            for _, key in ipairs({ "ShaES", "PalBeacon", "PalSacred" }) do
                local d, t = SeqCastDB.seqs[key], ns.FindTemplate(key)
                if d and t and d.text:find("[@mouseover,help,nodead][@last", 1, true) then
                    d.text = ns.ResolveText(t.text)
                end
            end
            SeqCastDB.lastV2 = true
        end
        -- 一次性：上次目標的技能（大地之盾、信標、崇聖護盾、誤導、嫁禍）改成：
        --   直接按＝上次的人；Shift＋按＝滑鼠指向或目前目標，並記住成新的「上次的人」；右鍵點＝這一次對目前目標（不記住）
        if not SeqCastDB.lastV5 then
            for name, d in pairs(SeqCastDB.seqs) do
                if d.text and d.text:find("@last", 1, true) then
                    d.text = d.text:gsub("%[button:2,@mouseover,help,nodead%]%[button:2,help,nodead%]", "[button:2,help,nodead]")
                end
            end
            -- 用新範本建立的單一技能序列（例如 Sha_974）：換成上次目標的寫法＋亮燈條件
            for name, d in pairs(SeqCastDB.seqs) do
                local t = ns.FindTemplate(name)
                if t and t.lastTarget and d.text and not d.text:find("@last", 1, true) then
                    d.text = ns.ResolveText(t.text)
                    ns.CopyTemplateDots(t)
                end
            end
            SeqCastDB.lastV5 = true
        end
        -- 一次性：「通用」分組（所有職業都顯示）建一個擲骰序列 /roll，圖示用矮人十面骰（物品 36863）
        if not SeqCastDB.rollV1 then
            if not SeqCastDB.seqs.Roll then
                SeqCastDB.seqs.Roll = { text = "@step\n/roll", label = "擲骰（/roll）",
                    icon = (GetItemIcon and GetItemIcon(36863)) or "Interface\\Icons\\INV_Misc_Dice_01", iconFixed = true,
                    classChecked = true, specChecked = true, roleChecked = true }
                ns.ApplySequence("Roll")
            end
            SeqCastDB.rollV1 = true
        end
        -- 一次性：單一技能的範本序列套用預設對象（治療＝滑鼠指向 > 目標 > 自己；傷害＝滑鼠指向的敵人 > 目標；打斷＝專注目標 > 目標）
        --   只改「還是原本 /cast 技能」的序列；自己改過的不動
        if not SeqCastDB.tplCondV1 then
            for name, d in pairs(SeqCastDB.seqs) do
                local t = ns.FindTemplate(name)
                if t and t.key == name and t.spellId and ns.TEMPLATE_COND and ns.TEMPLATE_COND[t.spellId] and d.text then
                    local plain = ns.ResolveText("@step\n/cast {" .. t.spellId .. "}")
                    if strtrim(d.text) == strtrim(plain) then
                        d.text = ns.ResolveText(t.text)
                        ns.ApplySequence(name)
                    end
                end
            end
            SeqCastDB.tplCondV1 = true
        end
        -- 一次性：從新範本匯入的單一技能序列補上「用途」（打斷／觸發／爆發／範圍／回魔）和 debuff 亮燈條件
        if not SeqCastDB.tplRoleV1 then
            for name, d in pairs(SeqCastDB.seqs) do
                local t = ns.FindTemplate(name)
                if t and t.key == name then
                    if t.role and not d.role then d.role = t.role end
                    if t.dots then ns.CopyTemplateDots(t) end
                    if t.interrupt then
                        local by = SeqCastDB.interruptByClass or {}
                        SeqCastDB.interruptByClass = by
                        if not by[t.class] or by[t.class] == "" then ns.SetInterruptSeq(t.key, t.class) end
                    end
                end
            end
            SeqCastDB.tplRoleV1 = true
        end
        -- 一次性：荊棘術改成跟大地之盾一樣（直接按＝上一個人；Shift＝換人並記住；右鍵＝這次對目前目標）
        if not SeqCastDB.lastV6 then
            local t = ns.FindTemplate("Dru_467")
            for name, d in pairs(SeqCastDB.seqs) do
                local tt = ns.FindTemplate(name)
                if tt and tt.key == name and tt.lastTarget and d.text and not d.text:find("@last", 1, true) then
                    d.text = ns.ResolveText(tt.text)
                    ns.CopyTemplateDots(tt)
                    ns.ApplySequence(name)
                end
            end
            -- 舊範本的「荊棘術」序列也一起換
            local old = SeqCastDB.seqs.DruBuffThorns
            if t and old and old.text and not old.text:find("@last", 1, true) then
                old.text = ns.ResolveText(t.text)
                SeqCastDB.dots = SeqCastDB.dots or {}
                SeqCastDB.dots.DruBuffThorns = { all = true, lastTarget = true, lastRefresh = 60 }
                ns.ApplySequence("DruBuffThorns")
            end
            SeqCastDB.lastV6 = true
        end
        -- 一次性：斬殺技能（斬殺、憤怒之錘、擊殺射擊）的序列：目標血量 20% 以下且可用時發亮
        --   只放這一個技能的序列才套用；自己改過亮燈條件的不動
        if not SeqCastDB.execV1 then
            SeqCastDB.dots = SeqCastDB.dots or {}
            for name, d in pairs(SeqCastDB.seqs) do
                local cur = SeqCastDB.dots[name]
                if d.text and not (cur and cur.all) then
                    local _, casts = d.text:gsub("/cast", "")
                    for id in pairs(ns.EXECUTE_SPELLS or {}) do
                        local n = GetSpellInfo(id)
                        if casts == 1 and n and d.text:find(n, 1, true) then
                            SeqCastDB.dots[name] = { hpBelow = 20, readySpell = id }
                        end
                    end
                end
            end
            SeqCastDB.execV1 = true
        end
        -- 一次性：舊範本已刪除，之前用舊範本建立的序列補上原本的名字（不然會顯示成英文代號）
        if not SeqCastDB.oldTplLabelsV1 then
            for k, lbl in pairs(ns.OLD_TEMPLATE_LABELS or {}) do
                local d = SeqCastDB.seqs[k]
                if d and (not d.label or d.label == "") then d.label = lbl end
            end
            SeqCastDB.oldTplLabelsV1 = true
        end
        -- 一次性：上次目標的技能加上「右鍵點面板圖示＝換人」（跟 Shift＋按一樣）
        if not SeqCastDB.lastV3 then
            for _, d in pairs(SeqCastDB.seqs) do
                if d.text and d.text:find("[mod:shift,@mouseover,help,nodead][mod:shift,help,nodead][@last,help,nodead][help,nodead]", 1, true) and not d.text:find("button:2", 1, true) then
                    d.text = d.text:gsub("%[mod:shift,@mouseover,help,nodead%]%[mod:shift,help,nodead%]%[@last",
                        "[button:2,@mouseover,help,nodead][button:2,help,nodead][mod:shift,@mouseover,help,nodead][mod:shift,help,nodead][@last")
                end
            end
            SeqCastDB.lastV3 = true
        end
        -- 一次性：誤導、嫁禍訣竅也改成「上次的目標；右鍵點或 Shift＋按＝換人」
        if not SeqCastDB.lastV4 then
            local NEWP = "[button:2,@mouseover,help,nodead][button:2,help,nodead][mod:shift,@mouseover,help,nodead][mod:shift,help,nodead][@last,help,nodead]"
            for _, pair in ipairs({ { "HunMD", "[@focus,help,nodead][@pet,exists]" }, { "RogTotT", "[@focus,help,nodead][@targettarget,help,nodead]" } }) do
                local d = SeqCastDB.seqs[pair[1]]
                if d and d.text and not d.text:find("@last", 1, true) then
                    local s, e = d.text:find(pair[2], 1, true)
                    if s then d.text = d.text:sub(1, s - 1) .. NEWP .. d.text:sub(s) end
                end
            end
            SeqCastDB.lastV4 = true
        end
        -- 一次性：已經有獵人範圍鍵的，補建獨立的「亂射」序列（不用按 Shift）
        if not SeqCastDB.hunVolleyV1 then
            local t = ns.FindTemplate("HunVolley")
            if SeqCastDB.seqs.HunAOE and not SeqCastDB.seqs.HunVolley and t then
                SeqCastDB.seqs.HunVolley = { text = ns.ResolveText(t.text), class = t.class, role = t.role,
                    key = SeqCastDB.keyProfile and SeqCastDB.keyProfile.aoe2 or nil, panel = true,
                    classChecked = true, specChecked = true, roleChecked = true }
            end
            SeqCastDB.hunVolleyV1 = true
        end
        -- 一次性：射擊獵主序列更新成攻略版（拿掉秘法射擊、加入殺戮命令／沉默射擊）
        if not SeqCastDB.hunMMv3 then
            local d, t = SeqCastDB.seqs.HunMM, ns.FindTemplate("HunMM")
            if d and t then d.text = ns.ResolveText(t.text) end
            SeqCastDB.hunMMv3 = true
        end
        -- 一次性：薩滿的英勇氣概／嗜血術放上按鍵面板（沒有就補建），打首領戰鬥中可用時亮藍光
        if not SeqCastDB.shaLustV1 then
            local t = ns.FindTemplate("ShaLust")
            local d = SeqCastDB.seqs.ShaLust
            if t and not d and (SeqCastDB.seqs.ShaEle or SeqCastDB.seqs.ShaEnh or SeqCastDB.seqs.ShaResto) then
                d = { text = ns.ResolveText(t.text), class = t.class,
                    classChecked = true, specChecked = true, roleChecked = true }
                SeqCastDB.seqs.ShaLust = d
            end
            if d then
                d.panel = true
                SeqCastDB.dots = SeqCastDB.dots or {}
                local cur = SeqCastDB.dots.ShaLust
                if not (cur and cur.all) then
                    SeqCastDB.dots.ShaLust = { all = true, cd = true, combat = true, boss = true, ready = { 32182, 2825 } }
                end
            end
            SeqCastDB.shaLustV1 = true
        end
        -- 一次性：穢邪 DK 主序列改成 天譴打擊 > 血魄打擊 > 符文打擊，死亡纏繞拆成獨立的序列
        if not SeqCastDB.dkUnholyV1 then
            local d, t = SeqCastDB.seqs.DKUnholy, ns.FindTemplate("DKUnholy")
            local coil = GetSpellInfo(47541)
            if d and t and coil and d.text:find(coil, 1, true) then d.text = ns.ResolveText(t.text) end
            local ct = ns.FindTemplate("DKCoil")
            if d and ct and not SeqCastDB.seqs.DKCoil then
                SeqCastDB.seqs.DKCoil = { text = ns.ResolveText(ct.text), class = ct.class, spec = ct.spec, role = ct.role,
                    key = SeqCastDB.keyProfile and SeqCastDB.keyProfile.proc2 or nil, panel = true,
                    classChecked = true, specChecked = true, roleChecked = true }
                SeqCastDB.dots = SeqCastDB.dots or {}
                if not SeqCastDB.dots.DKCoil then SeqCastDB.dots.DKCoil = { all = true, powerAbove = 60 } end
            end
            SeqCastDB.dkUnholyV1 = true
        end
        -- 一次性：已經有 DK 主序列的，補建瘟疫同化、死亡之握（只上面板）
        if not SeqCastDB.dkPestGripV1 then
            if SeqCastDB.seqs.DKFrost or SeqCastDB.seqs.DKUnholy or SeqCastDB.seqs.DKBlood then
                for _, key in ipairs({ "DKPest", "DKGrip" }) do
                    local t = ns.FindTemplate(key)
                    if t and not SeqCastDB.seqs[key] then
                        SeqCastDB.seqs[key] = { text = ns.ResolveText(t.text), class = t.class, panel = true,
                            classChecked = true, specChecked = true, roleChecked = true }
                    end
                end
            end
            SeqCastDB.dkPestGripV1 = true
        end
        -- 一次性：平衡德魯伊的星火術改用「蝕」判斷（月蝕觸發到冷卻結束都亮）
        if not SeqCastDB.druEclipseV1 then
            if SeqCastDB.seqs.DruStarfire then
                SeqCastDB.dots = SeqCastDB.dots or {}
                local cur = SeqCastDB.dots.DruStarfire
                if cur and cur.all then
                    cur.eclipse = "lunar"
                else
                    SeqCastDB.dots.DruStarfire = { all = true, eclipse = "lunar" }
                end
            end
            SeqCastDB.druEclipseV1 = true
        end
        -- 一次性：暗影牧師的暗言術：痛改成「暗影交織 5 層後才上」（跟 WA 一樣）
        if not SeqCastDB.priSwpV1 then
            local cur = SeqCastDB.dots and SeqCastDB.dots.PriSWP
            if SeqCastDB.seqs.PriSWP and not (cur and cur.all) then
                SeqCastDB.dots = SeqCastDB.dots or {}
                SeqCastDB.dots.PriSWP = { all = true, missDebuff = { 589 }, mine = true, hasBuff = { 15258 }, minStacks = 5 }
            end
            SeqCastDB.priSwpV1 = true
        end
        -- 一次性：增強薩滿的「閃電箭（漩渦武器）」改成「我身上有漩渦武器 5 層」才亮
        if not SeqCastDB.shaMaelstromV1 then
            if SeqCastDB.seqs.ShaMaelstrom then
                SeqCastDB.dots = SeqCastDB.dots or {}
                SeqCastDB.dots.ShaMaelstrom = { all = true, hasBuff = { 53817 }, minStacks = 5 }
            end
            SeqCastDB.shaMaelstromV1 = true
        end
        -- 一次性：已經有戰士主序列的，補建破甲攻擊（少於 5 層亮、進度條顯示剩餘時間）
        if not SeqCastDB.warSunderV1 then
            local t = ns.FindTemplate("WarSunder")
            if t and not SeqCastDB.seqs.WarSunder
                and (SeqCastDB.seqs.WarArms or SeqCastDB.seqs.WarFury or SeqCastDB.seqs.WarProt) then
                SeqCastDB.seqs.WarSunder = { text = ns.ResolveText(t.text), class = t.class, role = t.role,
                    key = SeqCastDB.keyProfile and SeqCastDB.keyProfile.extra2 or nil, panel = true,
                    classChecked = true, specChecked = true, roleChecked = true }
                SeqCastDB.dots = SeqCastDB.dots or {}
                SeqCastDB.dots.WarSunder = { all = true, missDebuff = { 7386 }, refresh = 3, debuffStacksBelow = 5 }
            end
            SeqCastDB.warSunderV1 = true
        end
        -- 一次性：已經有聖騎士主序列的，補建通用技能（神聖干涉、制裁之錘、崇聖護盾、聖光閃現、憤怒之錘）
        --   和防護的嘲諷（正義防禦、清算聖禦），都只上面板（不綁鍵，直接點）
        if not SeqCastDB.palUtilV1 and ns.PAL_UTIL then
            local U = ns.PAL_UTIL
            for spec, main in pairs({ [1] = "PalHoly", [2] = "PalProt", [3] = "PalRet" }) do
                if SeqCastDB.seqs[main] then
                    local keys = {}
                    for _, k in ipairs(U.common) do keys[#keys + 1] = k end
                    for _, k in ipairs(U.spec[spec] or {}) do keys[#keys + 1] = k end
                    for _, key in ipairs(keys) do
                        local t = ns.FindTemplate(key)
                        if t and not SeqCastDB.seqs[key] then
                            SeqCastDB.seqs[key] = { text = ns.ResolveText(t.text), class = t.class, spec = t.spec,
                                role = t.role, panel = true, classChecked = true, specChecked = true, roleChecked = true }
                        end
                    end
                    SeqCastDB.dots = SeqCastDB.dots or {}
                    for _, r in ipairs(U.rules[spec] or {}) do
                        local cur = SeqCastDB.dots[r.seq]
                        if not (cur and cur.all) then
                            local c = {}
                            for k, v in pairs(r) do if k ~= "seq" then c[k] = v end end
                            SeqCastDB.dots[r.seq] = c
                        end
                    end
                end
            end
            SeqCastDB.palUtilV1 = true
        end
        -- 配置檔不分帳號：同步工具收集到的所有帳號的配置（SeqCastShared）合併進來
        --   同名的以存檔時間最新的為準；這個帳號沒有的直接加進來
        if type(SeqCastShared) == "table" then
            SeqCastDB.profiles = SeqCastDB.profiles or {}
            local merged = 0
            for _, db in pairs(SeqCastShared) do
                for name, prof in pairs(type(db) == "table" and db.profiles or {}) do
                    if type(prof) == "table" and prof.text then
                        local mine = SeqCastDB.profiles[name]
                        if not mine or (prof.time or "") > (mine.time or "") then
                            SeqCastDB.profiles[name] = { text = prof.text, time = prof.time, count = prof.count }
                            merged = merged + 1
                        end
                    end
                end
            end
            if merged > 0 then Print(format("已從其他帳號同步 %d 個配置（同名的用最新存的）。", merged)) end
        end        -- 一次性：已經有主序列的，補建職業通用技能（牧師的治療、獵人的陷阱…；見 Templates 的 ns.CLASS_UTIL）
        for _, U in ipairs(ns.CLASS_UTIL or {}) do
            if not SeqCastDB[U.flag] then
                for spec, main in pairs(U.mains) do
                    if SeqCastDB.seqs[main] then
                        local keys = {}
                        for _, k in ipairs(U.common or {}) do keys[#keys + 1] = k end
                        for _, k in ipairs(U.spec and U.spec[spec] or {}) do keys[#keys + 1] = k end
                        for _, key in ipairs(keys) do
                            local tt = ns.FindTemplate(key)
                            local ok = tt and not SeqCastDB.seqs[key]
                            -- 天賦技能沒學會就不建（例如絕望禱言）
                            if ok and tt.needSpell and tt.class == ns.MyClass() then
                                local n = GetSpellInfo(tt.needSpell)
                                ok = n and GetSpellInfo(n) and true or false
                            end
                            if ok then
                                SeqCastDB.seqs[key] = { text = ns.ResolveText(tt.text), class = tt.class, spec = tt.spec,
                                    role = tt.role, panel = true, classChecked = true, specChecked = true, roleChecked = true }
                            end
                        end
                    end
                end
                SeqCastDB[U.flag] = true
            end
        end
        -- 一次性：「換技能：放出才換」按鈕拿掉了，改成每一步自己標 @confirm
        --   原本整個序列是放出才換的 → 每一步都改成 @confirm（效果一樣），模式回到一般
        if not SeqCastDB.seqModeV2 then
            for _, d in pairs(SeqCastDB.seqs) do
                if d.mode == "seq" and type(d.text) == "string" then
                    local text = d.text:gsub("\r", "")
                    if text:find("@step") or text:find("@pre") or text:find("@post") then
                        text = text:gsub("@step", "@confirm")
                    elseif not (text:find("#show") or text:find("/castsequence") or text:find("/castrandom")) then
                        local out = {}
                        for line in (text .. "\n"):gmatch("(.-)\n") do
                            line = trim(line)
                            if line ~= "" then out[#out + 1] = "@confirm\n" .. line end
                        end
                        text = table.concat(out, "\n")
                    end
                    d.text = text
                    d.mode = nil
                end
            end
            SeqCastDB.seqModeV2 = true
        end        -- 一次性：「上浮動」改成預設開啟；之前自動設成不上浮動的改回預設
        if not SeqCastDB.panelDefaultV1 then
            for _, d in pairs(SeqCastDB.seqs) do
                if d.panel == false then d.panel = nil end
            end
            SeqCastDB.panelDefaultV1 = true
        end        -- 一次性：英勇打擊不再是戰士通用，歸到狂怒（每個天賦的輸出循環不同）
        if not SeqCastDB.warHSV1 then
            local d = SeqCastDB.seqs.WarHS
            if d and (d.class == nil or d.class == "WARRIOR") and not d.spec then d.spec = 2 end
            SeqCastDB.warHSV1 = true
        end
        -- 一次性：已經有戰士主序列的，補建通用面板技能（魯莽＋狂暴之怒、血性狂暴、斷筋、英勇投擲）
        --         狂怒另外補建英勇烈怒、衝鋒（戰鬥→衝鋒→狂暴，放出才換）
        if not SeqCastDB.warPanelV1 then
            local s = SeqCastDB.seqs
            local keys = {}
            if s.WarArms or s.WarFury or s.WarProt then
                keys = { "WarReckBR", "WarBloodrage", "WarHamstring", "WarHThrow" }
                if s.WarFury then
                    keys[#keys + 1] = "WarHeroicFury"
                    keys[#keys + 1] = "WarFuryCharge"
                end
            end
            for _, key in ipairs(keys) do
                local t = ns.FindTemplate(key)
                if t and not s[key] then
                    s[key] = { text = ns.ResolveText(t.text), class = t.class, spec = t.spec, panel = true, mode = t.mode,
                        classChecked = true, specChecked = true, roleChecked = true }
                end
            end
            if s.WarReckBR then
                SeqCastDB.dots = SeqCastDB.dots or {}
                if not SeqCastDB.dots.WarReckBR then
                    SeqCastDB.dots.WarReckBR = { all = true, cd = true, ready = 1719, combat = true, boss = true }
                end
            end
            SeqCastDB.warPanelV1 = true
        end
        -- 一次性：盜賊的嫁禍訣竅跟誤導一樣放上面板、戰鬥中可用時亮藍光
        if not SeqCastDB.rogTotTV1 then
            local d = SeqCastDB.seqs.RogTotT
            if d then
                d.panel = true
                SeqCastDB.dots = SeqCastDB.dots or {}
                local cur = SeqCastDB.dots.RogTotT
                if not (cur and cur.all) then
                    SeqCastDB.dots.RogTotT = { all = true, cd = true, ready = 57934, combat = true }
                end
            end
            SeqCastDB.rogTotTV1 = true
        end
        -- 一次性：畫面中央的觸發大圖示、警示橫幅改成預設關閉（之後可在「警示」分頁打開）
        if not SeqCastDB.centerOffV1 then
            SeqCastDB.procCenter = false
            SeqCastDB.showAlertFrame = false
            SeqCastDB.centerOffV1 = true
        end
        -- 一次性：改回預設打開（畫面中央的觸發大圖示、警示橫幅）；新帳號也是打開
        if not SeqCastDB.centerOnV2 then
            SeqCastDB.procCenter = true
            SeqCastDB.showAlertFrame = true
            SeqCastDB.centerOnV2 = true
        end
        -- 上一版曾拿掉神性祈求的「魔力 70%」條件，這裡還原（只在被拿掉過時處理一次）
        if SeqCastDB.pleaFix then
            local r = SeqCastDB.dots.PalPlea
            if r and not r.manaBelow then r.manaBelow = 70 end
            SeqCastDB.pleaFix = nil
        end
        -- 舊的全域主序列／打斷序列搬到對應職業
        for _, field in ipairs({ { "primarySeq", "primaryByClass" }, { "interruptSeq", "interruptByClass" } }) do
            local s = SeqCastDB[field[1]]
            local d = s and s ~= "" and SeqCastDB.seqs[s]
            if d and d.class and not SeqCastDB[field[2]][d.class] then
                SeqCastDB[field[2]][d.class] = s
            end
        end
        ns.Alerts.Init()
    elseif event == "PLAYER_LOGIN" then
        if ns.charDataNew then
            Print("SeqCast 現在每個角色各自一套設定；這隻角色第一次使用，已從目前的設定複製一份。")
        end
        for name in pairs(SeqCastDB.seqs) do ns.ApplySequence(name) end
        ns.EnsureDefaultProcs()
        ns.EnsureBindings()
        ns.WatchSpec() -- 天賦資料晚到時，讀到後再套用一次
        ns.ApplyErrorMute()
    elseif event == "PLAYER_REGEN_ENABLED" then
        for name in pairs(pending) do ns.ApplySequence(name) end
        if SeqCastDB.resetOnCombatEnd then ns.ResetSteps() end
        if ns.HasPendingBind() then ns.ApplyActiveBindings() end
    end
end)

------------------------------------------------------------
-- 指令
------------------------------------------------------------
local function OnOff(v, key, label)
    v = (v or ""):lower()
    if v == "on" then SeqCastDB[key] = true
    elseif v == "off" then SeqCastDB[key] = false
    else SeqCastDB[key] = not SeqCastDB[key] end
    Print(label .. "：" .. (SeqCastDB[key] and "|cff00ff00開|r" or "|cffff0000關|r"))
end

local function Help()
    Print("指令：")
    Print("  /sc                    開啟主介面（也可點小地圖按鈕）")
    Print("  /sc minimap            顯示/隱藏小地圖按鈕")
    Print("  /sc keys               顯示/隱藏按鍵面板")
    Print("  /sc bigicon            顯示/隱藏畫面中央的觸發大圖示（預設關）")
    Print("  /sc banner             顯示/隱藏畫面中央的警示橫幅（預設關）")
    Print("  /sc list               列出序列")
    Print("  /sc template [名稱]    列出／匯入內建範本（例如 MageFire）")
    Print("  /sc bind <名稱> <按鍵> 綁定按鍵（例如 /sc bind MageFire F）")
    Print("  /sc reset              序列回到第 1 步")
    Print("  /sc debug [名稱]       診斷序列（找出錯誤的技能名稱）；/sc debug on|off 按鍵追蹤")
    Print("  /sc msg               開啟 SeqCast 訊息紀錄視窗")
    Print("  /sc keycheck          按鍵沒反應時打這個：列出是誰攔住鍵盤（/reload 後跟我說看紀錄）")
    Print("  /sc id [on|off]        滑鼠提示顯示物品／技能／增益／NPC 的 ID（技能附 SC 寫法 {ID}）")
    Print("  /sc lag [clear]        遊戲卡一下時打這個：列出每次卡住的原因（/reload 後跟我說看紀錄）")
    Print("  /sc log [關鍵字|clear] 顯示最近看到的怪物技能（含ID）")
    Print("  /sc alert add <技能名稱或ID> <提示文字>   新增警示（名稱有空白請用 \"\" 包起來）")
    Print("  /sc alert del <技能>   刪除警示   /sc alert mute <技能> 切換音效")
    Print("  /sc alert list         列出警示")
    Print("  /sc target|focus [on|off]  目標/專注施法提示")
    Print("  /sc sound [on|off]     可打斷技能音效")
    Print("  /sc combatreset [on|off]  脫離戰鬥時重置序列")
    Print("  /sc dbm [on|off]       DBM 聯動（/sc dbm help 看更多）")
    Print("  /sc unlock | lock      移動警示框   /sc scale <0.5-2>   /sc test")
end

SLASH_SEQCAST1 = "/seqcast"
SLASH_SEQCAST2 = "/sc"
SlashCmdList.SEQCAST = function(msg)
    msg = trim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "" or cmd == "edit" then
        ns.Editor.Toggle()
    elseif cmd == "list" then
        local any = false
        for name, data in pairs(SeqCastDB.seqs) do
            any = true
            Print(format("%s（%d 步）  /click %s%s", name, #ns.ParseSequence(data.text).steps, PREFIX, name))
        end
        if not any then Print("還沒有任何序列，輸入 /sc 建立。") end
    elseif cmd == "macro" then
        ns.CreateMacroFor(rest)
    elseif cmd == "reset" then
        ns.ResetSteps()
        Print("序列已重置。")
    elseif cmd == "mem" then
        ns.AddonUsage()
    elseif cmd == "id" then
        ns.ToggleTipIds(rest:lower())
    elseif cmd == "lag" then
        ns.LagReport(rest:lower())
    elseif cmd == "keycheck" then
        ns.KeyCheck()
    elseif cmd == "log" then
        if rest:lower() == "clear" then
            wipe(SeqCastDB.log)
            Print("技能紀錄已清除。")
        else
            ns.Alerts.PrintLog(rest)
        end
    elseif cmd == "alert" then
        ns.Alerts.Command(rest)
    elseif cmd == "why" then
        if ns.Keys and ns.Keys.Explain then ns.Keys.Explain(rest) end
    elseif cmd == "bind" then
        local name, key = rest:match("^(%S+)%s*(%S*)$")
        if not name then
            Print("用法：/sc bind <序列名稱> <按鍵>，例如 /sc bind MageFire F（不填按鍵＝解除）")
        else
            ns.BindSequenceKey(name, key ~= "" and key:upper() or nil)
        end
    elseif cmd == "debug" then
        if rest:lower() == "on" or rest:lower() == "off" then
            SeqCastDB.debug = (rest:lower() == "on")
            Print("按鍵追蹤：" .. (SeqCastDB.debug and "開（每按一次會在聊天框顯示執行內容；輸入 /sc msg 可以開視窗看）" or "關"))
        else
            ns.Diagnose(rest)
        end
    elseif cmd == "msg" then
        ns.ShowLog()
    elseif cmd == "template" then
        local key, force = rest:match("^(%S*)%s*(%S*)")
        if key == "" then
            -- 只列自己職業的（全部職業加起來有好幾百個）
            for _, t in ipairs(ns.TEMPLATES or {}) do
                if t.class == ns.MyClass() then Print(format("%s  －  %s（%s）", t.key, t.title, t.group or "")) end
            end
            Print("匯入：/sc template <名稱>（已存在要覆蓋請加 force）")
        elseif ns.ImportTemplate(key, force:lower() == "force") == "exists" then
            Print("已有同名序列，若要覆蓋：/sc template " .. key .. " force")
        end
    elseif cmd == "clip" then
        if ns.Keys and ns.Keys.ClipTest then ns.Keys.ClipTest() end
    elseif cmd == "bigicon" then
        SeqCastDB.procCenter = not SeqCastDB.procCenter
        Print("畫面中央觸發大圖示：" .. (SeqCastDB.procCenter and "顯示" or "隱藏（只用按鍵面板提示）"))
    elseif cmd == "arrange" or cmd == "排列" then
        if SeqCastArrange then SeqCastArrange:Show() end
    elseif cmd == "panel" then
        if ns.Keys and ns.Keys.PanelDebug then
            ns.Keys.Refresh()
            ns.Keys.PanelDebug()
        end
    elseif cmd == "panelclick" then
        SeqCastDB.panelClick = (SeqCastDB.panelClick == false)
        ns.RefreshKeys()
        Print("按鍵面板點擊施放：" .. (SeqCastDB.panelClick and "開（可以點圖示施放）" or "關（只當提示）") ..
            (InCombatLockdown() and "（脫離戰鬥後生效）" or ""))
    elseif cmd == "banner" then
        SeqCastDB.showAlertFrame = not SeqCastDB.showAlertFrame
        Print("畫面中央警示橫幅：" .. (SeqCastDB.showAlertFrame and "顯示" or "隱藏"))
    elseif cmd == "keys" then
        local arg = rest:lower()
        if arg == "off" then
            SeqCastDB.keyPanel = false
            ns.RefreshKeys()
            Print("按鍵面板：隱藏（/sc keys 再打開）")
            return
        end
        SeqCastDB.keyPanel = true
        if not ns.Keys then
            Print("|cffff2020按鍵面板模組（Keys.lua）沒有載入|r：請「完全關閉遊戲再開」，新增的檔案 /reload 可能讀不到。")
            return
        end
        if arg == "reset" then
            SeqCastDB.keyPanelPos, SeqCastDB.keyPanelScale = nil, nil
            SeqCastKeyPanel:SetScale(1)
            SeqCastKeyPanel:ClearAllPoints()
            SeqCastKeyPanel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
        local ok, err = pcall(ns.Keys.Refresh)
        if not ok then
            Print("|cffff2020按鍵面板錯誤：|r" .. tostring(err))
            return
        end
        local p = SeqCastKeyPanel
        local n = 0
        for _, d in pairs(SeqCastDB.seqs) do if d.key then n = n + 1 end end
        Print(format("按鍵面板：%s，%d 個已綁定序列，大小 %.1f，位置 %s",
            p:IsShown() and "|cff00ff00顯示中|r" or "|cffff2020未顯示|r", n, p:GetScale(),
            p:GetLeft() and format("(%d, %d)", p:GetLeft(), p:GetTop()) or "未知"))
        Print("看不到的話輸入 /sc keys reset 把它移到畫面正中央。")
    elseif cmd == "minimap" then
        SeqCastDB.minimapHide = not SeqCastDB.minimapHide
        ns.Editor.UpdateMinimap()
    elseif cmd == "dbm" then
        ns.DBM.Command(rest)
    elseif cmd == "target" then
        OnOff(rest, "showTargetCasts", "目標施法提示")
    elseif cmd == "focus" then
        OnOff(rest, "showFocusCasts", "專注施法提示")
    elseif cmd == "sound" then
        OnOff(rest, "interruptSound", "可打斷音效")
    elseif cmd == "combatreset" then
        OnOff(rest, "resetOnCombatEnd", "脫離戰鬥重置序列")
    elseif cmd == "unlock" then
        ns.Alerts.SetLocked(false)
    elseif cmd == "lock" then
        ns.Alerts.SetLocked(true)
    elseif cmd == "scale" then
        local s = tonumber(rest)
        if s and s >= 0.5 and s <= 2 then
            SeqCastDB.scale = s
            ns.Alerts.ApplyScale()
        else
            Print("用法：/sc scale 1.2")
        end
    elseif cmd == "test" then
        ns.Alerts.Test()
    else
        Help()
    end
end
------------------------------------------------------------
-- 訊息紀錄視窗（/sc log）：聊天框的字不能複製，這裡是一個文字框，Ctrl+A 全選、Ctrl+C 複製
------------------------------------------------------------
function ns.ShowLog()
    local f = ns.LogFrame
    if not f then
        f = CreateFrame("Frame", "SeqCastLogFrame", UIParent)
        f:SetWidth(620)
        f:SetHeight(420)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropColor(0, 0, 0, 0.92)
        tinsert(UISpecialFrames, "SeqCastLogFrame")
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText("SeqCast 訊息紀錄　（點文字框 → Ctrl+A 全選 → Ctrl+C 複製）")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)
        local sf = CreateFrame("ScrollFrame", "SeqCastLogScroll", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 12, -32)
        sf:SetPoint("BOTTOMRIGHT", -32, 40)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(570)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnTextChanged", function(self, user) if user then f.Refresh() end end) -- 只能看不能改
        sf:SetScrollChild(eb)
        f.eb = eb
        local function Btn(text, x, fn)
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetWidth(110)
            b:SetHeight(22)
            b:SetPoint("BOTTOMLEFT", x, 10)
            b:SetText(text)
            b:SetScript("OnClick", fn)
        end
        Btn("全選", 12, function() eb:SetFocus() eb:HighlightText() end)
        Btn("清除紀錄", 128, function() wipe(ns.LogLines) f.Refresh() end)
        Btn(SeqCastDB.debug and "關閉按鍵追蹤" or "開啟按鍵追蹤", 244, function(self)
            SeqCastDB.debug = not SeqCastDB.debug
            self:SetText(SeqCastDB.debug and "關閉按鍵追蹤" or "開啟按鍵追蹤")
            Print("按鍵追蹤：" .. (SeqCastDB.debug and "開" or "關"))
        end)
        f.Refresh = function()
            eb:SetText(table.concat(ns.LogLines, "\n"))
            sf:UpdateScrollChildRect()
            sf:SetVerticalScroll(sf:GetVerticalScrollRange())
        end
        ns.LogFrame = f
    end
    f:Show()
    f.Refresh()
    f.eb:SetFocus()
    f.eb:HighlightText()
end
-- 訊息紀錄存進存檔（遊戲的剪貼簿會把中文變亂碼）：/reload 或登出時寫進 SavedVariables\SeqCast.lua 的 lastLog
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function()
        if SeqCastDB and ns.SaveCharData then ns.SaveCharData() end
        if SeqCastDB and #ns.LogLines > 0 then
            SeqCastDB.lastLog = {}
            for i, l in ipairs(ns.LogLines) do SeqCastDB.lastLog[i] = l end
        end
    end)
end
------------------------------------------------------------
-- 按鍵沒反應時的檢查（/sc keycheck）：誰拿著鍵盤、序列按鍵目前綁到哪裡
------------------------------------------------------------
function ns.KeyCheck()
    Print("===== 按鍵檢查 =====")
    local fo = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    Print("輸入框焦點：" .. (fo and (fo:GetName() or "（沒名字的輸入框）") or "沒有"))
    Print("戰鬥中：" .. (InCombatLockdown() and "是" or "否") .. "；載具狀態：" ..
        tostring(SeqCastBindOwner and SeqCastBindOwner:GetAttribute("state-seqvehicle")) ..
        "；綁定數：" .. tostring(SeqCastBindOwner and SeqCastBindOwner:GetAttribute("bcount")))
    -- 正在攔鍵盤的框架（看得到、而且開了鍵盤輸入）
    local n = 0
    local f = EnumerateFrames()
    while f do
        local ok, on = pcall(function() return f:IsVisible() and f.IsKeyboardEnabled and f:IsKeyboardEnabled() end)
        if ok and on and f:GetObjectType() ~= "EditBox" then
            n = n + 1
            if n <= 15 then
                local parent = f:GetParent()
                Print(format("  攔鍵盤：%s（上層 %s）", f:GetName() or tostring(f),
                    parent and (parent:GetName() or "沒名字") or "無"))
            end
        end
        f = EnumerateFrames(f)
    end
    Print("攔鍵盤的框架：" .. n .. " 個")
    -- 序列按鍵現在綁到什麼
    for name, d in pairs(SeqCastDB.seqs) do
        if d.key and ns.SeqIsActive(name) then
            local ok, act = pcall(GetBindingAction, d.key, true)
            Print(format("  %s → %s：%s", ns.SequenceLabel(name), d.key, ok and tostring(act) or "?"))
        end
    end
    Print("===== 檢查結束（/reload 後就能讓 Claude 看紀錄）=====")
end
-- 「介面功能因插件而失效」：記下是哪個插件、呼叫了什麼（存進訊息紀錄，/reload 後可以看）
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("ADDON_ACTION_BLOCKED")
    f:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    f:SetScript("OnEvent", function(self, event, addon, func)
        Print(format("被遊戲擋下：插件「%s」呼叫 %s（%s，%s）", tostring(addon), tostring(func),
            event == "ADDON_ACTION_FORBIDDEN" and "禁止" or "戰鬥中受限", InCombatLockdown() and "戰鬥中" or "非戰鬥"))
        if debugstack then
            for line in (debugstack(2, 6, 0) or ""):gmatch("[^\n]+") do Print("    " .. line) end
        end
    end)
end
------------------------------------------------------------
-- 插件資源用量（/sc mem）：記憶體前 15 名；有開 CPU 統計（/console scriptProfile 1 後 /reload）時也列 CPU
------------------------------------------------------------
function ns.AddonUsage()
    UpdateAddOnMemoryUsage()
    local cpuOn = GetCVar("scriptProfile") == "1"
    if cpuOn then UpdateAddOnCPUUsage() end
    local rows, total = {}, 0
    for i = 1, GetNumAddOns() do
        if IsAddOnLoaded(i) then
            local mem = GetAddOnMemoryUsage(i)
            total = total + mem
            rows[#rows + 1] = { name = GetAddOnInfo(i), mem = mem, cpu = cpuOn and GetAddOnCPUUsage(i) or 0 }
        end
    end
    table.sort(rows, function(a, b)
        if cpuOn then return a.cpu > b.cpu end
        return a.mem > b.mem
    end)
    Print(format("===== 插件資源（已載入 %d 個，記憶體共 %.1f MB）=====", #rows, total / 1024))
    for i = 1, math.min(15, #rows) do
        local r = rows[i]
        Print(format("%2d. %-24s %7.1f MB%s", i, r.name, r.mem / 1024,
            cpuOn and format("   CPU %.0f 毫秒", r.cpu) or ""))
    end
    if not cpuOn then Print("（要看 CPU：輸入 /console scriptProfile 1 再 /reload，玩一陣子後打 /sc mem；看完記得 /console scriptProfile 0 再 /reload）") end
end
------------------------------------------------------------
-- 卡頓偵測（/sc lag）：畫面停住超過 0.3 秒就記下來（存在 SeqCastDB.lagLog，/reload 後 Claude 也看得到）
--   記：卡多久、戰鬥中與否、地點、那一格處理了哪些事件（最多的前 6 個）、
--       記憶體有沒有突然變少（＝遊戲在清記憶體）、有開 CPU 統計時哪幾個插件用最多
--   切換地圖的讀取畫面不算
------------------------------------------------------------
do
    local LIMIT = 0.3
    local evFrame = {}
    local loading = false
    local started = GetTime()
    local memLast = collectgarbage("count")
    local cpuSnap, cpuSnapT = nil, 0
    -- 卡住前剛做了什麼：最近打的指令、剛打開的視窗（每秒記一次目前開著的視窗）
    local lastCmd, lastCmdT = nil, 0
    hooksecurefunc("ChatEdit_SendText", function(eb)
        local s = eb and eb.GetText and eb:GetText()
        if s and s:sub(1, 1) == "/" then lastCmd, lastCmdT = s:sub(1, 40), GetTime() end
    end)
    local shownPrev, shownT = {}, 0
    local function ShownNow()
        local t = {}
        local kids = { UIParent:GetChildren() }
        for i = 1, #kids do
            local k = kids[i]
            local n = k:GetName()
            if n and k:IsShown() then t[n] = true end
        end
        return t
    end
    local lastPrint = 0
    local profOn = GetCVar("scriptProfile") == "1"   -- 改了要 /reload 才生效，所以讀一次就好

    local ef = CreateFrame("Frame")
    ef:RegisterAllEvents()
    ef:SetScript("OnEvent", function(_, e)
        evFrame[e] = (evFrame[e] or 0) + 1
        if e == "PLAYER_ENTERING_WORLD" or e == "PLAYER_LEAVING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then loading = true end
    end)

    -- 每個插件的記憶體（KB）：卡住時跟上一次比，增加最多的就是產生最多暫存資料（垃圾）的插件
    --   UpdateAddOnMemoryUsage 本身要花一點時間，所以只在已經卡住的那一刻、和登入 20 秒後各做一次
    local memSnap
    local function MemTable()
        UpdateAddOnMemoryUsage()
        local t = {}
        for i = 1, GetNumAddOns() do
            if IsAddOnLoaded(i) then t[GetAddOnInfo(i)] = GetAddOnMemoryUsage(i) end
        end
        return t
    end
    local function MemGrowth()
        local now = MemTable()
        local s = ""
        if memSnap then
            local rows = {}
            for n, v in pairs(now) do
                local d = v - (memSnap[n] or v)
                if d > 100 then rows[#rows + 1] = { n, d } end
            end
            table.sort(rows, function(a, b) return a[2] > b[2] end)
            local parts = {}
            for i = 1, math.min(4, #rows) do parts[#parts + 1] = format("%s +%.1fMB", rows[i][1], rows[i][2] / 1024) end
            if #parts > 0 then s = "　記憶體增加：" .. table.concat(parts, "、") end
        end
        memSnap = now
        return s
    end

    local function CPUTable()
        UpdateAddOnCPUUsage()
        local t = {}
        for i = 1, GetNumAddOns() do
            if IsAddOnLoaded(i) then t[GetAddOnInfo(i)] = GetAddOnCPUUsage(i) end
        end
        return t
    end

    local function Record(el, memBefore, memNow)
        local db = SeqCastDB
        if type(db) ~= "table" then return end
        db.lagLog = db.lagLog or {}
        -- 事件前 6 名
        local evs = {}
        for e, c in pairs(evFrame) do evs[#evs + 1] = { e, c } end
        table.sort(evs, function(a, b) return a[2] > b[2] end)
        local es = {}
        for i = 1, math.min(6, #evs) do es[#es + 1] = evs[i][1] .. "×" .. evs[i][2] end
        -- CPU 前 4 名（要開 scriptProfile）
        local cs = ""
        if profOn and cpuSnap then
            local now, rows = CPUTable(), {}
            for n, v in pairs(now) do rows[#rows + 1] = { n, v - (cpuSnap[n] or 0) } end
            table.sort(rows, function(a, b) return a[2] > b[2] end)
            local parts = {}
            for i = 1, math.min(4, #rows) do parts[#parts + 1] = format("%s %.0fms", rows[i][1], rows[i][2]) end
            cs = "　CPU：" .. table.concat(parts, "、")
            cpuSnap, cpuSnapT = now, GetTime()
        end
        local gc = (memBefore - memNow) > 2048 and format("　清記憶體 %.1fMB", (memBefore - memNow) / 1024) or ""
        local opened = {}
        for nm in pairs(ShownNow()) do
            if not shownPrev[nm] and #opened < 5 then opened[#opened + 1] = nm end
        end
        local extra = ""
        if #opened > 0 then extra = extra .. "　剛打開：" .. table.concat(opened, "、") end
        if lastCmd and GetTime() - lastCmdT < 5 then extra = extra .. "　剛打指令：" .. lastCmd end
        local mg = ""
        local okm, res = pcall(MemGrowth)
        if okm then mg = res end
        local line = format("%s 卡 %.2f 秒　%s　%s　記憶體 %.0fMB%s　事件：%s%s%s%s",
            date("%m-%d %H:%M:%S"), el, InCombatLockdown() and "戰鬥中" or "非戰鬥",
            GetRealZoneText() or "?", memNow / 1024, gc,
            #es > 0 and table.concat(es, "、") or "（沒有）", extra, cs, mg)
        table.insert(db.lagLog, line)
        while #db.lagLog > 60 do table.remove(db.lagLog, 1) end
        if GetTime() - lastPrint > 30 then
            lastPrint = GetTime()
            DEFAULT_CHAT_FRAME:AddMessage(format("|cff888888SeqCast：剛剛卡了 %.2f 秒（/sc lag 看原因）|r", el))
        end
    end

    ef:SetScript("OnUpdate", function(_, el)
        local memNow = collectgarbage("count")
        if el > LIMIT and not loading and GetTime() - started > 15 then
            pcall(Record, el, memLast, memNow)
        end
        loading = false
        memLast = memNow
        wipe(evFrame)
        if not memSnap and GetTime() - started > 20 then pcall(function() memSnap = MemTable() end) end
        if GetTime() - shownT > 1 then shownPrev, shownT = ShownNow(), GetTime() end
        if profOn and GetTime() - cpuSnapT > 0.5 then
            cpuSnap, cpuSnapT = CPUTable(), GetTime()
        end
    end)

    function ns.LagReport(arg)
        local db = SeqCastDB
        if arg == "clear" then
            if db then db.lagLog = {} end
            Print("卡頓紀錄已清除。")
            return
        end
        local log = db and db.lagLog or {}
        Print(format("===== 卡頓紀錄（最近 %d 筆，超過 %.1f 秒才記）=====", #log, LIMIT))
        for i = math.max(1, #log - 14), #log do Print(log[i]) end
        if #log == 0 then Print("還沒有紀錄。") end
        Print("看法：「記憶體增加」排第一的插件＝從上次卡住到現在產生最多暫存資料的（常常就是元兇）；有「清記憶體」＝插件產生太多暫存資料；事件很多（例如 COMBAT_LOG_EVENT_UNFILTERED、UNIT_AURA、BAG_UPDATE）＝那類事件的處理太慢；" ..
            "事件很少又沒清記憶體＝通常是遊戲本身在讀取模型、材質或網路延遲，不是插件。")
        if GetCVar("scriptProfile") ~= "1" then
            Print("想知道是哪個插件：/console scriptProfile 1 再 /reload，等卡幾次後 /sc lag；查完記得 /console scriptProfile 0 再 /reload（開著會變慢）。")
        end
    end
end
------------------------------------------------------------
-- 滑鼠提示顯示 ID（/sc id 開關，預設開）：物品、技能、增益／減益、NPC、任務、成就
--   技能另外顯示 SC 的寫法 {ID}（例如 /cast {403}），寫序列時直接照抄
------------------------------------------------------------
do
    local function On() return not (SeqCastDB and SeqCastDB.tipIds == false) end
    local function Add(tt, label, id, sc)
        id = tonumber(id)
        if not (id and id > 0 and On()) then return end
        tt.scIdDone = tt.scIdDone or {}
        local k = label .. id
        if tt.scIdDone[k] then return end
        tt.scIdDone[k] = true
        tt:AddLine(format("|cff66bbff%s|r %d%s", label, id, sc and ("　|cff888888SC 寫法 {" .. id .. "}|r") or ""), 1, 1, 1)
        tt:Show()
    end
    local function SpellFromLink(link) return link and link:match("spell:(%d+)") end
    local function SpellFromName(name) return name and SpellFromLink(GetSpellLink(name)) end
    local function SafeHook(tt, method, fn)
        if tt[method] then pcall(hooksecurefunc, tt, method, fn) end
    end

    local function Hook(tt)
        if not tt then return end
        tt:HookScript("OnTooltipCleared", function(self) if self.scIdDone then wipe(self.scIdDone) end end)
        tt:HookScript("OnTooltipSetItem", function(self)
            local _, link = self:GetItem()
            Add(self, "物品ID", link and link:match("item:(%d+)"))
        end)
        tt:HookScript("OnTooltipSetUnit", function(self)
            local _, unit = self:GetUnit()
            local guid = unit and UnitGUID(unit)
            if guid and not UnitIsPlayer(unit) then
                local t = tonumber(guid:sub(5, 5), 16)
                if t and (t % 8 == 3 or t % 8 == 5) then Add(self, "NPC ID", tonumber(guid:sub(9, 12), 16)) end
            end
        end)
        SafeHook(tt, "SetHyperlink", function(self, link)
            if type(link) ~= "string" then return end
            Add(self, "技能ID", link:match("spell:(%d+)") or link:match("enchant:(%d+)"), true)
            Add(self, "任務ID", link:match("quest:(%d+)"))
            Add(self, "成就ID", link:match("achievement:(%d+)"))
        end)
        SafeHook(tt, "SetSpell", function(self, idx, book)
            Add(self, "技能ID", SpellFromLink(GetSpellLink(idx, book)), true)
        end)
        SafeHook(tt, "SetAction", function(self, slot)
            local kind, id, _, gid = GetActionInfo(slot)
            if kind == "spell" then
                local sid = tonumber(gid)
                if not sid then sid = SpellFromName((self:GetSpell())) end
                Add(self, "技能ID", sid, true)
            elseif kind == "macro" then
                Add(self, "技能ID", SpellFromName((GetMacroSpell(id))), true)
            end
        end)
        local function aura(fn)
            return function(self, unit, i, filter)
                Add(self, "增益／減益ID", select(11, fn(unit, i, filter)), true)
            end
        end
        SafeHook(tt, "SetUnitAura", aura(UnitAura))
        SafeHook(tt, "SetUnitBuff", aura(UnitBuff))
        SafeHook(tt, "SetUnitDebuff", aura(UnitDebuff))
        SafeHook(tt, "SetShapeshift", function(self, i)
            local _, name = GetShapeshiftFormInfo(i)
            Add(self, "技能ID", SpellFromName(name), true)
        end)
        SafeHook(tt, "SetPetAction", function(self, i)
            local name, _, _, isToken = GetPetActionInfo(i)
            if name and not isToken then Add(self, "技能ID", SpellFromName(name), true) end
        end)
        SafeHook(tt, "SetTrainerService", function(self, i)
            Add(self, "技能ID", SpellFromName((GetTrainerServiceInfo(i))), true)
        end)
    end
    Hook(GameTooltip)
    Hook(ItemRefTooltip)

    function ns.ToggleTipIds(arg)
        if arg == "on" then SeqCastDB.tipIds = true
        elseif arg == "off" then SeqCastDB.tipIds = false
        else SeqCastDB.tipIds = not On() end
        Print("滑鼠提示顯示 ID：" .. (On() and "開" or "關"))
    end
end
