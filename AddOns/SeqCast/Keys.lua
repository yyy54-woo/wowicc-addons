-- SeqCast 按鍵面板
--   每行：按鍵　圖示（按下去會施放的技能，即時預測）　序列名稱
--   平常：主要序列（單體輸出）恆亮；有觸發時：觸發對應的那行發亮閃爍，其他變暗
--   可拖曳、右下角可拉大縮小；右鍵某一行可設為主要序列
local ADDON, ns = ...

local K = {}
ns.Keys = K

local BASE_W = 360
local HEADER_H = 24   -- 第一框頂端（原本放「接下來」，已拿掉）
local MINI = 12     -- 每行最多顯示的步驟／技能圖示數量（可點擊施放；面板寬度只算實際有幾個）

-- 面板外觀（/sc →「面板外觀」分頁）：按鍵文字、大圖示、序列名稱、小圖示，每一項都可以關掉、調大小
local LAYOUT_DEFAULTS = {
    keyOn = true, keySize = 20, keyW = 44,
    bigOn = true, bigSize = 32,
    textOn = true, textSize = 12, textW = 118,
    miniOn = true, miniSize = 22, miniGap = 2,
    -- 亮度（0～100%）：進度條、亮燈底色、觸發（金／橘）光框、冷卻好了（藍）光框、沒亮的列
    brightBar = 45, brightHl = 25, brightProc = 100, brightCD = 80, brightDim = 45,
    -- 跑馬燈：一道白光繞著那一列的外框跑（像 DBM 的提示），觸發時／冷卻好了時分開開關
    antsOn = true, antsCD = false, antsSpeed = 80,
    gcdOn = true,  -- 公共冷卻（GCD）的轉圈動畫
    cdNum = true,  -- 冷卻中的圖示上顯示剩餘秒數
    -- 斷法提示：引導法術（心靈鞭笞、秘法飛彈、吸取生命／靈魂）每跳完一下，有更重要的事就提示斷掉
    clipOn = true, clipPanel = true, clipCenter = false, clipSound = false,  -- 畫面中央「斷！」預設關
    clipTick = 1,  -- 第幾跳之後才開始提示（1＝每一跳）
}
local function Layout()
    if not SeqCastDB then return LAYOUT_DEFAULTS end
    SeqCastDB.panelLayout = SeqCastDB.panelLayout or {}
    local L = SeqCastDB.panelLayout
    -- 一次性：斷法提示的畫面中央大圖示改成預設關（之前預設開時已經寫進存檔）
    if not L.clipCenterV2 then
        L.clipCenter = false
        L.clipCenterV2 = true
    end
    for k, v in pairs(LAYOUT_DEFAULTS) do
        if L[k] == nil then L[k] = v end
    end
    return L
end
K.Layout = Layout
K.LAYOUT_DEFAULTS = LAYOUT_DEFAULTS
-- 每一列的高度：取開著的項目裡最高的（額外列的文字有兩行）
local function RowH()
    local L = Layout()
    local h = 14
    if L.keyOn then h = math.max(h, L.keySize) end
    if L.bigOn then h = math.max(h, L.bigSize) end
    if L.textOn then h = math.max(h, L.textSize * 2.3) end
    if L.miniOn then h = math.max(h, L.miniSize) end
    return math.floor(h + 6)
end
-- 面板寬度：開著的項目寬度加起來；小圖示只算「實際有幾個步驟」（nMini，最多 MINI 個）
-- 第一框上方有「接下來」那排圖示，最少要 220 寬
local function PanelWidth(nMini, minW, noKey)
    local L = Layout()
    local w = 4
    if L.keyOn and not noKey then w = w + L.keyW + 4 end
    if L.bigOn then w = w + L.bigSize + 8 end
    if L.textOn then w = w + L.textW + 4 end
    if L.miniOn then w = w + (nMini or MINI) * (L.miniSize + L.miniGap) end
    return math.max(minW or 120, w + 16)
end
local HEAD_N = 0     -- 「接下來」已拿掉（0＝不顯示）
local active = {}
local list = {}    -- 面板上顯示的序列（依順序）
local listed = {}  -- 同上，查表用

------------------------------------------------------------
-- 預測：這個序列「現在按下去」會施放什麼技能
------------------------------------------------------------
------------------------------------------------------------
-- 物品：/use 物品名稱、/use item:編號、/use 13（裝備欄）
--   回傳物品編號（裝備欄沒東西、背包裡沒有又沒快取時回傳 nil）
------------------------------------------------------------
local itemIdByName = {}
local itemMiss = {}   -- 找不到的名稱（不是物品、或背包沒有）：背包變動時再重找，不用每次掃背包
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("BAG_UPDATE")
    f:SetScript("OnEvent", function() wipe(itemMiss) end)
end
local function LinkId(link) return link and tonumber(link:match("item:(%d+)")) end
local function ItemIdOf(action)
    if not action or action == "" then return nil end
    local id = tonumber(action:match("^item:(%d+)"))
    if id then return id end
    local slot = tonumber(action)
    if slot then
        if slot >= 1 and slot <= 19 then return LinkId(GetInventoryItemLink("player", slot)) end
        return nil
    end
    if GetSpellInfo(action) then return nil end   -- 是技能
    if itemIdByName[action] then return itemIdByName[action] end
    if itemMiss[action] then return nil end
    local _, link = GetItemInfo(action)
    id = LinkId(link)
    if not id then
        -- 沒快取：從背包找同名的
        for bag = 0, 4 do
            for s = 1, (GetContainerNumSlots(bag) or 0) do
                local l = GetContainerItemLink(bag, s)
                if l and GetItemInfo(l) == action then id = LinkId(l) break end
            end
            if id then break end
        end
    end
    if id then itemIdByName[action] = id else itemMiss[action] = true end
    return id
end
ns.ItemIdOf = ItemIdOf
-- 是物品、而且現在用得出來（身上有、可以用、不在冷卻）
local function ItemUsable(id)
    if not id then return false end
    if (GetItemCount(id) or 0) == 0 then return false end
    local usable = IsUsableItem(id)
    if usable == nil then usable = true end   -- 沒有使用效果的判斷時當作可以
    if not usable then return false end
    local start, dur = GetItemCooldown(id)
    if start and start > 0 and dur and dur > 1.5 then return false end
    return true
end
-- 技能或物品的圖示、冷卻（給面板的大圖示用）
local function ActionTexture(action)
    if not action then return nil end
    local tex = select(3, GetSpellInfo(action))
    if tex then return tex end
    local id = ItemIdOf(action)
    return id and GetItemIcon(id) or nil
end
local function ActionCooldown(action)
    if not action then return 0, 0 end
    if GetSpellInfo(action) then return GetSpellCooldown(action) end
    local id = ItemIdOf(action)
    if id then return GetItemCooldown(id) end
    return 0, 0
end

local function Usable(spell)
    if not spell then return false end
    if not GetSpellInfo(spell) then return ItemUsable(ItemIdOf(spell)) end
    local usable, noMana = IsUsableSpell(spell)
    if not usable and not noMana then return false end
    local start, dur = GetSpellCooldown(spell)
    if start and start > 0 and dur and dur > 1.5 then return false end
    return true
end

-- 填充技能：自動射擊、攻擊、射擊（一鍵巨集裡常常塞一堆，預測圖示時跳過）
local FILLER
local function IsFiller(spell)
    if not FILLER then
        FILLER = {}
        for _, id in ipairs({ 75, 6603, 5019 }) do
            local n = GetSpellInfo(id)
            if n then FILLER[n] = true end
        end
    end
    return spell and FILLER[(spell:gsub("^!", ""))] or false
end
-- /castrandom、/castsequence 的技能清單（去掉 reset= 和 !）
local function SpellList(args)
    local body = ns.trim((args:gsub("%b[]", ""))):gsub("^reset=%S+%s*", "")
    local out = {}
    for s in (body .. ","):gmatch("([^,]*),") do
        s = ns.trim(s):gsub("^!", "")
        if s ~= "" then out[#out + 1] = s end
    end
    return out
end

-- 冷卻轉圈：真正的冷卻一定顯示；公共冷卻（1.5 秒以內）看設定 gcdOn
--   回傳 true＝真正的冷卻中（圖示要變灰）
-- 冷卻剩餘秒數（疊在轉圈上面；字的大小跟著圖示大小）
local function CDText(cd, left)
    local fs = cd.cdText
    if not fs then
        if not left then return end
        local ov = CreateFrame("Frame", nil, cd:GetParent())
        ov:SetAllPoints(cd)
        fs = ov:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("CENTER", 0, 0)
        cd.cdOv, cd.cdText = ov, fs
    end
    cd.cdOv:SetFrameLevel(cd:GetFrameLevel() + 3)
    if not left then
        fs:SetText("")
        return
    end
    local size = math.max(8, math.floor((cd:GetWidth() or 20) * 0.42))
    if fs.size ~= size then
        fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
        fs.size = size
    end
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
    fs:SetText(txt)
    if left < 5 then fs:SetTextColor(1, 0.25, 0.25) elseif left < 60 then fs:SetTextColor(1, 1, 0.3) else fs:SetTextColor(0.9, 0.9, 0.9) end
end

local function ShowCD(cd, start, dur)
    if start and start > 0 and dur and dur > 1.5 then
        cd:SetCooldown(start, dur)
        cd:Show()
        local left = start + dur - GetTime()
        CDText(cd, (left > 0 and (not SeqCastDB or not SeqCastDB.panelLayout or SeqCastDB.panelLayout.cdNum ~= false)) and left or nil)
        return true
    end
    CDText(cd, nil)
    if start and start > 0 and dur and dur > 0 and (not SeqCastDB or not SeqCastDB.panelLayout
        or SeqCastDB.panelLayout.gcdOn ~= false) then
        cd:SetCooldown(start, dur)
        cd:Show()
    else
        cd:Hide()
    end
    return false
end

local function NextSpell(name)
    local data = SeqCastDB.seqs[name]
    if not data then return end
    local seq = ns.ParseSequence(ns.ResolveLast(data, data.text))
    if data.mode == "seq" then seq = ns.ToCastSequence(seq) end
    local n = #seq.steps
    if n == 0 then return end
    local b = _G[ns.PREFIX .. name]
    local step = (b and b:GetAttribute("step")) or 1
    if step > n then step = 1 end
    local text = seq.steps[step]
    if seq.pre then text = seq.pre .. "\n" .. text end
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
        cmd = cmd and cmd:lower()
        if cmd == "stopmacro" then
            if SecureCmdOptionParse(args) then return nil end
        elseif cmd == "cast" or cmd == "use" then
            local action = SecureCmdOptionParse(args)
            -- /use 13（裝備欄）也算；/cast 數字不算
            if action and action ~= "" and (cmd == "use" or not tonumber(action)) then
                action = action:gsub("^!", "")
                if Usable(action) and not IsFiller(action) then return action end
            end
        elseif cmd == "castrandom" or cmd == "userandom" then
            local action = SecureCmdOptionParse(args)
            if action and action ~= "" then
                for _, s in ipairs(SpellList(action)) do
                    if Usable(s) and not IsFiller(s) then return s end
                end
            end
        elseif cmd == "castsequence" then
            local action = SecureCmdOptionParse(args)
            if action and action ~= "" then
                local spell
                if QueryCastSequence then
                    local ok, _, _, s = pcall(QueryCastSequence, action)
                    if ok and type(s) == "string" then spell = s end
                end
                if not spell then
                    spell = ns.trim((action:gsub("reset=%S+%s*", "")):match("^([^,]+)") or "")
                end
                spell = spell:gsub("^!", "")
                if Usable(spell) and not IsFiller(spell) then return spell end
            end
        end
    end
end

-- 現在「輪到」的技能（不管放不放得出來）：/castsequence 取遊戲記的目前位置，/cast 取符合條件的那個
--   全部都在冷卻（例如 DK 符文用完）時，圖示顯示這個（不會跳回巨集的第一個技能）
local function PlannedSpell(name)
    local data = SeqCastDB.seqs[name]
    if not data then return end
    local seq = ns.ParseSequence(ns.ResolveLast(data, data.text))
    if data.mode == "seq" then seq = ns.ToCastSequence(seq) end
    local n = #seq.steps
    if n == 0 then return end
    local b = _G[ns.PREFIX .. name]
    local step = (b and b:GetAttribute("step")) or 1
    if step > n then step = 1 end
    local text = seq.steps[step]
    if seq.pre then text = seq.pre .. "\n" .. text end
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
        cmd = cmd and cmd:lower()
        if cmd == "castsequence" then
            local action = SecureCmdOptionParse(args)
            if action and action ~= "" then
                local spell
                if QueryCastSequence then
                    local ok, _, _, s = pcall(QueryCastSequence, action)
                    if ok and type(s) == "string" then spell = s end
                end
                spell = spell and spell:gsub("^!", "")
                if spell and GetSpellInfo(spell) and not IsFiller(spell) then return spell end
            end
        elseif cmd == "cast" or cmd == "use" then
            local action = SecureCmdOptionParse(args)
            if action and action ~= "" and (cmd == "use" or not tonumber(action)) then
                action = action:gsub("^!", "")
                if (GetSpellInfo(action) or ItemIdOf(action)) and not IsFiller(action) then return action end
            end
        end
    end
end

------------------------------------------------------------
-- 輪巡順序：這個序列接下來會依序施放哪些技能
--   多步驟序列：從目前這一步開始，每步取一個技能
--   單步驟：列出這一步裡的技能（/castsequence 會從目前位置開始轉）
--   需要修飾鍵的技能不列（它們有自己的觸發鍵）
------------------------------------------------------------
local function CastSequenceList(args)
    for clause in (args .. ";"):gmatch("([^;]*);") do
        local cond = clause:match("%[(.-)%]") or ""
        if not ns.ClauseNeedsMod(clause) then
            local body = ns.trim((clause:gsub("%b[]", "")))
            local spells = {}
            for s in ((body:gsub("^reset=%S+%s*", "")) .. ","):gmatch("([^,]*),") do
                s = ns.trim(s)
                if s ~= "" then spells[#spells + 1] = (s:gsub("^!", "")) end
            end
            local idx = 1
            if QueryCastSequence and #spells > 0 then
                local ok, i = pcall(QueryCastSequence, body)
                i = ok and tonumber(i)
                if i and i >= 1 and i <= #spells then idx = i end
            end
            local out = {}
            for k = 0, #spells - 1 do out[#out + 1] = spells[(idx - 1 + k) % #spells + 1] end
            return out
        end
    end
    return {}
end

-- 技能名稱或裝備欄位（/use 13）→ { spell=, slot=, tex= }
local function MakeEntry(v)
    local itemId = tonumber(v:match("^item:(%d+)") or "")
    if itemId then
        local tex = GetItemIcon(itemId)
        if tex then return { item = itemId, tex = tex } end
        return nil
    end
    local slot = tonumber(v)
    if slot then
        local tex = GetInventoryItemTexture("player", slot)
        if tex then return { slot = slot, tex = tex } end
        return nil
    end
    local n, _, tex = GetSpellInfo(v)
    if n then return { spell = v, tex = tex } end
    -- 物品名稱（/use 法力藍寶石）
    local id = ItemIdOf(v)
    if id and GetItemIcon(id) then return { item = id, tex = GetItemIcon(id) } end
end

local function SpellsInText(text, out, firstOnly, max)
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
        cmd = cmd and cmd:lower()
        local cands
        if cmd == "cast" or cmd == "use" then
            cands = {}
            for clause in (args .. ";"):gmatch("([^;]*);") do
                local cond = clause:match("%[(.-)%]") or ""
                if not ns.ClauseNeedsMod(clause) then
                    local s = ns.trim((clause:gsub("%b[]", "")))
                    s = s:gsub("^!", "")
                    if s ~= "" then cands[#cands + 1] = s end
                end
            end
        elseif cmd == "castsequence" then
            cands = CastSequenceList(args)
        elseif cmd == "castrandom" or cmd == "userandom" then
            cands = SpellList(args)
        end
        if cands then
            for _, s in ipairs(cands) do
                local e = not IsFiller(s) and MakeEntry(s)
                if e then
                    out[#out + 1] = e
                    if firstOnly or #out >= max then return true end
                end
            end
        end
    end
end

local function Queue(name, max)
    local out = {}
    local data = SeqCastDB.seqs[name]
    if not data then return out end
    local seq = ns.ParseSequence(ns.ResolveLast(data, data.text))
    if data.mode == "seq" then seq = ns.ToCastSequence(seq) end
    local n = #seq.steps
    if n == 0 then return out end
    local b = _G[ns.PREFIX .. name]
    local step = (b and b:GetAttribute("step")) or 1
    if step > n then step = 1 end
    if n > 1 then
        for k = 0, n - 1 do
            SpellsInText(seq.steps[(step - 1 + k) % n + 1], out, true, max)
            if #out >= max then break end
        end
    else
        SpellsInText(seq.steps[1], out, false, max)
    end
    return out
end

-- 小圖示右下角的物品數量（法力寶石剩幾次、藥水剩幾個）；用完＝紅色 0；不是物品就清空
local function MiniCount(m, e)
    local id = e and (e.item or (e.slot and LinkId(GetInventoryItemLink("player", e.slot))))
    if not id and not m.cnt then return end
    if not m.cnt then
        local ov = CreateFrame("Frame", nil, m)
        ov:SetAllPoints()
        ov:SetFrameLevel(m.cd:GetFrameLevel() + 4)
        m.cnt = ov:CreateFontString(nil, "OVERLAY")
        m.cnt:SetPoint("BOTTOMRIGHT", 0, 1)
    end
    local size = math.max(7, math.floor((m:GetWidth() or 16) * 0.42))
    if m.cnt.size ~= size then m.cnt:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE") m.cnt.size = size end
    if not id then m.cnt:SetText("") return end
    local n = GetItemCount(id, nil, true) or 0
    local stack = select(8, GetItemInfo(id)) or 1
    if n == 0 then m.cnt:SetText("|cffff40400|r")
    elseif n > 1 or stack > 1 then m.cnt:SetText(n)
    else m.cnt:SetText("") end
end

-- 小圖示：技能圖示＋冷卻轉圈；冷卻中變灰
local function CreateMini(parent, size)
    local m = CreateFrame("Frame", nil, parent)
    m:SetWidth(size)
    m:SetHeight(size)
    m.tex = m:CreateTexture(nil, "ARTWORK")
    m.tex:SetAllPoints()
    m.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    m.cd = CreateFrame("Cooldown", nil, m, "CooldownFrameTemplate")
    m.cd:SetAllPoints()
    m:Hide()
    return m
end

local function SetMini(m, e)
    if not e then
        m:Hide()
        return
    end
    m.tex:SetTexture(e.tex)
    local start, dur
    if e.slot then
        start, dur = GetInventoryItemCooldown("player", e.slot)
    elseif e.item then
        start, dur = GetItemCooldown(e.item)
    else
        start, dur = GetSpellCooldown(e.spell)
    end
    local onCD = ShowCD(m.cd, start, dur)
    m.tex:SetDesaturated(onCD and true or false)
    MiniCount(m, e)
    m:Show()
end

------------------------------------------------------------
-- 額外的列（不是序列）：薩滿四系圖騰、姿態／形態／光環、聖騎士聖印
--   小圖示＝這一類所有你學會的技能（左鍵施放）；大圖示＝上一次用的（左鍵再放一次）
--   圖騰：右鍵（大或小圖示）＝收回這一系的圖騰
------------------------------------------------------------
local EXTRAS = {
    ["@totem:earth"] = { kind = "totem", class = "SHAMAN", slot = 2, label = "大地圖騰",
        ids = { 8075, 8071, 8143, 2484, 5730, 2062 } },
    ["@totem:fire"] = { kind = "totem", class = "SHAMAN", slot = 1, label = "火焰圖騰",
        ids = { 3599, 8190, 8227, 30706, 2894, 8181 } },
    ["@totem:water"] = { kind = "totem", class = "SHAMAN", slot = 3, label = "水之圖騰",
        ids = { 5675, 5394, 8170, 8184, 16190 } },
    ["@totem:air"] = { kind = "totem", class = "SHAMAN", slot = 4, label = "風之圖騰",
        ids = { 8512, 3738, 8177, 10595, 6495 } },
    ["@stance"] = { kind = "stance", label = "姿態列", glowNone = true },
    -- buffset：一組「同時只能有一個」的 buff，目前身上是哪一個就框起來（聖印、獵人守護…）
    ["@seal"] = { kind = "buffset", class = "PALADIN", label = "聖印列", none = "沒有聖印", glowNone = true,
        ids = { 21084, 20164, 20165, 20166, 20375, 31801, 53736, 31892, 53720 } },
    ["@aspect"] = { kind = "buffset", class = "HUNTER", label = "守護列", none = "沒有守護", glowNone = true,
        -- 雄鷹、龍鷹、靈猴、獵豹、豹群、蝮蛇、野獸、野性
        ids = { 13165, 61846, 13163, 5118, 13159, 34074, 13161, 20043 } },
    -- 其他「同一類」的技能：check＝"self"（自己身上有哪一個）／"debuff"（目標身上我的哪一個）／"none"（只列出來點）
    -- 聖騎士祝福：每一種一列（單體＋強效），方便看自己身上有沒有；同時只能上一種，預設不發亮（右鍵可以打開）
    ["@bless:might"] = { kind = "buffset", class = "PALADIN", label = "力量祝福", none = "身上沒有力量祝福",
        ids = { 19740, 25782 } },
    ["@bless:wisdom"] = { kind = "buffset", class = "PALADIN", label = "智慧祝福", none = "身上沒有智慧祝福",
        ids = { 19742, 25894 } },
    ["@bless:kings"] = { kind = "buffset", class = "PALADIN", label = "王者祝福", none = "身上沒有王者祝福",
        ids = { 20217, 25898 } },
    ["@bless:sanct"] = { kind = "buffset", class = "PALADIN", label = "庇護祝福", none = "身上沒有庇護祝福",
        ids = { 20911, 25899 } },
    -- 牧師增益：每一種一列（單體＋禱言），身上沒有就發亮
    ["@pri:fort"] = { kind = "buffset", class = "PRIEST", label = "真言術：韌", none = "身上沒有韌", glowNone = true,
        ids = { 1243, 21562 } },
    ["@pri:spirit"] = { kind = "buffset", class = "PRIEST", label = "神聖之靈", none = "身上沒有精神", glowNone = true,
        ids = { 14752, 27681 } },
    ["@pri:shadow"] = { kind = "buffset", class = "PRIEST", label = "防護暗影", none = "身上沒有暗影防護", glowNone = true,
        ids = { 976, 27683 } },
    ["@curse"] = { kind = "buffset", class = "WARLOCK", label = "詛咒列", check = "debuff", none = "目標沒有我的詛咒", glowNone = true,
        ids = { 702, 980, 1714, 1490, 603, 18223 } },
    ["@larmor"] = { kind = "buffset", class = "WARLOCK", label = "護甲列", none = "沒有護甲", glowNone = true,
        ids = { 687, 706, 28176 } },
    ["@trap"] = { kind = "buffset", class = "HUNTER", label = "陷阱列", check = "none",
        ids = { 13795, 1499, 13809, 13813, 34600, 60202 } },
    ["@sting"] = { kind = "buffset", class = "HUNTER", label = "釘刺列", check = "debuff", none = "目標沒有我的釘刺", glowNone = true,
        ids = { 1978, 3043, 3034, 19386 } },
    ["@magebuff"] = { kind = "buffset", class = "MAGE", label = "增益列", none = "身上沒有智力／魔法增益", glowNone = true,
        ids = { 1459, 23028, 61024, 61316, 1008, 604, 54646 } },
    ["@marmor"] = { kind = "buffset", class = "MAGE", label = "護甲列", none = "沒有護甲", glowNone = true,
        ids = { 168, 7302, 6117, 30482 } },
    ["@shout"] = { kind = "buffset", class = "WARRIOR", label = "怒吼列", none = "身上沒有怒吼", glowNone = true,
        ids = { 6673, 469, 1160 } },
    ["@drubuff"] = { kind = "buffset", class = "DRUID", label = "增益列", none = "身上沒有野性印記", glowNone = true,
        ids = { 1126, 21849 } },
    ["@shield"] = { kind = "buffset", class = "SHAMAN", label = "護盾列", none = "沒有護盾", glowNone = true,
        ids = { 324, 52127 } },
    ["@track"] = { kind = "buffset", class = "HUNTER", label = "追蹤列", check = "track", none = "沒有追蹤",
        ids = { 1494, 19883, 19884, 19885, 19880, 19878, 19882, 19879 } },
    -- pet：獵人的寵物技能（呼叫、解散、復活、治療、餵養、召喚獸欄寵物）；狀態顯示寵物的血量／快樂度
    ["@pet"] = { kind = "pet", class = "HUNTER", label = "寵物列",
        ids = { 883, 2641, 982, 136, 6991, 62757 } },
    -- imbue：薩滿武器附魔（石化、火舌、冰封、風怒、大地生命）；大圖示＝主手目前的附魔
    ["@imbue"] = { kind = "imbue", class = "SHAMAN", label = "武器附魔",
        ids = { 8017, 8024, 8033, 8232, 51730 } },
}
local EXTRA_ORDER = { "@totem:earth", "@totem:fire", "@totem:water", "@totem:air", "@imbue", "@shield", "@stance", "@seal", "@bless:kings", "@bless:might", "@bless:wisdom", "@bless:sanct",
    "@aspect", "@sting", "@trap", "@track", "@pet", "@pri:fort", "@pri:spirit", "@pri:shadow", "@curse", "@larmor", "@magebuff", "@marmor", "@shout", "@drubuff" }
-- 姿態列「沒有任何一個生效就發亮」的職業
local STANCE_GLOW = { PALADIN = true, WARRIOR = true, DEATHKNIGHT = true }
-- 這一列「沒有生效時發亮」開著嗎（右鍵選單可以切換；沒設定過＝預設）
function K.ExtraGlowOn(id)
    local s = SeqCastDB and SeqCastDB.extraGlow and SeqCastDB.extraGlow[id]
    if s ~= nil then return s end
    local ex = EXTRAS[id]
    return (ex and ex.glowNone and (ex.kind ~= "stance" or STANCE_GLOW[ns.MyClass()])) and true or false
end
local STANCE_LABEL = { DRUID = "形態列", PALADIN = "光環列", WARRIOR = "姿態列", DEATHKNIGHT = "領域列", PRIEST = "形態列", ROGUE = "姿態列" }
K.EXTRAS, K.EXTRA_ORDER, K.MINI = EXTRAS, EXTRA_ORDER, MINI

-- 元素呼喚的各系欄位（多重施法動作編號）：火焰 133、大地 134、水 135、風 136 ＝ 132 ＋ 圖騰欄位
local function MultiCastAction(slot) return 132 + slot end

-- 元素呼喚目前設定的這一系圖騰：讀那一格的圖示（跟遊戲原本的圖騰列一樣的方式）
local function MultiCastTexture(slot)
    local tex = GetActionTexture(MultiCastAction(slot))
    return tex and tex:lower()
end

local function ExtraLabel(id)
    local ex = EXTRAS[id]
    if ex.kind == "stance" then return STANCE_LABEL[ns.MyClass()] or ex.label end
    return ex.label
end

-- 這一列的技能清單（只列你學會的）
--   套用設定：自訂順序（extraCfg[id].order）、不顯示的技能（extraCfg[id].hide）；all＝true 時連不顯示的也列出（給設定視窗用）
local function ExtraEntriesRaw(id)
    local ex, out = EXTRAS[id], {}
    if ex.kind == "stance" then
        for i = 1, (GetNumShapeshiftForms() or 0) do
            local icon, name, isActive = GetShapeshiftFormInfo(i)
            if isActive and name then icon = select(3, GetSpellInfo(name)) or icon end -- 生效中時遊戲給的是「取消」圖示
            if name then out[#out + 1] = { spell = name, tex = icon, active = isActive, form = i } end
        end
    else
        for _, sid in ipairs(ex.ids) do
            local name = GetSpellInfo(sid)
            local known, tex
            if name then known, _, tex = GetSpellInfo(name) end -- 用名稱查：只有法術書裡有的才查得到
            if known then out[#out + 1] = { spell = name, tex = tex, id = sid } end
        end
    end
    return out
end

local function ExtraEntries(id, all)
    local out = ExtraEntriesRaw(id)
    local cfg = SeqCastDB.extraCfg and SeqCastDB.extraCfg[id]
    if not cfg then return out end
    if cfg.order then
        local idx = {}
        for i, n in ipairs(cfg.order) do idx[n] = i end
        local base = {}
        for i, e in ipairs(out) do base[e.spell] = i end
        table.sort(out, function(a, b)
            local ia, ib = idx[a.spell] or (100 + base[a.spell]), idx[b.spell] or (100 + base[b.spell])
            return ia < ib
        end)
    end
    if not all and cfg.hide then
        local kept = {}
        for _, e in ipairs(out) do
            if not cfg.hide[e.spell] then kept[#kept + 1] = e end
        end
        out = kept
    end
    return out
end

K.ExtraLabel = function(id) return ExtraLabel(id) end
K.ExtraEntries = function(id, all) return ExtraEntries(id, all) end

-- 這一列要不要顯示：職業對、有學會的技能、沒被關掉
function K.ExtraEnabled(id)
    local ex = EXTRAS[id]
    if ex.class and ex.class ~= ns.MyClass() then return false end
    local set = SeqCastDB.panelExtras and SeqCastDB.panelExtras[id]
    if set == false then return false end
    return #ExtraEntries(id) > 0
end

-- 武器上目前的暫時附魔是哪一個：讀武器的滑鼠提示（遊戲沒有直接查詢的 API）
--   提示裡的附魔行像「風怒 8 (30 分鐘)」：用法術名稱去掉「武器」後的開頭比對
local scanTip
local imbueCache = { t = 0 }
local function WeaponImbue(slot, ids)
    local now = GetTime()
    if now - imbueCache.t > 1 then
        wipe(imbueCache)
        imbueCache.t = now
    end
    if imbueCache[slot] ~= nil then return imbueCache[slot] or nil end
    local found = false
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "SeqCastScanTip", nil, "GameTooltipTemplate")
    end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetInventoryItem("player", slot)
    for i = 2, scanTip:NumLines() do
        local fs = _G["SeqCastScanTipTextLeft" .. i]
        local line = fs and fs:GetText()
        if line then
            for _, sid in ipairs(ids) do
                local name = GetSpellInfo(sid)
                local base = name and name:gsub("%s*武器$", ""):gsub(" Weapon$", "")
                if base and base ~= "" and line:find(base, 1, true) == 1 then
                    found = name
                    break
                end
            end
        end
        if found then break end
    end
    scanTip:Hide()
    imbueCache[slot] = found
    return found or nil
end

-- 自己身上目前是這一組裡的哪一個 buff（聖印、守護…）
local function CurrentBuffIn(ids)
    for i = 1, 40 do
        local n = UnitBuff("player", i)
        if not n then return end
        for _, sid in ipairs(ids) do
            if GetSpellInfo(sid) == n then return n end
        end
    end
end

------------------------------------------------------------
-- 可點擊施放：每行的小圖示是「固定順序」的步驟／技能（戰鬥中不能改按鈕，所以不隨輪轉移動）
------------------------------------------------------------
-- 序列的固定清單：多步驟＝每步一個（點擊執行那一步）；單步驟＝每個技能一個（點擊只放那個技能）
local function StaticEntries(name, max)
    local out = {}
    local data = SeqCastDB.seqs[name]
    if not data then return out end
    local seq = ns.ParseSequence(ns.ResolveLast(data, data.text))
    if data.mode == "seq" then seq = ns.ToCastSequence(seq) end
    if #seq.steps > 1 then
        local pre = seq.pre and (seq.pre .. "\n") or ""
        local post = seq.post and ("\n" .. seq.post) or ""
        for i, s in ipairs(seq.steps) do
            -- 放出才換的那一串（/castsequence，起手式）：每個技能各一個圖示，點任何一個都是執行這一步
            local csBody, csList
            if max > 1 and not seq.iconText and not s:find("\n") then
                local cmd, args = s:match("^%s*/(%a+)%s*(.*)$")
                if cmd and cmd:lower() == "castsequence" then
                    for clause in (args .. ";"):gmatch("([^;]*);") do
                        if not ns.ClauseNeedsMod(clause) then
                            csBody = ns.trim((clause:gsub("%b[]", "")))
                            csList = SpellList(clause)
                            break
                        end
                    end
                end
            end
            if csList and #csList > 1 then
                for k, sp in ipairs(csList) do
                    local e = (not IsFiller(sp) and MakeEntry(sp)) or { tex = "Interface\\Icons\\INV_Misc_QuestionMark" }
                    e.macro = pre .. s .. post
                    e.step = i
                    e.cs, e.csBody = k, csBody
                    out[#out + 1] = e
                    if #out >= max then break end
                end
            else
                local tmp = {}
                SpellsInText(seq.iconText and seq.iconText[i] or s, tmp, true, 1) -- @prestep 展開時用主步驟的技能當圖示
                local e = tmp[1] or { tex = "Interface\\Icons\\INV_Misc_QuestionMark" }
                e.macro = pre .. s .. post
                e.step = i
                out[#out + 1] = e
            end
            if #out >= max then break end
        end
        return out
    end
    local modEntries = {} -- 要按修飾鍵才會放的技能：排在後面，點圖示時不用按修飾鍵
    for line in ((seq.steps[1] or "") .. "\n"):gmatch("(.-)\n") do
        local cmd, args = line:match("^%s*/(%a+)%s*(.*)$")
        cmd = cmd and cmd:lower()
        if cmd == "cast" or cmd == "use" then
            for clause in (args .. ";"):gmatch("([^;]*);") do
                -- 兩種情況：
                --   有不需要修飾鍵的條件組（例如大地之盾的 [@last] 組）→ 只保留那些組，當一般技能
                --   每一組都要按修飾鍵（例如 [mod:shift] 亂射）→ 拿掉修飾鍵條件，當「修飾鍵技能」排在後面
                local allMod = ns.ClauseNeedsMod(clause)
                local brackets, modName = {}, nil
                for b in clause:gmatch("%b[]") do
                    local needs = b:gsub("nomod:?[%w/]*", ""):find("mod:")
                    if needs then
                        modName = modName or (b:match("mod:(%a+)") or "")
                        if allMod then
                            -- 同一組裡除了修飾鍵以外的條件（例如 @focus）保留下來
                            local rest = b:gsub("n?o?mod:[%w/]*,?", ""):gsub(",%]", "]")
                            if rest ~= "[]" then brackets[#brackets + 1] = rest end
                        end
                    else
                        brackets[#brackets + 1] = b
                    end
                end
                local c = table.concat(brackets)
                local sp = ns.trim((clause:gsub("%b[]", "")))
                sp = sp:gsub("^!", "")
                local e = sp ~= "" and not IsFiller(sp) and MakeEntry(sp)
                if e then
                    e.macro = "/" .. cmd .. " " .. (c ~= "" and (c .. " ") or "") .. sp
                    if allMod and modName then
                        e.mod = modName:gsub("^%l", string.upper) -- 提示：原本要按 Shift／Alt／Ctrl
                        modEntries[#modEntries + 1] = e
                    else
                        out[#out + 1] = e
                    end
                end
            end
        elseif cmd == "castsequence" or cmd == "castrandom" or cmd == "userandom" then
            for _, sp in ipairs(SpellList(args)) do
                local e = not IsFiller(sp) and MakeEntry(sp)
                if e then
                    e.macro = "/cast " .. sp
                    out[#out + 1] = e
                end
            end
        end
        if #out >= max then break end
    end
    for _, e in ipairs(modEntries) do out[#out + 1] = e end
    -- 同一個技能只留一個（一鍵巨集裡常常重複）
    local seen, uniq = {}, {}
    for _, e in ipairs(out) do
        local id = e.spell or e.item or e.slot
        if not seen[id] then
            seen[id] = true
            uniq[#uniq + 1] = e
        end
    end
    out = uniq
    while #out > max do table.remove(out) end
    return out
end

local function EntryTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local link = e.spell and GetSpellLink(e.spell)
    if link then
        GameTooltip:SetHyperlink(link)
    elseif e.slot then
        GameTooltip:SetInventoryItem("player", e.slot)
    elseif e.item then
        GameTooltip:SetHyperlink("item:" .. e.item)
    else
        GameTooltip:SetText(e.spell or "?")
    end
    -- 上次目標的技能（大地之盾、信標、誤導、嫁禍…）：說明左鍵／Shift／右鍵的差別
    local parent = self:GetParent()
    local sd = parent and parent.name and SeqCastDB.seqs[parent.name]
    if sd and ns.UsesLast(sd) then
        GameTooltip:AddLine("左鍵（或直接按鍵）：放在上一個目標" .. (sd.lastTarget and ("（" .. sd.lastTarget .. "）") or "（還沒記住）"), 0.2, 1, 0.2, true)
        GameTooltip:AddLine("Shift＋左鍵（或 Shift＋按鍵）：滑鼠指向／目前友方目標，並記住成新的上一個目標", 0.4, 0.8, 1, true)
        GameTooltip:AddLine("右鍵：這一次對目前的友方目標放（不記住）", 1, 0.8, 0.3, true)
    else
        GameTooltip:AddLine(e.step and format("點擊：執行第 %d 步", e.step) or "左鍵：施放這個", 0.2, 1, 0.2)
    end
    if e.mod then
        GameTooltip:AddLine("（用按鍵施放時要按住 " .. e.mod .. "；點這個圖示不用）", 0.7, 0.7, 0.7, true)
    end
    if self:GetAttribute("type2") == "multispell" then
        GameTooltip:AddLine("右鍵：設為「元素呼喚」這一系要放的圖騰（藍框）", 0.4, 0.7, 1)
    end
    if self:GetAttribute("macrotext2") then
        GameTooltip:AddLine("左鍵：附魔主手　右鍵：附魔副手（雙持）", 0.4, 0.7, 1)
    end
    if e.spell or e.item or e.slot then
        GameTooltip:AddLine("拖曳：拿起這個技能／物品（可以放到動作條或鍵盤快捷列）", 0.7, 0.7, 0.7, true)
        GameTooltip:AddLine("中鍵拖曳：拖出來變成獨立快捷（可以放在畫面任何地方、設按鍵、互相吸附）", 0.4, 0.8, 1, true)
    end
    GameTooltip:Show()
end

-- 可點擊的小圖示（安全按鈕）
local function CreateSecureMini(parent, size, gname)
    local m = CreateFrame("Button", gname, parent, "SecureActionButtonTemplate")
    m:SetWidth(size)
    m:SetHeight(size)
    m:RegisterForClicks("AnyUp")
    m:HookScript("OnClick", function(_, button) if button == "RightButton" then ns.MarkNoRecord() end end)
    m.tex = m:CreateTexture(nil, "ARTWORK")
    m.tex:SetAllPoints()
    m.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    m.cd = CreateFrame("Cooldown", nil, m, "CooldownFrameTemplate")
    m.cd:SetAllPoints()
    m.cur = m:CreateTexture(nil, "OVERLAY")
    m.cur:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    m.cur:SetBlendMode("ADD")
    m.cur:SetWidth(size * 1.8)
    m.cur:SetHeight(size * 1.8)
    m.cur:SetPoint("CENTER")
    m.cur:Hide()
    -- 藍框：元素呼喚目前設定的圖騰
    m.mc = m:CreateTexture(nil, "OVERLAY")
    m.mc:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    m.mc:SetBlendMode("ADD")
    m.mc:SetVertexColor(0.2, 0.6, 1)
    m.mc:SetWidth(size * 1.6)
    m.mc:SetHeight(size * 1.6)
    m.mc:SetPoint("CENTER")
    m.mc:Hide()
    m:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    m:SetScript("OnEnter", EntryTooltip)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- 拖曳小圖示＝把那個技能／物品拿起來（跟從法術書拖出來一樣，可以放到動作條、鍵盤快捷列）
    -- 中鍵拖曳＝拖出來變成獨立快捷（檔案最後面的「獨立快捷」）
    m:RegisterForDrag("LeftButton", "MiddleButton")
    m:SetScript("OnDragStop", function() if K.Floats then K.Floats.StopMoving() end end)
    m:SetScript("OnDragStart", function(self, button)
        local e = self.entry
        if button == "MiddleButton" then
            if K.Floats then K.Floats.TearOff(e) end
            return
        end
        if not e or CursorHasItem() or GetCursorInfo() then return end
        GameTooltip:Hide()
        if e.spell and ns.PickupSpellByName(e.spell) then return end
        if e.slot then
            local link = GetInventoryItemLink("player", e.slot)
            if link then PickupItem(link) return end
        end
        if e.item then PickupItem(e.item) end
    end)
    m:Hide()
    return m
end

-- 用名稱拿起技能：從法術書找（同名取最高等級；也找寵物技能），找不到再直接用名稱
function ns.PickupSpellByName(spell)
    local s = tostring(spell)
    local rank = s:match("%((.-)%)%s*$")               -- 指定了等級（例如「(等級 3)」）就找那個等級
    local base = s:gsub("%s*%b()%s*$", "")
    for _, book in ipairs({ BOOKTYPE_SPELL or "spell", BOOKTYPE_PET or "pet" }) do
        local found
        for i = 1, 1024 do
            local n, r = GetSpellName(i, book)
            if not n then break end
            if n == base and (not rank or r == rank) then found = i end
        end
        if found then
            PickupSpell(found, book)
            return true
        end
    end
    local ok = pcall(PickupSpell, base)
    return ok and GetCursorInfo() ~= nil
end

-- 只更新外觀（戰鬥中也可以呼叫；不 Show/Hide、不改屬性）
local function SetMiniVisual(m, e, isCurrent)
    if not e then return end
    m.tex:SetTexture(e.tex)
    local start, dur
    if e.slot then
        start, dur = GetInventoryItemCooldown("player", e.slot)
    elseif e.item then
        start, dur = GetItemCooldown(e.item)
    elseif e.spell then
        start, dur = GetSpellCooldown(e.spell)
    end
    local onCD = ShowCD(m.cd, start, dur)
    m.tex:SetDesaturated(onCD and true or false)
    MiniCount(m, e)
    if isCurrent then m.cur:Show() else m.cur:Hide() end
end

------------------------------------------------------------
-- 面板
------------------------------------------------------------
local f = CreateFrame("Frame", "SeqCastKeyPanel", UIParent)
f:SetWidth(BASE_W)
f:SetHeight(60)
f:SetPoint("RIGHT", UIParent, "RIGHT", -240, 0)
f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
f:SetBackdropColor(0, 0, 0, 0.55)
f:SetBackdropBorderColor(0.6, 0.6, 0.6)
f:SetFrameStrata("LOW") -- 低於所有介面視窗
f:SetClampedToScreen(true)
f:SetMovable(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:Hide()

local function SavePos()
    f:StopMovingOrSizing()
    local x, y = f:GetLeft(), f:GetTop()
    if not x then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    SeqCastDB.keyPanelPos = { x = x, y = y }
end
-- 面板上有可施放的按鈕，戰鬥中不能移動
local function StartMove()
    if InCombatLockdown() then return end
    f:StartMoving()
end
f:SetScript("OnDragStart", StartMove)
f:SetScript("OnDragStop", SavePos)

-- 頂部「接下來」：綜合所有提示，依序該按的鍵
local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", 10, -16)
title:SetText("")
-- 右上角顯示目前天賦
local specText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
specText:SetPoint("TOPRIGHT", -10, -8)
local head = {}
for i = 1, HEAD_N do
    local m = CreateMini(f, 30)
    m:SetPoint("TOPLEFT", f, "TOPLEFT", 64 + (i - 1) * 40, -7)
    m.key = m:CreateFontString(nil, "OVERLAY")
    m.key:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    m.key:SetPoint("BOTTOMRIGHT", 2, -2)
    if i > 1 then
        local arrow = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        arrow:SetPoint("RIGHT", m, "LEFT", -1, 0)
        arrow:SetText(">")
    end
    head[i] = m
end
local emptyText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
emptyText:SetPoint("TOPLEFT", 8, -HEADER_H - 4)
emptyText:SetText("尚未綁定按鍵（/sc → 綁定按鍵）")

-- 右下角縮放把手：拖曳改變整個面板的大小（等比例縮放）
local grip = CreateFrame("Button", nil, f)
grip:SetWidth(16)
grip:SetHeight(16)
grip:SetPoint("BOTTOMRIGHT", -2, 2)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:SetFrameLevel(f:GetFrameLevel() + 10)
grip:SetScript("OnMouseDown", function(self)
    if InCombatLockdown() then return end
    local s = f:GetScale()
    local left, top = f:GetLeft() * s, f:GetTop() * s
    self:SetScript("OnUpdate", function()
        local cx = GetCursorPosition() / UIParent:GetEffectiveScale()
        local scale = (cx - left) / math.max(100, f:GetWidth())
        if scale < 0.6 then scale = 0.6 elseif scale > 2.5 then scale = 2.5 end
        f:SetScale(scale)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
    end)
end)
grip:SetScript("OnMouseUp", function(self)
    self:SetScript("OnUpdate", nil)
    SeqCastDB.keyPanelScale = f:GetScale()
    SavePos()
end)

------------------------------------------------------------
-- 多個框：每一列可以放到第 1～4 框（第 1 框＝主框，有「接下來」）
--   每個框各自拖曳、縮放、記住位置
------------------------------------------------------------
local MAX_PANELS = 4
local panels = { f }
f.save = SavePos

local function NewPanel(n)
    local p = CreateFrame("Frame", "SeqCastKeyPanel" .. n, UIParent)
    p:SetWidth(BASE_W)
    p:SetHeight(60)
    p:SetPoint("RIGHT", UIParent, "RIGHT", -240, -120 * (n - 1))
    p:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    p:SetBackdropColor(0, 0, 0, 0.55)
    p:SetBackdropBorderColor(0.6, 0.6, 0.6)
    p:SetFrameStrata("LOW")
    p:SetClampedToScreen(true)
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.title:SetPoint("TOPLEFT", 8, -5)
    p.title:SetText("第 " .. n .. " 框")
    local function save()
        p:StopMovingOrSizing()
        local x, y = p:GetLeft(), p:GetTop()
        if not x then return end
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        SeqCastDB.panelFrames = SeqCastDB.panelFrames or {}
        local s = SeqCastDB.panelFrames[n] or {}
        s.x, s.y = x, y
        SeqCastDB.panelFrames[n] = s
    end
    p.save = save
    p:SetScript("OnDragStart", function() if not InCombatLockdown() then p:StartMoving() end end)
    p:SetScript("OnDragStop", save)
    -- 右下角縮放
    local g = CreateFrame("Button", nil, p)
    g:SetWidth(16)
    g:SetHeight(16)
    g:SetPoint("BOTTOMRIGHT", -2, 2)
    g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    g:SetFrameLevel(p:GetFrameLevel() + 10)
    g:SetScript("OnMouseDown", function(self)
        if InCombatLockdown() then return end
        local s = p:GetScale()
        local left, top = p:GetLeft() * s, p:GetTop() * s
        self:SetScript("OnUpdate", function()
            local cx = GetCursorPosition() / UIParent:GetEffectiveScale()
            local scale = (cx - left) / math.max(100, f:GetWidth())
            if scale < 0.6 then scale = 0.6 elseif scale > 2.5 then scale = 2.5 end
            p:SetScale(scale)
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
        end)
    end)
    g:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        save()
        SeqCastDB.panelFrames[n].scale = p:GetScale()
    end)
    -- 還原位置和大小
    local s = SeqCastDB.panelFrames and SeqCastDB.panelFrames[n]
    if s then
        if s.scale then p:SetScale(s.scale) end
        if s.x then
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x, s.y)
        end
    end
    p:Hide()
    return p
end

local function GetPanel(n)
    if not n or n <= 1 then return f end
    if not panels[n] then panels[n] = NewPanel(n) end
    return panels[n]
end

-- 這一列放在第幾框
local function PanelOf(name)
    local n = SeqCastDB.panelAssign and SeqCastDB.panelAssign[name]
    if not n or n < 1 or n > MAX_PANELS then return 1 end
    return n
end

-- 右鍵選單：「移到第 N 框」
local function MoveToPanelMenu(name)
    local sub = {}
    local cur = PanelOf(name)
    for n = 1, MAX_PANELS do
        local nn = n
        sub[#sub + 1] = {
            text = "第 " .. n .. " 框" .. (n == 1 and "（主框）" or ""),
            checked = (cur == n),
            func = function()
                SeqCastDB.panelAssign = SeqCastDB.panelAssign or {}
                SeqCastDB.panelAssign[name] = (nn > 1) and nn or nil
                K.Refresh()
            end,
        }
    end
    return sub
end

-- 右鍵選單
local menuFrame = CreateFrame("Frame", "SeqCastKeyMenu", UIParent, "UIDropDownMenuTemplate")
-- 「面板顯示項目」子選單：圖騰／姿態／聖印列開關
local function ExtrasMenu()
    local sub = {}
    for _, id in ipairs(EXTRA_ORDER) do
        local ex = EXTRAS[id]
        if not ex.class or ex.class == ns.MyClass() then
            local on = not (SeqCastDB.panelExtras and SeqCastDB.panelExtras[id] == false)
            sub[#sub + 1] = {
                text = ExtraLabel(id), checked = on, isNotRadio = true, keepShownOnClick = true,
                func = function()
                    SeqCastDB.panelExtras = SeqCastDB.panelExtras or {}
                    SeqCastDB.panelExtras[id] = not on and true or false
                    on = not on
                    K.Refresh()
                end,
            }
        end
    end
    return sub
end

local function ShowRowMenu(row)
    local name = row.name
    if EXTRAS[name] then
        local mode = SeqCastDB.extraBigMode and SeqCastDB.extraBigMode[name] or "active"
        local function setMode(m)
            SeqCastDB.extraBigMode = SeqCastDB.extraBigMode or {}
            SeqCastDB.extraBigMode[name] = m
        end
        EasyMenu({
            { text = ExtraLabel(name), isTitle = true, notCheckable = true },
            { text = "|cff66ff66設定這一列（顯示哪些技能、順序）…|r", notCheckable = true, func = function()
                ns.Editor.Show(1)
                if ns.Editor.OpenExtraDialog then ns.Editor.OpenExtraDialog(name) end
            end },
            { text = "大圖示：顯示目前生效的", checked = (mode == "active"),
                func = function() setMode("active") end },
            { text = "大圖示：顯示上一次施放的", checked = (mode == "last"),
                func = function() setMode("last") end },
            { text = "上移", notCheckable = true, func = function() K.MoveRow(name, -1) end },
            { text = "下移", notCheckable = true, func = function() K.MoveRow(name, 1) end },
            { text = "移到第幾框", notCheckable = true, hasArrow = true, menuList = MoveToPanelMenu(name) },
            { text = "|cff66ccff拖拉排列各框…|r", notCheckable = true, func = function() if SeqCastArrange then SeqCastArrange:Show() end end },
            { text = "沒有生效時發亮（buff＝身上沒有，debuff＝目標身上沒有）", isNotRadio = true,
                checked = K.ExtraGlowOn(name),
                func = function()
                    SeqCastDB.extraGlow = SeqCastDB.extraGlow or {}
                    SeqCastDB.extraGlow[name] = not K.ExtraGlowOn(name)
                    K.Refresh()
                end },
            { text = "隱藏這一列", notCheckable = true, func = function()
                SeqCastDB.panelExtras = SeqCastDB.panelExtras or {}
                SeqCastDB.panelExtras[name] = false
                K.Refresh()
            end },
            { text = "面板顯示項目", notCheckable = true, hasArrow = true, menuList = ExtrasMenu() },
        }, menuFrame, "cursor", 0, 0, "MENU")
        return
    end
    local d = SeqCastDB.seqs[name]
    EasyMenu({
        { text = ns.SequenceLabel(name), isTitle = true, notCheckable = true },
        { text = "|cff66ff66編輯這個序列…|r", notCheckable = true, func = function()
            ns.Editor.Show(1)
            ns.Editor.Select(name)
        end },
        { text = "上移", notCheckable = true, func = function() K.MoveRow(name, -1) end },
        { text = "下移", notCheckable = true, func = function() K.MoveRow(name, 1) end },
        { text = "移到第幾框", notCheckable = true, hasArrow = true, menuList = MoveToPanelMenu(name) },
            { text = "|cff66ccff拖拉排列各框…|r", notCheckable = true, func = function() if SeqCastArrange then SeqCastArrange:Show() end end },
        { text = "設為主要序列（平常恆亮）", notCheckable = true,
            func = function() ns.SetPrimarySeq(name); K.Refresh() end },
        { text = "不綁鍵也顯示在面板", checked = d and d.panel or false, isNotRadio = true,
            func = function() if d then d.panel = not d.panel; K.Refresh() end end },
        { text = "面板顯示項目（圖騰／姿態…）", notCheckable = true, hasArrow = true, menuList = ExtrasMenu() },
        { text = "為什麼沒亮？（診斷）", notCheckable = true, func = function() K.Explain(name) end },
        { text = "亮燈條件...", notCheckable = true, func = function()
            ns.Editor.Show(1)
            ns.Editor.OpenRuleDialog(name)
        end },
        { text = "開啟設定", notCheckable = true, func = function() ns.Editor.Show(1); ns.Editor.Select(name) end },
        { text = "隱藏面板（/sc keys 再打開）", notCheckable = true,
            func = function() SeqCastDB.keyPanel = false; K.Refresh() end },
    }, menuFrame, "cursor", 0, 0, "MENU")
end

-- 拖曳序列時跟著游標的圖示
K.dragIcon = CreateFrame("Frame", nil, UIParent)
K.dragIcon:SetFrameStrata("TOOLTIP")
K.dragIcon:SetWidth(32)
K.dragIcon:SetHeight(32)
K.dragIcon.tex = K.dragIcon:CreateTexture(nil, "OVERLAY")
K.dragIcon.tex:SetAllPoints()
K.dragIcon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
K.dragIcon:Hide()
K.dragIcon:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s + 18, y / s - 18)
end)

local rows = {}

-- 安全環境：點小圖示時，把大圖示換成剛剛點的那個（戰鬥中也能換，因為是在受保護環境裡改）
local panelHeader = CreateFrame("Frame", "SeqCastPanelHeader", UIParent, "SecureHandlerBaseTemplate")
local SETBIG = [[
    if button == "LeftButton" and self:GetAttribute("setbig") then
        local big = self:GetFrameRef("big")
        if big then
            big:SetAttribute("spell1", self:GetAttribute("spell1"))
            -- 武器附魔：大圖示也換成這個附魔的左鍵（主手）／右鍵（副手）巨集
            local m1 = self:GetAttribute("macrotext1")
            if m1 then
                big:SetAttribute("macrotext1", m1)
                big:SetAttribute("macrotext2", self:GetAttribute("macrotext2"))
            end
        end
    end
]]

-- 依「面板外觀」設定排好一列（只在戰鬥外呼叫：裡面有可施放的按鈕）
-- noKey＝這一框沒有任何一列綁了按鍵：不留按鍵那一欄（圖示直接靠左）
local function ApplyRowLayout(r, noKey)
    local L = Layout()
    local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    r:SetHeight(RowH())
    -- 亮度
    r.hl:SetTexture(1, 0.8, 0.1, (L.brightHl or 25) / 100)
    r.bar:SetTexture(1, 0.8, 0.1, (L.brightBar or 45) / 100)
    local x = 4
    -- 按鍵文字
    if L.keyOn and not noKey then
        r.key:SetFont(font, L.keySize, "THICKOUTLINE")
        r.key:SetWidth(L.keyW)
        r.key:ClearAllPoints()
        r.key:SetPoint("LEFT", r, "LEFT", x, 0)
        r.key:Show()
        x = x + L.keyW + 4
    else
        r.key:Hide()
    end
    -- 大圖示（可點擊）
    local b = L.bigSize
    r.iconFrame:SetWidth(b)
    r.iconFrame:SetHeight(b)
    r.iconFrame:ClearAllPoints()
    r.iconFrame:SetPoint("LEFT", r, "LEFT", x, 0)
    r.glow:SetWidth(b * 1.85)
    r.glow:SetHeight(b * 1.85)
    r.cast:SetWidth(b)
    r.cast:SetHeight(b)
    r.cast:ClearAllPoints()
    r.cast:SetPoint("LEFT", r, "LEFT", x, 0)
    if L.bigOn then
        r.iconFrame:Show()
        x = x + b + 8
    else
        r.iconFrame:Hide()
        r.cast:Hide()
    end
    -- 序列名稱
    r.label:ClearAllPoints()
    r.label:SetPoint("LEFT", r, "LEFT", x, 0)
    r.label:SetWidth(L.textW)
    r.label:SetFont(font, L.textSize, "")
    r.label:SetShadowOffset(1, -1)
    if L.textOn then
        r.label:Show()
        x = x + L.textW + 4
    else
        r.label:Hide()
    end
    -- 小圖示
    local s = L.miniSize
    for k = 1, MINI do
        local m = r.queue[k]
        m:SetWidth(s)
        m:SetHeight(s)
        m.cur:SetWidth(s * 1.8)
        m.cur:SetHeight(s * 1.8)
        m.mc:SetWidth(s * 1.6)
        m.mc:SetHeight(s * 1.6)
        m:ClearAllPoints()
        m:SetPoint("LEFT", r, "LEFT", x + (k - 1) * (s + L.miniGap), 0)
        if not L.miniOn then m:Hide() end
    end
end
local function GetRow(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, f)
    r:SetHeight(RowH())
    r:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -HEADER_H - (i - 1) * RowH())
    r:SetPoint("RIGHT", f, "RIGHT", -6, 0)
    r:RegisterForClicks("RightButtonUp")
    r:RegisterForDrag("LeftButton")
    -- 拖曳這一列＝拖曳它所在的框
    r:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        self:GetParent():StartMoving()
    end)
    r:SetScript("OnDragStop", function(self)
        local p = self:GetParent()
        if p.save then p.save() end
    end)
    r:SetScript("OnClick", function(self) ShowRowMenu(self) end)

    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:SetTexture(1, 0.8, 0.1, 0.25)

    -- 跑馬燈：兩道白光（各 7 個光點，越後面越淡）繞著外框跑
    r.ants = CreateFrame("Frame", nil, r)
    r.ants:SetAllPoints()
    r.ants:SetFrameLevel(r:GetFrameLevel() + 12)
    r.ants:Hide()
    r.ants.dots = {}
    for c = 1, 2 do
        for d = 1, 7 do
            local t = r.ants:CreateTexture(nil, "OVERLAY")
            t:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
            t:SetBlendMode("ADD")
            local s = (d == 1) and 5 or 4
            t:SetWidth(s)
            t:SetHeight(s)
            t:SetVertexColor(1, 1, 1, 1 - (d - 1) * 0.13)
            r.ants.dots[#r.ants.dots + 1] = { tex = t, comet = c, idx = d }
        end
    end

    -- 進度條：跟亮燈同一種淡黃色，靠右，buff 時間越少越寬
    r.bar = r:CreateTexture(nil, "BACKGROUND")
    r.bar:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
    r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    r.bar:SetTexture(1, 0.8, 0.1, 0.45) -- 淡黃色進度條（亮一點比較好看清楚）
    r.bar:Hide()

    r.key = r:CreateFontString(nil, "OVERLAY")
    r.key:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 20, "THICKOUTLINE")
    r.key:SetPoint("LEFT", 4, 0)
    r.key:SetWidth(44)
    r.key:SetJustifyH("CENTER")

    r.iconFrame = CreateFrame("Frame", nil, r)
    r.iconFrame:SetWidth(RowH() - 6)
    r.iconFrame:SetHeight(RowH() - 6)
    r.iconFrame:SetPoint("LEFT", r.key, "RIGHT", 4, 0)
    r.icon = r.iconFrame:CreateTexture(nil, "ARTWORK")
    r.icon:SetAllPoints()
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.cd = CreateFrame("Cooldown", nil, r.iconFrame, "CooldownFrameTemplate")
    r.cd:SetAllPoints()
    r.glow = r.iconFrame:CreateTexture(nil, "OVERLAY")
    r.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    r.glow:SetBlendMode("ADD")
    r.glow:SetWidth((RowH() - 6) * 1.85)
    r.glow:SetHeight((RowH() - 6) * 1.85)
    r.glow:SetPoint("CENTER")
    r.glow:SetVertexColor(1, 0.8, 0.2)

    -- 大圖示右下角的小圖示：元素呼喚這一系會放的圖騰（只有圖騰列用）
    r.mcFrame = CreateFrame("Frame", nil, r)
    r.mcFrame:SetWidth(16)
    r.mcFrame:SetHeight(16)
    r.mcFrame:SetPoint("BOTTOMRIGHT", r.iconFrame, "BOTTOMRIGHT", 3, -3)
    r.mcFrame:SetFrameLevel(r:GetFrameLevel() + 8) -- 蓋在可點擊的大圖示上面（只顯示，不擋滑鼠）
    r.mcFrame:EnableMouse(false)
    r.mcBorder = r.mcFrame:CreateTexture(nil, "BACKGROUND")
    r.mcBorder:SetPoint("TOPLEFT", -1, 1)
    r.mcBorder:SetPoint("BOTTOMRIGHT", 1, -1)
    r.mcBorder:SetTexture(0.2, 0.6, 1, 1)
    r.mcIcon = r.mcFrame:CreateTexture(nil, "ARTWORK")
    r.mcIcon:SetAllPoints()
    r.mcIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.mcFrame:Hide()

    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.label:SetPoint("LEFT", r.iconFrame, "RIGHT", 8, 0)
    r.label:SetWidth(118)
    r.label:SetJustifyH("LEFT")

    -- 大圖示可點擊：等於按這一行的按鍵（照序列施放）
    -- 可施放的按鈕直接對齊整行（固定距離、固定大小）；跟著文字定位時遊戲算不出位置，會看不到也點不到
    local ICON_X = 4 + 44 + 4                      -- 按鍵文字寬 44，前後間距 4
    r.cast = CreateFrame("Button", "SeqCastPanelCast" .. i, r, "SecureActionButtonTemplate")
    r.cast:SetWidth(RowH() - 6)
    r.cast:SetHeight(RowH() - 6)
    r.cast:SetPoint("LEFT", r, "LEFT", ICON_X, 0)
    r.cast:SetFrameLevel(r.iconFrame:GetFrameLevel() + 3)
    r.cast:RegisterForClicks("AnyUp")
    r.cast:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    r.cast:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if r.name and EXTRAS[r.name] then
            GameTooltip:SetText(ExtraLabel(r.name))
            GameTooltip:AddLine("左鍵：施放 " .. tostring(self:GetAttribute("spell1") or "?") ..
                (self:GetAttribute("macrotext2") and "（主手）" or ""), 0.2, 1, 0.2)
            if self:GetAttribute("macrotext2") then
                GameTooltip:AddLine("右鍵：施放 " .. tostring(self:GetAttribute("spell1") or "?") .. "（副手，雙持時）", 0.4, 0.7, 1)
            end
            GameTooltip:AddLine("點後面的小圖示可以換成別的；右鍵這一列可切換大圖示顯示模式", 0.7, 0.7, 0.7, true)
            if KeyBoardBarAPI then GameTooltip:AddLine("拖曳：拖到「鍵盤快捷列」的按鍵上＝把這個技能綁到那顆鍵", 0.7, 0.7, 0.7, true) end
            GameTooltip:AddLine("中鍵拖曳：拖出來變成獨立快捷", 0.4, 0.8, 1, true)
            GameTooltip:Show()
            return
        end
        GameTooltip:SetText(ns.SequenceLabel(r.name or ""))
        GameTooltip:AddLine("點擊：等於按 " .. (ns.SeqKeyText(r.name) or "這個序列") .. "（照序列施放）", 0.2, 1, 0.2)
        if KeyBoardBarAPI then GameTooltip:AddLine("拖曳：拖到「鍵盤快捷列」的按鍵上＝把整個序列綁到那顆鍵", 0.7, 0.7, 0.7, true) end
        GameTooltip:AddLine("中鍵拖曳：拖出來變成獨立快捷（整個序列照順序放）", 0.4, 0.8, 1, true)
        local sd = SeqCastDB.seqs[r.name or ""]
        if sd and sd.text and sd.text:find("button:2", 1, true) then
            if ns.UsesLast(sd) then
                GameTooltip:AddLine("左鍵（或直接按鍵）：放在上一個目標" .. (sd.lastTarget and ("（" .. sd.lastTarget .. "）") or "（還沒記住）"), 0.2, 1, 0.2, true)
                GameTooltip:AddLine("Shift＋左鍵（或 Shift＋按鍵）：滑鼠指向／目前友方目標，並記住成新的上一個目標", 0.4, 0.8, 1, true)
                GameTooltip:AddLine("右鍵：這一次對目前的友方目標放（不記住）", 1, 0.8, 0.3, true)
            else
                GameTooltip:AddLine("右鍵：用巨集裡「右鍵點擊」的條件", 0.4, 0.7, 1, true)
            end
        end
        GameTooltip:Show()
    end)
    r.cast:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- 拖曳大圖示：整個序列拖到「鍵盤快捷列」的某顆鍵上放開＝綁到那顆鍵
    r.cast:RegisterForDrag("LeftButton", "MiddleButton")
    r.cast:SetScript("OnDragStart", function(self, button)
        if InCombatLockdown() or not r.name then
            if button == "MiddleButton" and K.Floats then K.Floats.TearOff(nil) end   -- 戰鬥中：提示不能拖
            return
        end
        -- 中鍵：拖出來變成獨立快捷（序列＝整個序列照順序放；特殊列＝大圖示目前的技能）
        if button == "MiddleButton" then
            if K.Floats then
                if EXTRAS[r.name] then
                    local sp = self:GetAttribute("spell1")
                    -- 圖騰列：記住是哪一系，之後圖示／施放跟著「目前放置」的圖騰換
                    local tot = EXTRAS[r.name].kind == "totem" and r.name or nil
                    if sp then K.Floats.TearOff({ spell = sp, totem = tot }) end
                else
                    K.Floats.TearOff({ seq = r.name })
                end
            end
            return
        end
        -- 特殊列：拖的是大圖示「現在會放的技能」；序列：拖整個序列
        if EXTRAS[r.name] then
            local sp = self:GetAttribute("spell1")
            if not sp then return end
            K.dragSpell = sp
        else
            K.dragSeq = r.name
        end
        K.dragIcon.tex:SetTexture(r.icon:GetTexture() or "Interface\\Icons\\INV_Misc_QuestionMark")
        K.dragIcon:Show()
        GameTooltip:Hide()
    end)
    r.cast:SetScript("OnDragStop", function(self)
        if K.Floats and K.Floats.moving then K.Floats.StopMoving() return end
        K.dragIcon:Hide()
        local name, spell = K.dragSeq, K.dragSpell
        K.dragSeq, K.dragSpell = nil, nil
        if not (name or spell) then return end
        local target = GetMouseFocus()
        if spell then
            if KeyBoardBarAPI and KeyBoardBarAPI.DropSpell and KeyBoardBarAPI.DropSpell(target, spell) then return end
            if target ~= self then ns.Print("要放在「鍵盤快捷列」的按鍵上才會綁定（/kb 打開鍵盤快捷列）。") end
            return
        end
        if KeyBoardBarAPI and KeyBoardBarAPI.DropSequence and KeyBoardBarAPI.DropSequence(target, name) then return end
        if target == self then return end
        ns.Print(KeyBoardBarAPI and "要放在「鍵盤快捷列」的按鍵上才會綁定（/kb 打開鍵盤快捷列）。"
            or "沒有安裝「鍵盤快捷列」插件：請用 /sc →「綁定按鍵」設定按鍵。")
    end)

    -- 步驟／技能小圖示（固定順序，框起來的是目前輪到的；點擊可直接施放）
    r.queue = {}
    local MINI_X = ICON_X + (RowH() - 6) + 8 + 118 + 4  -- 大圖示 → 間距 8 → 文字寬 118 → 間距 4
    for k = 1, MINI do
        local m = CreateSecureMini(r, 22, "SeqCastPanelQ" .. i .. "_" .. k)
        m:SetPoint("LEFT", r, "LEFT", MINI_X + (k - 1) * 24, 0)
        m:SetFrameLevel(r:GetFrameLevel() + 3)
        -- 圖騰／姿態列：點了之後大圖示變成這個
        if SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(m, "big", r.cast) end
        SecureHandlerWrapScript(m, "OnClick", panelHeader, SETBIG)
        m:HookScript("OnClick", function(self, button)
            if button == "LeftButton" and self:GetAttribute("setbig") and r.name then
                SeqCastDB.lastExtra = SeqCastDB.lastExtra or {}
                SeqCastDB.lastExtra[r.name] = self:GetAttribute("spell1")
            end
        end)
        r.queue[k] = m
    end
    ApplyRowLayout(r)
    rows[i] = r
    return r
end

------------------------------------------------------------
-- 排序：主要序列 → 範本順序 → 名稱
------------------------------------------------------------
-- 面板排序：使用者排過的順序優先（依職業＋天賦分開記）；沒排過的：主序列 → 範本順序 → 圖騰／姿態列
local function OrderKey()
    return ns.MyClass() .. ":" .. (ns.CurrentSpec() or 0)
end

local function Order(name)
    local saved = SeqCastDB.panelOrder and SeqCastDB.panelOrder[OrderKey()]
    if saved then
        for i, n in ipairs(saved) do
            if n == name then return i end
        end
    end
    local base = saved and 10000 or 0
    if name == ns.GetPrimarySeq() then return base end
    -- 設定視窗清單裡拖曳排過的順序（天賦專用的在前、所有天賦共用的在後）
    local d = SeqCastDB.seqs[name]
    local lo = d and SeqCastDB.listOrder and SeqCastDB.listOrder[ns.GroupKey(d)]
    if lo then
        for i, n in ipairs(lo) do
            if n == name then return base + (d.spec and 100 or 300) + i end
        end
    end
    for i, t in ipairs(ns.TEMPLATES or {}) do
        if t.key == name then return base + i end
    end
    for i, id in ipairs(EXTRA_ORDER) do
        if id == name then return base + 5000 + i end
    end
    return base + 1000
end

-- 拖拉排列視窗用：每一列（依顯示順序）＋在第幾框＋有沒有顯示
--   也列出取消「顯示」的、和整框隱藏的那幾框裡的（目前職業／天賦能用的序列、這個職業的圖騰／姿態列），才能再勾回來
--   shown＝這一列自己的勾選（跟整框顯示無關）
function K.CurrentList()
    local names, seen, own = {}, {}, {}
    for _, n in ipairs(list) do names[#names + 1] = n seen[n] = true own[n] = true end
    for n, d in pairs(SeqCastDB.seqs) do
        if not seen[n] and ns.SeqIsActive(n) then
            names[#names + 1] = n
            own[n] = d.panel ~= false
        end
    end
    for _, id in ipairs(EXTRA_ORDER) do
        local ex = EXTRAS[id]
        if not seen[id] and not (ex.class and ex.class ~= ns.MyClass()) and #ExtraEntries(id) > 0 then
            names[#names + 1] = id
            own[id] = not (SeqCastDB.panelExtras and SeqCastDB.panelExtras[id] == false)
        end
    end
    table.sort(names, function(x, y)
        local ox, oy = Order(x), Order(y)
        if ox ~= oy then return ox < oy end
        return x < y
    end)
    local out = {}
    for _, n in ipairs(names) do
        local label, icon
        if EXTRAS[n] then
            label = ExtraLabel(n)
            local ents = ExtraEntries(n)
            icon = ents and ents[1] and ents[1].tex
        else
            label = ns.SequenceLabel(n)
            icon = ns.SequenceIcon(n)
        end
        out[#out + 1] = { name = n, panel = PanelOf(n), label = label, icon = icon, shown = own[n] or false }
    end
    return out
end

-- 整框顯示／隱藏（第 1～4 框）：只存 panelHide[框]，不動每一列自己的勾選
function K.PanelHidden(n)
    return (SeqCastDB.panelHide and SeqCastDB.panelHide[n]) and true or false
end
function K.SetPanelHidden(n, hidden)
    if InCombatLockdown() then
        ns.Print("戰鬥中不能調整面板，脫離戰鬥再改。")
        return false
    end
    SeqCastDB.panelHide = SeqCastDB.panelHide or {}
    if hidden then SeqCastDB.panelHide[n] = true else SeqCastDB.panelHide[n] = nil end
    K.Refresh()
    return true
end

-- 拖拉排列視窗的「顯示」勾勾：取消＝不上浮動面板（序列：panel = false；圖騰／姿態列：panelExtras = false）
function K.SetShown(name, v)
    if InCombatLockdown() then
        ns.Print("戰鬥中不能調整面板，脫離戰鬥再改。")
        return false
    end
    if EXTRAS[name] then
        SeqCastDB.panelExtras = SeqCastDB.panelExtras or {}
        if v then SeqCastDB.panelExtras[name] = nil else SeqCastDB.panelExtras[name] = false end
    else
        local d = SeqCastDB.seqs[name]
        if not d then return false end
        if not v then d.panel = false elseif d.panel == false then d.panel = nil end
    end
    K.Refresh()
    return true
end
K.MAX_PANELS = MAX_PANELS

-- 拖拉排列視窗用：cols[1～4] = { 名稱… }，照這個存「第幾框」和順序
function K.ApplyArrangement(cols)
    if InCombatLockdown() then
        ns.Print("戰鬥中不能調整面板，脫離戰鬥再排。")
        return false
    end
    SeqCastDB.panelAssign = SeqCastDB.panelAssign or {}
    SeqCastDB.panelOrder = SeqCastDB.panelOrder or {}
    local order = {}
    for p = 1, MAX_PANELS do
        for _, n in ipairs(cols[p] or {}) do
            SeqCastDB.panelAssign[n] = (p > 1) and p or nil
            order[#order + 1] = n
        end
    end
    SeqCastDB.panelOrder[OrderKey()] = order
    K.Refresh()
    return true
end
-- 右鍵「上移／下移」：把目前順序存起來再交換
function K.MoveRow(name, dir)
    if InCombatLockdown() then
        ns.Print("戰鬥中不能調整面板順序。")
        return
    end
    local cur = {}
    for i, n in ipairs(list) do cur[i] = n end
    for i, n in ipairs(cur) do
        if n == name then
            local j = i + dir
            if j >= 1 and j <= #cur then cur[i], cur[j] = cur[j], cur[i] end
            break
        end
    end
    SeqCastDB.panelOrder = SeqCastDB.panelOrder or {}
    SeqCastDB.panelOrder[OrderKey()] = cur
    K.Refresh()
end

local function Primary()
    local p = ns.GetPrimarySeq()
    if p and listed[p] then return p end
    for _, n in ipairs(list) do
        if n:sub(1, 1) ~= "@" then return n end -- 跳過圖騰／姿態列
    end
end

-- 提示規則要找的 debuff 名稱（由技能 ID 轉成本地化名稱，快取）
local nameCache = {}
local function DebuffNames(d)
    local set = nameCache[d]
    if set then return set end
    set = {}
    if d.debuff then set[d.debuff] = true end
    for _, id in ipairs(d.debuffIds or {}) do
        local n = GetSpellInfo(id)
        if n then set[n] = true end
    end
    nameCache[d] = set
    return set
end

-- 團隊共用（會互相頂掉或一起疊）的 debuff：目標身上只會有一個，誰上的都算「有了」
--   破甲攻擊、破甲、精靈之火（含野性）、獵人印記、聖騎士三種審判、元素／虛弱／語言詛咒、
--   挫志怒吼／咆哮、雷霆一擊、割碎（熊／豹）、蠍毒釘刺、碎裂投擲
local SHARED_DEBUFF_IDS = {
    7386, 58567, 8647, 770, 16857, 1130, 53338,
    20185, 20186, 20184, 20271, 53408, 53407,
    1490, 47865, 702, 50511, 1714, 11719,
    1160, 47437, 99, 48560, 6343, 47502,
    33878, 33876, 48564, 48566, 3043, 64382,
}
local sharedDebuff
local function IsSharedDebuff(name)
    if not sharedDebuff then
        sharedDebuff = {}
        for _, id in ipairs(SHARED_DEBUFF_IDS) do
            local n = GetSpellInfo(id)
            if n then sharedDebuff[n] = true end
        end
    end
    return name and sharedDebuff[name] or false
end
K.IsSharedDebuff = IsSharedDebuff

-- 效果一樣、名字不同的 debuff 算同一種（野性的精靈之火＝一般精靈之火、熊／豹割碎、破甲技能／效果、獵人印記各等級）
local DEBUFF_ALIAS_IDS = {
    { 770, 16857 },
    { 7386, 58567 },
    { 1130, 53338 },
    { 33878, 33876, 48564, 48566 },
}
local aliasOf
local function DebuffGroup(name)
    if not aliasOf then
        aliasOf = {}
        for _, ids in ipairs(DEBUFF_ALIAS_IDS) do
            local set = {}
            for _, id in ipairs(ids) do
                local n = GetSpellInfo(id)
                if n then set[n] = true end
            end
            for n in pairs(set) do aliasOf[n] = set end
        end
    end
    return aliasOf[name]
end

-- 技能放出去後，目標身上的 debuff 名字跟技能不一樣的：{ 技能, 它造成的 debuff… }
--   死亡騎士：冰結之觸 → 冰霜熱疫、瘟疫打擊 → 血魄瘟疫
local SPELL_DEBUFF_IDS = {
    { 45477, 55095 },
    { 45462, 55078 },
}
local appliedBy   -- [debuff 名字] = { [技能名字] = true }
local function AppliedBy(debuffName)
    if not appliedBy then
        appliedBy = {}
        for _, ids in ipairs(SPELL_DEBUFF_IDS) do
            local sp = GetSpellInfo(ids[1])
            for i = 2, #ids do
                local d = GetSpellInfo(ids[i])
                if sp and d then
                    appliedBy[d] = appliedBy[d] or {}
                    appliedBy[d][sp] = true
                end
            end
        end
    end
    return appliedBy[debuffName]
end
-- 這個技能會造成不同名字的 debuff 嗎
local function AppliesDebuff(spellName)
    AppliedBy("")
    for _, src in pairs(appliedBy) do if src[spellName] then return true end end
    return false
end

-- 目標身上這個技能的 debuff：剩餘秒數（沒有時間＝0）、層數；自己上的優先，共用的 debuff 別人上的也算
local function TargetDebuff(name)
    if not name or not UnitExists("target") then return end
    local group = DebuffGroup(name)
    local shared = group ~= nil or IsSharedDebuff(name)
    local best, bestC
    for i = 1, 40 do
        local n, _, _, count, _, _, exp, caster = UnitDebuff("target", i)
        if not n then break end
        local by = AppliedBy(n)
        if n == name or (group and group[n]) or (by and by[name]) then
            local left = (exp and exp > 0) and math.max(0, exp - GetTime()) or 0
            local c = (count and count > 0) and count or 1
            if caster == "player" then return left, c end
            if shared and not best then best, bestC = left, c end
        end
    end
    return best, bestC
end
K.TargetDebuff = TargetDebuff

-- 名稱集合裡有這個 debuff，或有跟它算同一種的（設定精靈之火，別人上的野性精靈之火也算）
local function InDebuffSet(set, n)
    if set[n] then return true end
    local g = DebuffGroup(n)
    if g then for a in pairs(g) do if set[a] then return true end end end
    local by = AppliedBy(n)   -- 集合裡是冰結之觸 → 目標身上的冰霜熱疫也算
    if by then for a in pairs(by) do if set[a] then return true end end end
    return false
end

-- 目標身上符合的 debuff 剩餘秒數（沒有則 nil）＋層數；anyCaster＝別人上的也算（共用的 debuff 一律算）
local function DebuffLeft(set, anyCaster)
    for i = 1, 40 do
        local name, _, _, count, _, _, expire, caster = UnitDebuff("target", i)
        if not name then return nil end
        if InDebuffSet(set, name) and (anyCaster or caster == "player" or IsSharedDebuff(name)) then
            local c = (count and count > 0) and count or 1
            if not expire or expire == 0 then return 999, c end
            return expire - GetTime(), c
        end
    end
end

-- 物品可用：身上有，且不在冷卻
local function ItemReady(id)
    if (GetItemCount(id) or 0) == 0 then return false end
    local start, dur = GetItemCooldown(id)
    return not (start and start > 0 and dur and dur > 1.5)
end

-- 規則要求的技能／物品是否可用
local function RuleReady(d)
    if d.readySpell then
        local sp = tonumber(d.readySpell) and GetSpellInfo(d.readySpell) or d.readySpell
        if not Usable(sp) then return false end
    end
    if d.readyItem and not ItemReady(d.readyItem) then return false end
    return true
end

-- 自己身上符合的 buff 剩餘秒數（任何人上的都算；沒有則 nil）
local function SelfBuffLeft(set)
    for i = 1, 40 do
        local name, _, _, _, _, _, expire = UnitBuff("player", i)
        if not name then return nil end
        if set[name] then
            if not expire or expire == 0 then return 999 end
            return expire - GetTime()
        end
    end
end

-- 名稱／技能 ID 清單 → 名稱集合（快取）
local function NameSet(list)
    local set = nameCache[list]
    if set then return set end
    set = {}
    for _, v in ipairs(list) do
        local n = tonumber(v) and GetSpellInfo(tonumber(v)) or v
        if n then set[n] = true end
    end
    nameCache[list] = set
    return set
end

-- 自己身上符合的 buff 層數（沒有則 nil；不能疊層的算 1）
local function SelfBuffCount(set)
    for i = 1, 40 do
        local name, _, _, count = UnitBuff("player", i)
        if not name then return nil end
        if set[name] then return (count and count > 0) and count or 1 end
    end
end

-- 目標或專注目標正在施放可以打斷的法術
local function EnemyCastingInterruptible()
    for _, u in ipairs({ "target", "focus" }) do
        if UnitExists(u) and UnitCanAttack("player", u) then
            local n, _, _, _, _, _, _, _, notInt = UnitCastingInfo(u)
            if not n then n, _, _, _, _, _, _, notInt = UnitChannelInfo(u) end
            if n and not notInt then return true end
        end
    end
    return false
end

local SpellOnCD
local AllOnCD -- 在下面定義（EvalAll 先用到）

-- 某個單位身上「我上的」buff：層數、剩餘秒數、總持續時間（沒有則 nil）
local function MyBuffOn(unit, spell)
    if not unit or not spell then return end
    for i = 1, 40 do
        local n, _, _, c, _, dur, exp, caster = UnitBuff(unit, i)
        if not n then return end
        if n == spell and caster == "player" then
            return (c and c > 0) and c or 1, (exp and exp > 0) and (exp - GetTime()) or nil, dur
        end
    end
end

-- 某個單位身上符合名稱集合的 buff／debuff：剩餘秒數、總持續時間（找不到回傳 nil）
local function AuraTimes(unit, set, isDebuff, mineOnly)
    local fn = isDebuff and UnitDebuff or UnitBuff
    for i = 1, 40 do
        local n, _, _, _, _, dur, exp, caster = fn(unit, i)
        if not n then return end
        if (set[n] or (isDebuff and InDebuffSet(set, n))) and (not mineOnly or caster == "player" or (isDebuff and IsSharedDebuff(n))) then
            if not exp or exp == 0 or not dur or dur == 0 then return 999, 0 end -- 沒有時間限制
            return exp - GetTime(), dur
        end
    end
end

local function FmtTime(s)
    if not s then return "" end
    if s >= 60 then return format("%d:%02d", math.floor(s / 60), math.floor(s % 60)) end
    return format("%.0f秒", s)
end

-- 平衡德魯伊的蝕（跟 WA 一樣的判斷）：
--   月蝕（48518，憤怒爆擊觸發，星火術 +40% 爆擊）、日蝕（48517，星火術爆擊觸發，憤怒 +40% 傷害）
--   觸發後 30 秒內不會再觸發同一種（buff 15 秒＋之後 15 秒冷卻）
--   月蝕身上有、或月蝕還在冷卻（而且之後沒有觸發日蝕）→ 該用星火術去觸發日蝕；日蝕反之用憤怒
local ECLIPSE = { lunar = { 48518 }, solar = { 48517 } }
local eclipseAt = {}
local function EclipseScan()
    for kind, ids in pairs(ECLIPSE) do
        local left, dur = AuraTimes("player", NameSet(ids), false, false)
        if left and dur and dur > 0 then eclipseAt[kind] = GetTime() + left - dur end
    end
end
local function EclipseWant(kind)
    EclipseScan()
    local other = (kind == "lunar") and "solar" or "lunar"
    local mine, theirs = eclipseAt[kind], eclipseAt[other]
    if not mine or GetTime() - mine >= 30 then return false end
    return not theirs or theirs < mine -- 另一種比較晚觸發 → 換那一邊
end
K.EclipseWant = function(kind) return EclipseWant(kind) end

-- 「上次施放的目標」狀態：上次的人身上我的 buff 沒了／快沒了／層數不夠 → true
local function LastTargetNeeds(seqName, d)
    local sd = SeqCastDB.seqs[seqName]
    local unit = sd and ns.UnitByName(sd.lastTarget)
    if not unit or not sd.trackSpell then return true end
    local c, left = MyBuffOn(unit, sd.trackSpell)
    if not c then return true end
    if left and left <= (d.lastRefresh or 0) then return true end
    if d.lastStacks and c < d.lastStacks then return true end
    return false
end

-- 面板第二行要顯示的狀態文字：上次目標的 buff，或自己身上的 buff（水之盾）
local function StatusText(name)
    local sd = SeqCastDB.seqs[name]
    if ns.UsesLast(sd) then
        if not sd.lastTarget then return "|cff888888尚未施放（施放後會記住目標）|r" end
        local unit = ns.UnitByName(sd.lastTarget)
        if not unit then return "|cff888888" .. sd.lastTarget .. "（不在隊伍）|r" end
        local c, left = MyBuffOn(unit, sd.trackSpell)
        if not c then return "|cff88ff88" .. sd.lastTarget .. "|r |cffff4040沒有|r" end
        return format("|cff88ff88%s|r %s%s", sd.lastTarget, c > 1 and (c .. "層 ") or "", FmtTime(left))
    end
    local r = SeqCastDB.dots and SeqCastDB.dots[name]
    local ids = r and (r.missBuff or r.selfBuffIds)
    if ids then
        local set = NameSet(ids)
        local c = SelfBuffCount(set)
        if not c then return "|cffff4040身上沒有|r" end
        return format("|cff88ff88身上有|r %s%s", c > 1 and (c .. "層 ") or "", FmtTime(SelfBuffLeft(set)))
    end
    -- 目標身上的 debuff 有設層數條件（破甲攻擊）：顯示層數與剩餘時間
    if r and r.missDebuff and r.debuffStacksBelow then
        if not (UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")) then return end
        local left, c = DebuffLeft(NameSet(r.missDebuff), not r.mine)
        if not left then return "|cffff4040目標沒有|r" end
        local col = (c or 1) < r.debuffStacksBelow and "|cffffaa00" or "|cff88ff88"
        return format("%s目標 %d 層|r %s", col, c or 1, FmtTime(left))
    end
    -- 共用的 debuff（精靈之火、破甲、獵人印記…）沒設條件也顯示：目標身上的層數與剩餘時間（誰上的都算）
    if not (r and r.missDebuff) and UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        local e = StaticEntries(name, 1)[1]
        local sp = e and e.spell and (GetSpellInfo(e.spell) or e.spell)
        if sp and (DebuffGroup(sp) or IsSharedDebuff(sp) or AppliesDebuff(sp)) then
            local left, c = TargetDebuff(sp)
            if left then
                return format("|cff88ff88目標 %s|r%s", c > 1 and (c .. " 層 ") or "", left > 0 and FmtTime(left) or "")
            end
        end
    end
end
K.StatusText = StatusText

-- 自訂亮燈條件（在介面「亮燈條件」設定，all＝true）：勾選的條件「全部」成立才亮
local function EvalAll(d, hasTarget, inCombat, seqName)
    local count = 0
    local function need(ok)
        count = count + 1
        return ok
    end
    if d.combat and not need(inCombat) then return false end
    if d.ready then
        -- 可以是好幾個（任一可用就算，例如嗜血術／英勇氣概：只會學會其中一個）
        local list = type(d.ready) == "table" and d.ready or { d.ready }
        local any = false
        for _, x in ipairs(list) do
            local sp = tonumber(x) and GetSpellInfo(tonumber(x)) or x
            if sp and GetSpellInfo(sp) and Usable(sp) then any = true break end
        end
        if not need(any) then return false end
    end
    if d.readyItem and not ItemReady(d.readyItem) then return false end
    if d.whenOnCD and not AllOnCD(d.whenOnCD) then return false end
    if d.interrupt and not need(EnemyCastingInterruptible()) then return false end
    if d.missDebuff then
        if not need(hasTarget) then return false end
        local left, c = DebuffLeft(NameSet(d.missDebuff), not d.mine)
        -- 層數不夠（例如破甲攻擊少於 5 層）也算「要補」
        local low = d.debuffStacksBelow and left and (c or 1) < d.debuffStacksBelow
        if left and left > (d.refresh or 0) and not low then return false end
    end
    if d.missBuff then
        count = count + 1
        local left = SelfBuffLeft(NameSet(d.missBuff))
        if left and left > (d.refreshBuff or 0) then return false end
    end
    if d.hasBuff then
        local c = SelfBuffCount(NameSet(d.hasBuff))
        if not need(c ~= nil and c >= (d.minStacks or 1)) then return false end
    end
    if d.hpBelow then
        if not need(hasTarget and UnitHealth("target") / math.max(UnitHealthMax("target"), 1) * 100 <= d.hpBelow) then
            return false
        end
    end
    if d.manaBelow and not need(UnitMana("player") / math.max(UnitManaMax("player"), 1) * 100 <= d.manaBelow) then
        return false
    end
    -- 我自己的血量（聖盾術、聖療術這類保命技能）
    if d.myHpBelow and not need(UnitHealth("player") / math.max(UnitHealthMax("player"), 1) * 100 <= d.myHpBelow) then
        return false
    end
    if d.powerAbove and not need((UnitMana("player") or 0) >= d.powerAbove) then return false end
    if d.comboAbove and not need(hasTarget and (GetComboPoints("player", "target") or 0) >= d.comboAbove) then
        return false
    end
    if d.boss and not need(hasTarget and (UnitClassification("target") == "worldboss" or UnitLevel("target") == -1)) then
        return false
    end
    -- 目標（敵人）沒有在打我：坦克的嘲諷技能
    if d.notTanking and not need(hasTarget and UnitCanAttack("player", "target") and UnitExists("targettarget")
        and not UnitIsUnit("targettarget", "player")) then
        return false
    end
    if d.lastTarget and not need(LastTargetNeeds(seqName, d)) then return false end
    if d.form and GetShapeshiftForm() ~= d.form then return false end
    if d.eclipse and not need(EclipseWant(d.eclipse)) then return false end
    return count > 0 -- 一個條件都沒勾就不亮
end

-- 需要提示的序列
--   dotNeed：輸出類（缺 DoT/debuff 等）→ 橘紅色，會讓主輸出變暗、排進「接下來」
--   cdNeed ：冷卻類（爆發、回魔）→ 藍色，條件成立就亮，跟輸出循環分開
local dotNeed = {}
local cdNeed = {}
-- whenOnCD 可以是一個技能，或好幾個（全部都在冷卻中才算）
function AllOnCD(x)
    if type(x) == "table" then
        for _, id in ipairs(x) do
            if not SpellOnCD(id) then return false end
        end
        return true
    end
    return SpellOnCD(x)
end
K.AllOnCD = function(x) return AllOnCD(x) end

function SpellOnCD(id)
    local name = GetSpellInfo(id)
    if not name then return false end
    local start, dur = GetSpellCooldown(name)
    return start and start > 0 and dur and dur > 1.5
end

local function CheckDots()
    wipe(dotNeed)
    wipe(cdNeed)
    local hasTarget = UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
    local inCombat = UnitAffectingCombat("player")
    for seq, d in pairs(SeqCastDB.dots or {}) do
        if listed[seq] and d.all then
            -- 自訂條件
            if EvalAll(d, hasTarget, inCombat, seq) then
                if d.cd then cdNeed[seq] = true else dotNeed[seq] = true end
            end
        elseif listed[seq] and d.cd then
            local ok = RuleReady(d)
            if ok and d.form and GetShapeshiftForm() ~= d.form then ok = false end
            if ok and d.whenOnCD and not AllOnCD(d.whenOnCD) then ok = false end
            if ok and d.manaBelow then
                local mana = UnitMana("player") / math.max(UnitManaMax("player"), 1) * 100
                ok = inCombat and mana <= d.manaBelow
            end
            if ok and d.boss then
                ok = hasTarget and (UnitClassification("target") == "worldboss" or UnitLevel("target") == -1)
            end
            if ok and d.hpBelow then
                ok = hasTarget and UnitHealth("target") / math.max(UnitHealthMax("target"), 1) * 100 <= d.hpBelow
            end
            if ok then cdNeed[seq] = true end
        elseif listed[seq] then
            -- 觸發條件（任一成立）
            local need, hasTrig = false, false
            if d.debuff or d.debuffIds then
                hasTrig = true
                if hasTarget then
                    local left = DebuffLeft(DebuffNames(d), d.anyCaster)
                    if (not left) or left <= (d.refresh or 0) then need = true end
                end
            end
            if d.selfBuffIds then
                hasTrig = true
                local set = nameCache[d.selfBuffIds]
                if not set then
                    set = {}
                    for _, id in ipairs(d.selfBuffIds) do
                        local n = GetSpellInfo(id)
                        if n then set[n] = true end
                    end
                    nameCache[d.selfBuffIds] = set
                end
                local left = SelfBuffLeft(set)
                if (not left) or left <= (d.refresh or 0) then need = true end
            end
            if d.hpBelow then
                hasTrig = true
                if hasTarget and UnitHealth("target") / math.max(UnitHealthMax("target"), 1) * 100 <= d.hpBelow then
                    need = true
                end
            end
            if d.boss then
                hasTrig = true
                if hasTarget and (UnitClassification("target") == "worldboss" or UnitLevel("target") == -1) then
                    need = true
                end
            end
            if d.manaBelow then
                hasTrig = true
                if inCombat and UnitMana("player") / math.max(UnitManaMax("player"), 1) * 100 <= d.manaBelow then
                    need = true
                end
            end
            -- 只有「門檻」的規則（連擊點、能量、技能可用）：要有敵對目標
            if not hasTrig then need = hasTarget end
            -- 門檻（全部要成立）
            if need and d.comboAbove and (GetComboPoints("player", "target") or 0) < d.comboAbove then need = false end
            if need and d.powerAbove and (UnitMana("player") or 0) < d.powerAbove then need = false end
            if need and d.form and GetShapeshiftForm() ~= d.form then need = false end
            if need and (d.readySpell or d.readyItem) and not RuleReady(d) then need = false end
            if need then dotNeed[seq] = true end
        end
    end
end

-- 進度：這一列的 buff／DoT／圖騰「已經過了多少」（0＝剛上、1＝沒了）；不適用回傳 nil
local function RowProgress(name)
    local function frac(left, dur)
        if not left then return 1 end            -- 沒有 → 全亮
        if not dur or dur <= 0 then return 0 end -- 沒有時間限制 → 不顯示
        return math.max(0, math.min(1, 1 - left / dur))
    end
    local ex = EXTRAS[name]
    if ex then
        if ex.kind == "imbue" then
            -- 主手附魔剩餘時間（附魔都是 30 分鐘）；沒有主手附魔＝全亮
            local hasMH, mhLeft = GetWeaponEnchantInfo()
            if not hasMH then return 1 end
            return frac((mhLeft or 0) / 1000, 1800)
        end
        if ex.kind ~= "totem" then return nil end
        local have, tname, start, dur = GetTotemInfo(ex.slot)
        if not (have and tname and tname ~= "") then return 1 end
        return frac(start + dur - GetTime(), dur)
    end
    local sd = SeqCastDB.seqs[name]
    if not sd then return nil end
    local rule = SeqCastDB.dots and SeqCastDB.dots[name]
    -- 亮燈條件裡自訂的進度條：追蹤指定的 buff／debuff，在指定單位身上
    if rule and rule.barNames then
        local unit
        if rule.barUnit == "player" then
            unit = "player"
        elseif rule.barUnit == "last" then
            unit = ns.UnitByName(sd.lastTarget)
        else
            unit = "target"
        end
        if not unit or not UnitExists(unit) or UnitIsDead(unit) then return nil end
        local set = NameSet(rule.barNames)
        local left, dur = AuraTimes(unit, set, false, rule.barMine)
        if not left then left, dur = AuraTimes(unit, set, true, rule.barMine) end
        return frac(left, dur)
    end
    -- 上次目標身上我的 buff（大地之盾、聖光信標…）
    if ns.UsesLast(sd) and sd.trackSpell then
        local unit = ns.UnitByName(sd.lastTarget)
        if not unit then return 1 end
        local c, left, dur = MyBuffOn(unit, sd.trackSpell)
        if not c then return 1 end
        return frac(left, dur)
    end
    local r = SeqCastDB.dots and SeqCastDB.dots[name]
    if not r then return nil end
    -- 自己身上的 buff（水之盾、聖印、寒冬號角…）
    local selfIds = r.missBuff or r.selfBuffIds
    if selfIds then
        return frac(AuraTimes("player", NameSet(selfIds), false, false))
    end
    -- 目標身上的 DoT／debuff（沒有敵對目標時不顯示）
    local dIds = r.missDebuff or r.debuffIds
    if dIds then
        if not (UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")) then return nil end
        local mine
        if r.missDebuff then mine = r.mine else mine = not r.anyCaster end
        return frac(AuraTimes("target", NameSet(dIds), true, mine))
    end
    return nil
end

-- 沒有設定任何 buff／debuff 條件的序列：自動找「這個技能」留在目標（你的 debuff）或自己身上的效果
-- 找不到就不顯示（不會讓每一列都全亮）
local autoSet = {}
local function AutoProgress(name)
    local entries = StaticEntries(name, 1)
    local sp = entries[1] and entries[1].spell
    if not sp then return nil end
    wipe(autoSet)
    autoSet[sp] = true
    local left, dur
    if UnitExists("target") and UnitCanAttack("player", "target") then
        left, dur = AuraTimes("target", autoSet, true, true)
    end
    if not left then left, dur = AuraTimes("player", autoSet, false, true) end
    if not left or not dur or dur <= 0 then return nil end
    return math.max(0, math.min(1, 1 - left / dur))
end

-- 依進度畫淡黃色條：從右往左填滿
local function SetRowBar(r, fr)
    if fr and fr > 0.001 then
        local w = (r:GetWidth() or 0) * fr
        if w < 1 then w = 1 end
        r.bar:SetWidth(w)
        r.bar:Show()
    else
        r.bar:Hide()
    end
end

-- 圖騰／姿態／聖印列的外觀（每 0.2 秒；戰鬥中也可以）
local function UpdateExtraRow(r, id, pulseA)
    local ex = EXTRAS[id]
    -- 大圖示：點下去會放的那個（安全按鈕上的設定）；圖騰列改顯示「現在場上的圖騰」
    local bigSpell = r.cast:GetAttribute("spell1")
    local status, activeName
    local glowable = true   -- 詛咒、釘刺：沒有敵對目標時不亮
    r.cd:Hide()
    if r.cnt then r.cnt:SetText("") end   -- 這一格之前可能顯示過物品數量
    r.icon:SetDesaturated(false)
    if ex.kind == "totem" then
        local have, tname, start, dur = GetTotemInfo(ex.slot)
        if have and tname and tname ~= "" then
            activeName = tname
            status = "|cff88ff88" .. tname .. "|r " .. FmtTime(start + dur - GetTime())
            r.cd:SetCooldown(start, dur)
            r.cd:Show()
        else
            status = "|cff888888沒有圖騰|r"
        end
    elseif ex.kind == "stance" then
        for i = 1, (GetNumShapeshiftForms() or 0) do
            local _, name, isActive = GetShapeshiftFormInfo(i)
            if isActive then activeName = name end
        end
        -- 小圖示的材質每次重新讀（取消形態後要變回原本的圖示）
        for k = 1, MINI do
            local e = r.queue[k] and r.queue[k].entry
            if e and e.form then
                local icon, name = GetShapeshiftFormInfo(e.form)
                e.tex = (name and select(3, GetSpellInfo(name))) or icon or e.tex
            end
        end
        status = activeName and ("|cff88ff88" .. activeName .. "|r") or "|cff888888目前沒有|r"
    elseif ex.kind == "imbue" then
        -- 主手／副手目前的附魔與剩餘時間；大圖示＝主手的（主手沒有就看副手）
        local hasMH, mhLeft, _, hasOH, ohLeft = GetWeaponEnchantInfo()
        local mh = hasMH and (WeaponImbue(16, ex.ids) or "附魔")
        local oh = hasOH and (WeaponImbue(17, ex.ids) or "附魔")
        local parts = {}
        if mh then parts[#parts + 1] = "|cff88ff88主手 " .. mh:gsub("%s*武器$", "") .. "|r " .. FmtTime((mhLeft or 0) / 1000) end
        if oh then parts[#parts + 1] = "|cff88ff88副手 " .. oh:gsub("%s*武器$", "") .. "|r " .. FmtTime((ohLeft or 0) / 1000) end
        activeName = (hasMH and WeaponImbue(16, ex.ids)) or (hasOH and WeaponImbue(17, ex.ids)) or nil
        status = (#parts > 0) and table.concat(parts, " ") or "|cffff4040沒有附魔|r"
    elseif ex.kind == "pet" then
        if not UnitExists("pet") then
            status = "|cff888888沒有寵物|r"
        elseif UnitIsDead("pet") then
            status = "|cffff4040寵物死亡|r"
        else
            local hp = math.floor(UnitHealth("pet") / math.max(UnitHealthMax("pet"), 1) * 100 + 0.5)
            local happy = GetPetHappiness and GetPetHappiness()
            local HAPPY = { "|cffff4040不高興|r", "|cffffff00滿足|r", "|cff88ff88快樂|r" }
            status = "|cff88ff88" .. (UnitName("pet") or "寵物") .. "|r " .. hp .. "%" .. (happy and HAPPY[happy] and (" " .. HAPPY[happy]) or "")
        end
    elseif ex.check == "track" then
        -- 追蹤：遊戲的追蹤清單裡目前開著的那一個
        for i = 1, (GetNumTrackingTypes and GetNumTrackingTypes() or 0) do
            local n, _, active = GetTrackingInfo(i)
            if active and n then
                for _, sid in ipairs(ex.ids) do
                    if GetSpellInfo(sid) == n then activeName = n end
                end
            end
        end
        status = activeName and ("|cff88ff88" .. activeName .. "|r") or ("|cff888888" .. ex.none .. "|r")
    elseif ex.check == "none" then
        -- 只是把同一類的技能放在一起（祝福、陷阱…）
        status = "|cff888888點小圖示施放|r"
    elseif ex.check == "debuff" then
        -- 詛咒、釘刺：目標身上「我上的」是哪一個（元素詛咒、蠍毒釘刺這類共用的，別人上的也算）
        if UnitExists("target") and UnitCanAttack("player", "target") then
            for i = 1, 40 do
                local n, _, _, _, _, _, _, caster = UnitDebuff("target", i)
                if not n then break end
                if caster == "player" or IsSharedDebuff(n) then
                    for _, sid in ipairs(ex.ids) do
                        if GetSpellInfo(sid) == n then activeName = n end
                    end
                end
                if activeName then break end
            end
            status = activeName and ("|cff88ff88" .. activeName .. "|r") or ("|cffff4040" .. (ex.none or "沒有") .. "|r")
        else
            status = "|cff888888沒有敵對目標|r"
            glowable = false
        end
    else
        -- 聖印列、守護列、護甲、護盾：身上目前是哪一個
        activeName = CurrentBuffIn(ex.ids)
        status = activeName and ("|cff88ff88" .. activeName .. "|r") or ("|cffff4040" .. (ex.none or "沒有") .. "|r")
    end
    r.key:SetText("")
    r:SetAlpha(1)
    r.hl:Hide()
    r.glow:Hide()
    r.antsWant = false
    r.ants:Hide()
    r.q = nil
    -- 光環、姿態、領域、聖印、守護、護甲、護盾：一個都沒有生效時發亮（橘紅色，跟缺 DoT 一樣）
    --   形態列（德魯伊、暗牧）、盜賊潛行平常本來就常常沒開，不亮
    local glowing = false
    if K.ExtraGlowOn(id) and glowable and not activeName and ex.kind ~= "totem" and ex.kind ~= "pet" then
        -- 跟「缺 DoT」一樣：橘紅色閃爍，而且會跟主輸出搶亮燈（主序列變暗）
        glowing = true
        local LB = Layout()
        r.hl:Show()
        r.glow:Show()
        r.glow:SetAlpha((pulseA or 1) * (LB.brightProc or 100) / 100)
        r.key:SetTextColor(1, 0.45, 0.2)
        r.glow:SetVertexColor(1, 0.3, 0.1)
        r.antsWant = LB.antsOn and true or false
        if r.antsWant then r.ants:Show() end
    end
    SetRowBar(r, RowProgress(id)) -- 圖騰剩餘時間（沒有圖騰＝全亮）
    local mcTex = ex.kind == "totem" and MultiCastTexture(ex.slot)
    local mcName
    local bigTex, activeTex
    for k = 1, MINI do
        local m = r.queue[k]
        local e = m.entry
        if e and m:IsShown() then
            -- 黃框：現在場上／生效中的（圖騰名稱可能帶等級，例如「灼熱圖騰 VII」，用開頭比對）
            local cur = activeName and (activeName == e.spell or activeName:find(e.spell, 1, true) == 1)
            SetMiniVisual(m, e, cur)
            if cur then activeTex = e.tex end
            if e.spell == bigSpell then bigTex = e.tex end
            -- 藍框：元素呼喚目前設定的圖騰（圖示相同就是它）
            if mcTex and e.tex and e.tex:lower() == mcTex then
                m.mc:Show()
                mcName = e.spell
            else
                m.mc:Hide()
            end
        else
            m.mc:Hide()
        end
    end
    if mcName then status = status .. "　|cff66aaff呼喚：" .. mcName .. "|r" end
    r.label:SetText(ExtraLabel(id) .. "\n" .. status)
    -- 大圖示右下角：元素呼喚會放的圖騰（直接用那一格的圖示）
    local rawMc = ex.kind == "totem" and GetActionTexture(MultiCastAction(ex.slot))
    if rawMc then
        r.mcIcon:SetTexture(rawMc)
        r.mcFrame:Show()
    else
        r.mcFrame:Hide()
    end
    -- 大圖示顯示模式（右鍵選單可切換）：
    --   active＝目前生效的（場上的圖騰、身上的守護／聖印、目前的形態；沒有就顯示上一次的）
    --   last  ＝上一次施放的（點下去會放的那個）
    local mode = SeqCastDB.extraBigMode and SeqCastDB.extraBigMode[id] or "active"
    local tex
    if mode == "active" then tex = activeTex or bigTex else tex = bigTex end
    r.icon:SetTexture(tex or (r.queue[1].entry and r.queue[1].entry.tex) or "Interface\\Icons\\INV_Misc_QuestionMark")
    return glowing
end

-- 更新圖示、冷卻與發亮狀態（每 0.2 秒）
local pulse = 0
local function UpdateRows()
    CheckDots()
    -- 觸發／DoT 提示：對應的技能放不出來（冷卻中、不能用）就先不亮
    for name in pairs(dotNeed) do
        if not NextSpell(name) then dotNeed[name] = nil end
    end
    for name in pairs(active) do
        if not NextSpell(name) then active[name] = nil end
    end
    local anyProc = next(active) ~= nil or next(dotNeed) ~= nil
    local primary = Primary()
    local a = 0.55 + 0.45 * math.sin(pulse * 6)
    -- 先更新圖騰／姿態／祝福…這些列：有一列「沒有生效」在發亮，就跟觸發一樣搶掉主序列的亮燈
    for i, name in ipairs(list) do
        if EXTRAS[name] and rows[i] and UpdateExtraRow(rows[i], name, a) then anyProc = true end
    end
    for i, name in ipairs(list) do
      local r = rows[i]
      if EXTRAS[name] then
        -- 上面已經更新過
      else
        r.mcFrame:Hide()
        local spell = NextSpell(name)
        local q = Queue(name, MINI)
        -- 都放不出來（冷卻、符文用完）：顯示輪到的那個技能和它的冷卻
        local shown = spell or PlannedSpell(name)
        -- 物品（/use 法力寶石、/use 13）：圖示、冷卻、剩餘數量都讀物品的
        local shownItem = shown and not GetSpellInfo(shown) and ItemIdOf(shown)
        if not shown and q[1] and q[1].item then shownItem = q[1].item end
        local tex = (shown and ActionTexture(shown)) or (shownItem and GetItemIcon(shownItem)) or (q[1] and q[1].tex) or ns.SequenceIcon(name)
        local sd = SeqCastDB.seqs[name]
        if sd and sd.icon and sd.iconFixed then tex = sd.icon end -- 自己選的圖示，一直顯示
        r.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        local start, dur = 0, 0
        if shownItem then start, dur = GetItemCooldown(shownItem)
        elseif shown then start, dur = ActionCooldown(shown) end
        ShowCD(r.cd, start, dur)
        -- 剩餘數量：可堆疊或有次數的物品（法力寶石、藥水、治療石…）
        if not r.cnt then
            local ov = CreateFrame("Frame", nil, r.iconFrame)
            ov:SetAllPoints()
            ov:SetFrameLevel(r.cd:GetFrameLevel() + 4)
            r.cnt = ov:CreateFontString(nil, "OVERLAY")
            r.cnt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")   -- 一定要先設字型，不然 SetText 會出錯
            r.cnt.size = 12
            r.cnt:SetPoint("BOTTOMRIGHT", -1, 2)
        end
        if shownItem then
            local n = GetItemCount(shownItem, nil, true) or 0
            local size = math.max(8, math.floor((r.iconFrame:GetWidth() or 20) * 0.38))
            if r.cnt.size ~= size then r.cnt:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE") r.cnt.size = size end
            -- 只有一個但有使用次數（法力寶石 3 次）：遊戲的 GetItemCount 算的是次數
            local stack = select(8, GetItemInfo(shownItem)) or 1
            if n == 0 then
                r.cnt:SetText("0") r.cnt:SetTextColor(1, 0.25, 0.25)
                r.icon:SetDesaturated(true)
            else
                r.cnt:SetText((n > 1 or stack > 1) and n or "") r.cnt:SetTextColor(1, 1, 1)
                r.icon:SetDesaturated(false)
            end
        else
            r.cnt:SetText("")
            r.icon:SetDesaturated(false)
        end
        -- 第一行：顯示名稱；第二行：狀態（上次目標的 buff／自己的 buff），沒有就顯示巨集名稱
        local st = StatusText(name)
        r.label:SetText(ns.SequenceLabel(name) .. "\n" .. (st or ("|cff888888" .. name .. "|r")))
        local isProc = active[name] or dotNeed[name]
        local isCD = cdNeed[name] and not isProc
        local lit = isProc or isCD or (not anyProc and name == primary)
        local LB = Layout()
        r:SetAlpha(lit and 1 or (LB.brightDim or 45) / 100)
        if lit then r.hl:Show() else r.hl:Hide() end
        -- 跑馬燈：觸發／缺 DoT 時（antsOn）、冷卻好了時（antsCD）
        r.antsWant = (isProc and LB.antsOn) or (isCD and LB.antsCD) or false
        if r.antsWant then r.ants:Show() else r.ants:Hide() end
        -- 進度條：顯示 buff／DoT 還剩多少（亮燈時也顯示）；序列設定 noBar＝不顯示
        local sdat = SeqCastDB.seqs[name]
        if sdat and sdat.noBar then
            r.bar:Hide()
        else
            local fr = RowProgress(name)
            if fr == nil then fr = AutoProgress(name) end
            if lit and fr and fr >= 0.999 then fr = nil end -- 亮燈中又完全沒有 → 不用整條塗滿
            SetRowBar(r, fr)
        end
        if isCD then
            -- 冷卻好了：藍色、不閃爍
            r.glow:Show()
            r.glow:SetAlpha((LB.brightCD or 80) / 100)
            r.glow:SetVertexColor(0.2, 0.6, 1)
            r.key:SetTextColor(0.4, 0.8, 1)
        elseif isProc then
            r.glow:Show()
            r.glow:SetAlpha(a * (LB.brightProc or 100) / 100)
            if active[name] then
                r.glow:SetVertexColor(1, 0.8, 0.2)   -- 觸發：金色
                r.key:SetTextColor(1, 0.85, 0.1)
            else
                r.glow:SetVertexColor(1, 0.3, 0.1)   -- 缺 DoT：橘紅色
                r.key:SetTextColor(1, 0.45, 0.2)
            end
        else
            r.glow:Hide()
            r.key:SetTextColor(0.3, 1, 0.3)
        end
        -- 斷法提示：現在該斷掉引導、改放這一列 → 白色亮光＋跑馬燈
        if K.clipRow == name and LB.clipPanel ~= false then
            r.glow:Show()
            r.glow:SetAlpha(a)
            r.glow:SetVertexColor(1, 1, 1)
            r.key:SetTextColor(1, 1, 1)
            r.ants:Show()
            r.antsWant = true
        end

        -- 這一行的輪巡順序（給「接下來」用）
        r.q = q
        -- 固定順序的小圖示：只更新外觀，框出目前輪到的
        local b = _G[ns.PREFIX .. name]
        local nextStep = b and b:GetAttribute("step") or 1
        local csNow
        for k = 1, MINI do
            local m = r.queue[k]
            local e = m.entry
            if e and m:IsShown() then
                local isCur
                if e.step then isCur = (e.step == nextStep) else isCur = (spell ~= nil and e.spell == spell) end
                -- 一串 castsequence：只框出這一串現在輪到的那個技能
                if isCur and e.cs then
                    if not csNow then
                        csNow = 1
                        if QueryCastSequence then
                            local ok, ci = pcall(QueryCastSequence, e.csBody)
                            ci = ok and tonumber(ci)
                            if ci and ci >= 1 then csNow = ci end
                        end
                    end
                    isCur = (e.cs == csNow)
                end
                SetMiniVisual(m, e, isCur)
            end
        end
      end -- 序列列結束
    end

    -- 「接下來」：先列發亮的提示（由上往下），再用主序列的輪巡補滿
    local hq = {}
    local function push(e, key)
        if e and #hq < HEAD_N then hq[#hq + 1] = { e = e, key = key } end
    end
    for i, name in ipairs(list) do
        if active[name] or dotNeed[name] then
            local sp = NextSpell(name)
            push((sp and MakeEntry(sp)) or (rows[i].q and rows[i].q[1]), ns.SeqKeyText(name))
        end
    end
    if primary then
        local pq
        for i, name in ipairs(list) do
            if name == primary then pq = rows[i].q end
        end
        if pq and #pq > 0 then
            local k = 1
            while #hq < HEAD_N do
                push(pq[(k - 1) % #pq + 1], ns.SeqKeyText(primary))
                k = k + 1
            end
        end
    end
    for i = 1, HEAD_N do
        local h = hq[i]
        SetMini(head[i], h and h.e)
        head[i].key:SetText(h and h.key or "")
    end
end

local acc = 0
f:SetScript("OnUpdate", function(self, elapsed)
    pulse = pulse + elapsed
    acc = acc + elapsed
    local LB = Layout()
    if next(active) or next(dotNeed) then
        -- 發亮中：閃爍要順暢
        for i, name in ipairs(list) do
            if (active[name] or dotNeed[name]) and rows[i] then
                rows[i].glow:SetAlpha((0.55 + 0.45 * math.sin(pulse * 6)) * (LB.brightProc or 100) / 100)
            end
        end
    end
    -- 跑馬燈：光點沿著外框（上 → 右 → 下 → 左）跑
    for i in ipairs(list) do
        local r = rows[i]
        if r and r.antsWant and r:IsVisible() then
            local w, h = r:GetWidth() or 0, r:GetHeight() or 0
            local per = 2 * (w + h)
            if per > 0 then
                local head = (pulse * (LB.antsSpeed or 80) * 3) % per
                for _, dot in ipairs(r.ants.dots) do
                    local d = (head + (dot.comet - 1) * per / 2 - (dot.idx - 1) * 6) % per
                    local x, y
                    if d < w then x, y = d, 0
                    elseif d < w + h then x, y = w, d - w
                    elseif d < 2 * w + h then x, y = w - (d - w - h), h
                    else x, y = 0, h - (d - 2 * w - h) end
                    dot.tex:ClearAllPoints()
                    dot.tex:SetPoint("CENTER", r, "TOPLEFT", x, -y)
                end
            end
        end
    end
    if acc >= 0.2 then
        acc = 0
        UpdateRows()
    end
end)

-- 設定可點擊按鈕的屬性（只能在非戰鬥中）
local secureDirty = false
local lastSecureError
-- 清掉按鈕上所有施放屬性（同一列可能從序列換成圖騰列，舊屬性要清乾淨）
local function ClearCastAttrs(b)
    for _, a in ipairs({ "type", "type1", "type2", "spell1", "spell2", "action", "*action*", "clickbutton", "macrotext", "macrotext1", "macrotext2", "totem-slot", "setbig" }) do
        b:SetAttribute(a, nil)
    end
end

-- 武器附魔巨集：施放後點那一把武器（16＝主手、17＝副手），已經有附魔時自動按「確定取代」
local function ImbueMacro(spell, slot)
    return "/cast " .. spell .. "\n/use " .. slot .. "\n/click StaticPopup1Button1"
end

-- 圖騰／姿態／聖印列
local function UpdateSecureExtra(r, id, clickable)
    local ex = EXTRAS[id]
    local entries = ExtraEntries(id)
    SeqCastDB.lastExtra = SeqCastDB.lastExtra or {}
    -- 大圖示：上一次用的（不在清單裡就用第一個）
    local big = SeqCastDB.lastExtra[id]
    local ok = false
    for _, e in ipairs(entries) do if e.spell == big then ok = true end end
    if not ok then big = entries[1] and entries[1].spell end
    ClearCastAttrs(r.cast)
    r.cast:SetAttribute("type1", "spell")
    r.cast:SetAttribute("spell1", big)
    if ex.kind == "imbue" and big then
        -- 武器附魔：左鍵＝主手、右鍵＝副手（雙持時兩把可以上不同的附魔）
        r.cast:SetAttribute("type1", "macro")
        r.cast:SetAttribute("macrotext1", ImbueMacro(big, 16))
        r.cast:SetAttribute("type2", "macro")
        r.cast:SetAttribute("macrotext2", ImbueMacro(big, 17))
    end
    r.cast:EnableMouse(clickable)
    if Layout().bigOn then r.cast:Show() else r.cast:Hide() end
    for k = 1, MINI do
        local m = r.queue[k]
        local e = entries[k]
        m.entry = e
        ClearCastAttrs(m)
        if e then
            m:SetAttribute("type1", "spell")
            m:SetAttribute("spell1", e.spell)
            m:SetAttribute("setbig", true)
            if ex.kind == "imbue" then
                m:SetAttribute("type1", "macro")
                m:SetAttribute("macrotext1", ImbueMacro(e.spell, 16))
                m:SetAttribute("type2", "macro")
                m:SetAttribute("macrotext2", ImbueMacro(e.spell, 17))
            end
            if ex.kind == "totem" and e.id then
                -- 右鍵：設成「元素呼喚」這一系要放的圖騰（同 TotemTimers 的做法）
                m:SetAttribute("type2", "multispell")
                m:SetAttribute("spell2", e.id)
                m:SetAttribute("action", MultiCastAction(ex.slot))
                m:SetAttribute("*action*", MultiCastAction(ex.slot)) -- 跟 TotemTimers 一樣的寫法，確保找得到
            end
            m:EnableMouse(clickable)
            if Layout().miniOn then m:Show() else m:Hide() end
        else
            m:Hide()
        end
    end
end

local function UpdateSecureRow(r, clickable)
    local name = r.name
    if EXTRAS[name] then return UpdateSecureExtra(r, name, clickable) end
    -- 大圖示：點擊＝讓序列按鈕被點一下（跟按鍵一樣）
    ClearCastAttrs(r.cast)
    r.cast:SetAttribute("type", "click")
    r.cast:SetAttribute("clickbutton", _G[ns.PREFIX .. name])
    r.cast:EnableMouse(clickable)
    if Layout().bigOn then r.cast:Show() else r.cast:Hide() end
    -- 小圖示：固定順序，點擊執行那一步／那個技能
    local entries = StaticEntries(name, MINI)
    for k = 1, MINI do
        local m = r.queue[k]
        local e = entries[k]
        m.entry = e
        ClearCastAttrs(m)
        m.mc:Hide()
        if e then
            m:SetAttribute("type", "macro")
            m:SetAttribute("macrotext", e.macro)
            m:EnableMouse(clickable)
            if Layout().miniOn then m:Show() else m:Hide() end
        else
            m:Hide()
        end
    end
end

-- 每一框的寬度跟著「那一框裡步驟最多的序列」：步驟少就窄，不佔空間
local function FitWidths()
    local maxN, hasKey = {}, {}
    for _, r in ipairs(rows) do
        if r:IsShown() and r.name then
            local n = 0
            for k = 1, MINI do if r.queue[k]:IsShown() then n = k end end
            local p = r:GetParent()
            maxN[p] = math.max(maxN[p] or 0, n)
            if (r.key:GetText() or "") ~= "" then hasKey[p] = true end
        end
    end
    f:SetWidth(PanelWidth(maxN[f] or 0, 220, not hasKey[f]))
    for n = 2, MAX_PANELS do
        local p = panels[n]
        if p then p:SetWidth(PanelWidth(maxN[p] or 0, nil, not hasKey[p])) end
    end
end
K.FitWidths = FitWidths

-- 設定所有列；某一列出錯也不會影響其他列，錯誤印在聊天框（不用開 Lua 錯誤顯示也看得到）
local function UpdateSecure()
    if InCombatLockdown() then
        secureDirty = true
        return
    end
    secureDirty = false
    local clickable = SeqCastDB.panelClick ~= false
    for _, r in ipairs(rows) do
        if r:IsShown() and r.name then
            local ok, err = pcall(UpdateSecureRow, r, clickable)
            if not ok and err ~= lastSecureError then
                lastSecureError = err
                ns.Print("|cffff4040按鍵面板錯誤（" .. tostring(r.name) .. "）：|r" .. tostring(err))
            end
        end
    end
    FitWidths()
end

-- 診斷：/sc panel
function K.PanelDebug()
    local P = ns.Print
    P("|cffffd200== 按鍵面板診斷 ==|r 戰鬥中：" .. tostring(InCombatLockdown() and "是" or "否") ..
        "　可點擊：" .. tostring(SeqCastDB.panelClick ~= false))
    for i, r in ipairs(rows) do
        if r:IsShown() and r.name then
            local shown = 0
            for k = 1, MINI do if r.queue[k]:IsShown() then shown = shown + 1 end end
            local ok, entries = pcall(StaticEntries, r.name, MINI)
            local cb = r.cast:GetAttribute("clickbutton")
            P(format("%d. %s　大圖示 type=%s 目標=%s 顯示=%s　小圖示 %d 個（應該 %s 個）",
                i, r.name, tostring(r.cast:GetAttribute("type")), cb and cb:GetName() or "無",
                tostring(r.cast:IsShown()), shown, ok and tostring(#entries) or ("錯誤：" .. tostring(entries))))
            if i == 1 then
                -- 第一列詳細：看得到嗎、在哪裡、多大、圖案、滑鼠點得到嗎
                local c = r.cast
                P(format("   大圖示：看得到=%s 滑鼠=%s 層級=%d（列=%d）大小=%.0fx%.0f",
                    tostring(c:IsVisible()), tostring(c:IsMouseEnabled()), c:GetFrameLevel(), r:GetFrameLevel(),
                    c:GetWidth() or 0, c:GetHeight() or 0))
                local m = r.queue[1]
                P(format("   小圖示1：看得到=%s 滑鼠=%s 大小=%.0fx%.0f 位置=%s,%s（面板左=%s 寬=%.0f）圖案=%s 透明=%.2f",
                    tostring(m:IsVisible()), tostring(m:IsMouseEnabled()), m:GetWidth() or 0, m:GetHeight() or 0,
                    tostring(m:GetLeft() and math.floor(m:GetLeft())), tostring(m:GetTop() and math.floor(m:GetTop())),
                    tostring(f:GetLeft() and math.floor(f:GetLeft())), f:GetWidth() or 0,
                    tostring(m.tex:GetTexture()), m:GetAlpha() or 0))
                P("   巨集：" .. tostring(m:GetAttribute("macrotext")):gsub("\n", " | "))
                P("   測試：在聊天框輸入 /click " .. c:GetName() .. "　和　/click " .. m:GetName() .. "　看會不會放技能")
            end
        end
    end
end

-- 面板跑到畫面外面時拉回畫面中間
function K.EnsureOnScreen()
    local l, b2, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local s = f:GetScale() or 1
    if not l or l * s < -w * s / 2 or l * s > sw - 20 or b2 * s < -h * s / 2 or b2 * s > sh - 20 then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
        SeqCastDB.keyPanelPos = nil
        ns.Print("按鍵面板原本在畫面外，已經拉回畫面中間。")
    end
end

local listDirty = false
local RefreshInner
function K.Refresh()
    -- 出錯時把錯誤印在聊天框（不然面板只會靜靜地不見）
    local ok, err = pcall(RefreshInner)
    if not ok and err ~= K.lastErr then
        K.lastErr = err
        ns.Print("|cffff4040按鍵面板更新出錯：|r" .. tostring(err) .. "（截圖給我看）")
    end
end
function RefreshInner()
    if not SeqCastDB then return end
    -- 戰鬥中不能新增／移動可施放的按鈕：先只更新外觀，脫離戰鬥再整理
    if InCombatLockdown() then
        listDirty = true
        if f:IsShown() then UpdateRows() end
        return
    end
    listDirty = false
    wipe(list)
    wipe(listed)
    -- 只顯示目前職業＋目前天賦（或共用）的序列，多職業、雙天賦不會混在一起
    -- 有綁按鍵、或勾了「不綁鍵也顯示」的才列出
    -- 整框隱藏（拖拉排列視窗每一框的「整框顯示」）：那一框的列都不上，但每一列自己的勾選不動
    local hidePanel = SeqCastDB.panelHide or {}
    for name, data in pairs(SeqCastDB.seqs) do
        -- panel：預設上浮動；只有手動取消勾選（false）的不上
        if data.panel ~= false and ns.SeqIsActive(name) and not hidePanel[PanelOf(name)] then
            list[#list + 1] = name
            listed[name] = true
        end
    end
    -- 圖騰／姿態／聖印列
    for _, id in ipairs(EXTRA_ORDER) do
        if K.ExtraEnabled(id) and not hidePanel[PanelOf(id)] then list[#list + 1] = id end
    end
    table.sort(list, function(x, y)
        local ox, oy = Order(x), Order(y)
        if ox ~= oy then return ox < oy end
        return x < y
    end)
    -- 依「第幾框」把每一列放到對應的框裡
    local counts = {}
    -- 每一框有沒有任何一列綁了按鍵（都沒有就不留按鍵欄）
    local panelHasKey = {}
    for _, name in ipairs(list) do
        if (ns.SeqKeyText(name) or "") ~= "" then panelHasKey[PanelOf(name)] = true end
    end
    for i, name in ipairs(list) do
        local r = GetRow(i)
        ApplyRowLayout(r, not panelHasKey[PanelOf(name)])
        r.name = name
        r.key:SetText(ns.SeqKeyText(name) or "")
        local desc = EXTRAS[name] and ExtraLabel(name) or ns.SequenceLabel(name)
        r.label:SetText(desc)
        local pn = PanelOf(name)
        local p = GetPanel(pn)
        counts[pn] = (counts[pn] or 0) + 1
        if r:GetParent() ~= p then r:SetParent(p) end
        r:ClearAllPoints()
        local top = (pn == 1) and HEADER_H or 18
        r:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -top - (counts[pn] - 1) * RowH())
        r:SetPoint("RIGHT", p, "RIGHT", -6, 0)
        -- 換框後重新排好圖層（可點擊的按鈕要在圖示上面）
        local base = r:GetFrameLevel()
        r.iconFrame:SetFrameLevel(base + 1)
        r.cd:SetFrameLevel(base + 2)
        r.cast:SetFrameLevel(base + 4)
        r.mcFrame:SetFrameLevel(base + 8)
        for k = 1, MINI do
            r.queue[k]:SetFrameLevel(base + 3)
            r.queue[k].cd:SetFrameLevel(base + 4)
        end
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    if #list == 0 then emptyText:Show() else emptyText:Hide() end
    specText:SetText(ns.SpecLabel(ns.MyClass(), ns.CurrentSpec()))
    -- 寬度跟著「面板外觀」設定＋每一框實際的步驟數（UpdateSecure 之後會再算一次）
    FitWidths()
    f:SetHeight(HEADER_H + 10 + math.max(counts[1] or 0, 1) * RowH())
    if SeqCastDB.keyPanel then
        f:Show()
        -- 第 1 框整框隱藏：主框還要留著（整個面板的計時更新掛在它上面），改成透明、不能點
        if hidePanel[1] then
            f:SetAlpha(0)
            f:EnableMouse(false)
            grip:Hide()
        else
            f:SetAlpha(1)
            f:EnableMouse(true)
            grip:Show()
        end
        for n = 2, MAX_PANELS do
            if counts[n] then
                local p = GetPanel(n)
                p:SetHeight(18 + 10 + counts[n] * RowH())
                p:Show()
            elseif panels[n] then
                panels[n]:Hide()
            end
        end
        UpdateSecure()
        UpdateRows()
    else
        f:Hide()
        for n = 2, MAX_PANELS do
            if panels[n] then panels[n]:Hide() end
        end
    end
end

-- 診斷：為什麼這一行沒亮？逐條列出條件結果（/sc why 序列名稱，或面板右鍵）
function K.Explain(name)
    local P = ns.Print
    local function yn(b) return b and "|cff00ff00是|r" or "|cffff4040否|r" end
    local d = SeqCastDB.seqs[name]
    if not d then
        P("找不到序列：" .. tostring(name))
        return
    end
    P("|cffffd200== 為什麼「" .. ns.SequenceLabel(name) .. "」（" .. name .. "）沒亮 ==|r")
    P("有綁按鍵：" .. yn(d.key) .. "　目前天賦可用：" .. yn(ns.SeqIsActive(name)) ..
        "　顯示在面板：" .. yn(listed[name]))
    local spell = NextSpell(name)
    P("現在按下去會放：" .. (spell and ("|cff00ff00" .. spell .. "|r") or "|cffff4040放不出來（冷卻中、不能用、沒有符合條件的目標）|r"))
    local r = SeqCastDB.dots and SeqCastDB.dots[name]
    local procs = {}
    for k, a in pairs(SeqCastDB.alerts) do
        if a.seq == name then procs[#procs + 1] = tonumber(k) and (GetSpellInfo(tonumber(k)) or k) or k end
    end
    if #procs > 0 then
        P("觸發 buff（警示規則）：" .. table.concat(procs, "、") .. "　目前觸發中：" .. yn(active[name]))
    end
    if not r then
        if #procs == 0 then P("|cffff4040這個序列沒有設定亮燈條件。|r請按「亮燈條件...」設定。") end
        return
    end
    local hasTarget = UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
    local inCombat = UnitAffectingCombat("player")
    P("有敵對目標：" .. yn(hasTarget) .. "　戰鬥中：" .. yn(inCombat))
    if r.all then
        if r.combat then P("  - 只在戰鬥中：" .. yn(inCombat)) end
        if r.eclipse then
            P("  - " .. (r.eclipse == "lunar" and "月蝕身上有或冷卻中（該用星火術）：" or "日蝕身上有或冷卻中（該用憤怒）：")
                .. yn(EclipseWant(r.eclipse)))
        end
        if r.ready then
            local rd = r.ready
            if type(rd) == "table" then
                for _, x in ipairs(rd) do
                    local n = GetSpellInfo(x)
                    if n and GetSpellInfo(n) then rd = x break end
                end
                if type(rd) == "table" then rd = rd[1] end
            end
            local sp = tonumber(rd) and GetSpellInfo(tonumber(rd)) or rd
            P("  - 技能可用（" .. tostring(sp) .. "）：" .. yn(Usable(sp)) ..
                (GetSpellInfo(sp) and "" or "　|cffff4040法術書找不到這個名稱|r"))
        end
        if r.interrupt then P("  - 敵人正在施放可打斷法術：" .. yn(EnemyCastingInterruptible())) end
        if r.missDebuff then
            local left, c
            if hasTarget then left, c = DebuffLeft(NameSet(r.missDebuff), not r.mine) end
            local low = r.debuffStacksBelow and left and (c or 1) < r.debuffStacksBelow
            P("  - 目標身上沒有 debuff" .. (r.debuffStacksBelow and ("（或少於 " .. r.debuffStacksBelow .. " 層）") or "") .. "：" ..
                yn(hasTarget and (not left or left <= (r.refresh or 0) or low)) ..
                (left and format("（%d 層，還剩 %.1f 秒）", c or 1, left) or ""))
        end
        if r.missBuff then
            local left = SelfBuffLeft(NameSet(r.missBuff))
            P("  - 我身上沒有 buff：" .. yn(not left or left <= (r.refreshBuff or 0)))
        end
        if r.hasBuff then
            local c = SelfBuffCount(NameSet(r.hasBuff))
            P("  - 我身上有 buff：" .. yn(c and c >= (r.minStacks or 1)) .. (c and ("（" .. c .. " 層）") or ""))
        end
        if r.hpBelow then
            local hp = hasTarget and UnitHealth("target") / math.max(UnitHealthMax("target"), 1) * 100
            P(format("  - 目標血量在 %d%% 以下：", r.hpBelow) .. yn(hp and hp <= r.hpBelow) .. (hp and format("（%.0f%%）", hp) or ""))
        end
        if r.manaBelow then
            local m = UnitMana("player") / math.max(UnitManaMax("player"), 1) * 100
            P(format("  - 魔力在 %d%% 以下：", r.manaBelow) .. yn(m <= r.manaBelow) .. format("（%.0f%%）", m))
        end
        if r.myHpBelow then
            local hp = UnitHealth("player") / math.max(UnitHealthMax("player"), 1) * 100
            P(format("  - 我的血量在 %d%% 以下：", r.myHpBelow) .. yn(hp <= r.myHpBelow) .. format("（%.0f%%）", hp))
        end
        if r.powerAbove then P(format("  - 能量至少 %d：", r.powerAbove) .. yn(UnitMana("player") >= r.powerAbove) .. "（" .. UnitMana("player") .. "）") end
        if r.comboAbove then
            local cp = GetComboPoints("player", "target") or 0
            P(format("  - 連擊點至少 %d：", r.comboAbove) .. yn(cp >= r.comboAbove) .. "（" .. cp .. "）")
        end
        if r.boss then P("  - 目標是首領：" .. yn(hasTarget and (UnitClassification("target") == "worldboss" or UnitLevel("target") == -1))) end
        if r.lastTarget then
            P("  - 上次目標身上我的 buff 沒了／快沒了：" .. yn(LastTargetNeeds(name, r)) .. "（" .. (StatusText(name) or "") .. "）")
        end
        local ok = EvalAll(r, hasTarget, inCombat, name)
        P("全部條件成立：" .. yn(ok) .. (ok and not r.cd and not spell and "　|cffff8000（但技能放不出來，所以不亮）|r" or ""))
    else
        P("這是範本的亮燈規則（舊格式）。按「亮燈條件...」打開後儲存，就能看到逐條結果。")
    end
end

-- 這個序列現在按下去放得出技能嗎（冷卻、可用、條件都算）
-- 給其他插件（鍵盤快捷列）：這個序列現在按會放的技能＋圖示；都在冷卻中就回傳第一個技能（用來顯示冷卻）
function K.SeqDisplay(name)
    local sp = NextSpell(name) or PlannedSpell(name)
    local e
    if not sp then
        e = StaticEntries(name, 1)[1]
        sp = e and e.spell
    end
    local tex, item = nil, e and e.item
    if sp then
        local _, _, t = GetSpellInfo(sp)
        tex = t
        -- 不是技能、是物品（/use 法力藍寶石、/use 13）：第三個回傳物品編號，第一個回傳 nil
        if not t then
            item = ItemIdOf(sp)
            if item then tex, sp = GetItemIcon(item), nil end
        end
    end
    -- 自己選的圖示＋「一直顯示這張」：鍵盤快捷列也用這張
    local d = SeqCastDB.seqs[name]
    if d and d.icon and d.iconFixed then tex = d.icon end
    return sp, tex or (e and e.tex), item
end

function K.SeqCanCast(name)
    return NextSpell(name) ~= nil
end

-- 由觸發系統呼叫：{ [序列名稱] = true }
function K.SetActive(t)
    active = t or {}
    if f:IsShown() then UpdateRows() end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("SPELLS_CHANGED")
loader:RegisterEvent("PLAYER_TALENT_UPDATE")
loader:RegisterEvent("PLAYER_REGEN_ENABLED")
loader:RegisterEvent("UPDATE_SHAPESHIFT_FORMS") -- 學會新形態／光環
loader:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        -- 戰鬥中延後的整理（換天賦、改序列、上次目標換人）現在補做
        if listDirty or secureDirty then K.Refresh() end
        return
    end
    if event == "PLAYER_LOGIN" then
        f:SetScale(SeqCastDB.keyPanelScale or 1)
        local p = SeqCastDB.keyPanelPos
        if p and p.x then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
        end
    end
    K.Refresh()
end)

------------------------------------------------------------
-- 斷法提示（像 WA／Gnosis 的 clip）：引導法術每跳完一下的那一瞬間（已扣掉你的延遲），
--   如果面板上有更重要的事（觸發、缺 DoT、冷卻好了），就提示你現在斷掉引導、改放那一列
--   提示方式：面板那一列白光＋跑馬燈、畫面中央「斷！」大圖示、音效（面板外觀分頁可以開關）
--   只是提示，不會自動施放：照提示按那一列的按鍵，遊戲會自動中斷引導改放新的技能
------------------------------------------------------------
-- 段數取自遊戲資料（Spell.dbc 的持續時間 ÷ 每段間隔）；同名不同等級可能不同，所以每個等級都列
local CLIP_SPELLS = {
    -- 心靈鞭笞（所有等級 3 段）
    { 15407, 3 }, { 17311, 3 }, { 17312, 3 }, { 17313, 3 }, { 17314, 3 }, { 18807, 3 }, { 25387, 3 }, { 48155, 3 }, { 48156, 3 },
    -- 秘法飛彈（1 級 3 段、2 級 4 段、3 級以上 5 段）
    { 5143, 3 }, { 5144, 4 }, { 5145, 5 }, { 8416, 5 }, { 8417, 5 }, { 10211, 5 }, { 10212, 5 }, { 25345, 5 },
    { 27075, 5 }, { 38699, 5 }, { 38704, 5 }, { 42843, 5 }, { 42846, 5 },
    -- 吸取生命（5 段）
    { 689, 5 }, { 699, 5 }, { 709, 5 }, { 7651, 5 }, { 11699, 5 }, { 11700, 5 }, { 27219, 5 }, { 27220, 5 }, { 47857, 5 },
    -- 吸取靈魂（15 秒、每 3 秒一段＝5 段）
    { 1120, 5 }, { 8288, 5 }, { 8289, 5 }, { 11675, 5 }, { 27217, 5 }, { 47855, 5 },
}
local clipTicks, clipTicksRank = {}, {}
local function BuildClipSpells()
    wipe(clipTicks)
    wipe(clipTicksRank)
    for _, c in ipairs(CLIP_SPELLS) do
        local n, rank = GetSpellInfo(c[1])
        if n then
            if not clipTicks[n] or c[2] > clipTicks[n] then clipTicks[n] = c[2] end
            if rank and rank ~= "" then clipTicksRank[n .. "|" .. rank] = c[2] end
        end
    end
end
local function ClipTicksOf(name, rank)
    if not name then return nil end
    return (rank and rank ~= "" and clipTicksRank[name .. "|" .. rank]) or clipTicks[name]
end
local chan          -- 目前的引導：{ name, start, finish, ticks, interval, lastK }
local clipUntil = 0 -- 提示顯示到什麼時候
local CLIP_WINDOW = 0.45

-- 該斷掉改放哪一列：觸發／缺 DoT 優先，其次冷卻好了；那一列下一個技能就是這個引導的不算
local function ClipCandidate()
    if type(CheckDots) == "function" then pcall(CheckDots) end
    local cdPick
    for _, name in ipairs(list) do
        if not EXTRAS[name] and (active[name] or dotNeed[name] or cdNeed[name]) then
            local sp = NextSpell(name)
            if sp and not (chan and sp == chan.name) then
                if active[name] or dotNeed[name] then return name, sp end
                cdPick = cdPick or { name, sp }
            end
        end
    end
    if cdPick then return cdPick[1], cdPick[2] end
end

local clipFrame
local function ClipFrame()
    if clipFrame then return clipFrame end
    local cf = CreateFrame("Frame", "SeqCastClipAlert", UIParent)
    cf:SetWidth(64)
    cf:SetHeight(64)
    cf:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
    cf:SetFrameStrata("HIGH")
    cf.icon = cf:CreateTexture(nil, "ARTWORK")
    cf.icon:SetAllPoints()
    cf.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cf.border = cf:CreateTexture(nil, "OVERLAY")
    cf.border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    cf.border:SetBlendMode("ADD")
    cf.border:SetVertexColor(1, 0.2, 0.2)
    cf.border:SetPoint("CENTER")
    cf.border:SetWidth(120)
    cf.border:SetHeight(120)
    cf.text = cf:CreateFontString(nil, "OVERLAY")
    cf.text:SetFont(STANDARD_TEXT_FONT, 26, "THICKOUTLINE")
    cf.text:SetPoint("BOTTOM", cf, "TOP", 0, 6)
    cf.text:SetTextColor(1, 0.25, 0.25)
    cf.key = cf:CreateFontString(nil, "OVERLAY")
    cf.key:SetFont(STANDARD_TEXT_FONT, 18, "THICKOUTLINE")
    cf.key:SetPoint("TOP", cf, "BOTTOM", 0, -4)
    cf.key:SetTextColor(1, 1, 1)
    cf:Hide()
    clipFrame = cf
    return cf
end

local function RowKeyText(name)
    for i, n in ipairs(list) do
        if n == name and rows[i] and rows[i].key then return rows[i].key:GetText() end
    end
end

local function HideClip()
    if K.clipRow then
        K.clipRow = nil
        if f:IsShown() then UpdateRows() end
    end
    if clipFrame then clipFrame:Hide() end
end

local function ShowClip(name, sp, newTick)
    local LB = Layout()
    if K.clipRow ~= name then
        K.clipRow = name
        if f:IsShown() then UpdateRows() end
    end
    -- 畫面中央「斷！」：面板外觀的「畫面中央」要開，而且一般設定的「畫面中央：觸發大圖示」也要開
    if LB.clipCenter ~= false and SeqCastDB.procCenter ~= false then
        local cf = ClipFrame()
        local _, _, tex = GetSpellInfo(sp)
        cf.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        cf.text:SetText("斷！")
        local key = RowKeyText(name)
        cf.key:SetText((key and key ~= "") and ("按 " .. key .. "　" .. sp) or sp)
        cf:Show()
    end
    if newTick and LB.clipSound then PlaySoundFile("Sound\\Interface\\AlarmClockWarning3.wav") end
end

local clipEv = CreateFrame("Frame")
clipEv:RegisterEvent("PLAYER_LOGIN")
clipEv:RegisterEvent("SPELLS_CHANGED")
clipEv:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
clipEv:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
clipEv:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
clipEv:SetScript("OnEvent", function(self, event, unit)
    if event == "PLAYER_LOGIN" or event == "SPELLS_CHANGED" then BuildClipSpells() return end
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        chan = nil
        HideClip()
        return
    end
    local name, rank, _, _, startMs, endMs = UnitChannelInfo("player")
    local ticks = ClipTicksOf(name, rank)
    if not ticks or not startMs or not endMs or endMs <= startMs then
        chan = nil
        HideClip()
        return
    end
    local lastK = (event == "UNIT_SPELLCAST_CHANNEL_UPDATE" and chan and chan.name == name) and chan.lastK or 0
    chan = { name = name, start = startMs / 1000, finish = endMs / 1000, ticks = ticks,
        interval = (endMs - startMs) / 1000 / ticks, lastK = lastK }
end)
local clipAcc = 0
clipEv:SetScript("OnUpdate", function(self, el)
    if not chan then return end
    clipAcc = clipAcc + el
    if clipAcc < 0.03 then return end
    clipAcc = 0
    local LB = Layout()
    if not LB.clipOn then HideClip() return end
    local now = GetTime()
    local _, _, lag = GetNetStats()
    lag = (lag or 0) / 1000
    -- 現在按下去，伺服器收到時已經跳完幾下
    local k = math.floor((now + lag - chan.start) / chan.interval)
    local newTick = k ~= chan.lastK
    if newTick then
        chan.lastK = k
        if k >= (LB.clipTick or 1) and k < chan.ticks then
            local name, sp = ClipCandidate()
            if name then
                clipUntil = now + CLIP_WINDOW
                ShowClip(name, sp, true)
                return
            end
        end
    end
    if now > clipUntil then HideClip() end
end)
K.ClipTest = function()
    BuildClipSpells()
    local n = 0
    for _ in pairs(clipTicks) do n = n + 1 end
    local name, sp = ClipCandidate()
    ns.Print(format("斷法提示：%s，監看 %d 種引導法術；現在%s。", Layout().clipOn and "開" or "關", n,
        name and ("如果在引導中，會提示改放「" .. sp .. "」（" .. ns.SequenceLabel(name) .. "）") or "面板上沒有需要斷法去放的技能"))
end

------------------------------------------------------------
-- 獨立快捷：按住滑鼠中鍵把面板上的小圖示拖出來，變成一顆可以放在畫面任何地方的快捷按鈕
--   左鍵施放；左上角顯示綁定的按鍵（跟鍵盤快捷列一樣）；中鍵拖曳移動；右鍵取消效果；Ctrl＋右鍵選單（按鍵、大小、吸附、隱藏、移除）
--   靠近別的獨立快捷時自動吸附對齊（可以關），拼成一排一排像 WA 那樣監看冷卻、buff／DoT 剩餘
--   每個角色各自一份（SeqCastDB.floats[角色 - 伺服器]）；戰鬥中不能新增、移動、改按鍵（遊戲限制）
------------------------------------------------------------
K.SetupFloats = function()
    local FL = {}
    K.Floats = FL
    local SNAP = 12
    local buttons = {}
    local pending = false
    local bindOwner = CreateFrame("Frame", "SeqCastFloatBindOwner", UIParent)
    local floatMenu = CreateFrame("Frame", "SeqCastFloatMenu", UIParent, "UIDropDownMenuTemplate")

    local function Cfg()
        if type(SeqCastDB.floatCfg) ~= "table" then SeqCastDB.floatCfg = {} end
        local c = SeqCastDB.floatCfg
        if c.snap == nil then c.snap = true end      -- 吸附：預設開
        if c.keyOn == nil then c.keyOn = true end
        if c.size == nil then c.size = 36 end
        if c.gap == nil then c.gap = 2 end
        if c.group == nil then c.group = true end   -- 綁定：貼在一起的整組一起移動，預設開
        return c
    end
    FL.Cfg = Cfg
    -- 清單存在使用中的配置檔裡（SeqCastDB.floatList，跟序列一起切換、匯出、同步到其他帳號）
    local function List()
        if type(SeqCastDB.floatList) ~= "table" then SeqCastDB.floatList = {} end
        -- 舊版存在 SeqCastDB.floats[角色]：搬進配置檔一次
        local old = type(SeqCastDB.floats) == "table" and SeqCastDB.floats[ns.CharKey()]
        if old then
            if #SeqCastDB.floatList == 0 then
                for _, d in ipairs(old) do table.insert(SeqCastDB.floatList, d) end
            end
            SeqCastDB.floats[ns.CharKey()] = nil
            if next(SeqCastDB.floats) == nil then SeqCastDB.floats = nil end
        end
        return SeqCastDB.floatList
    end
    FL.List = List
    local function SizeOf(d) return d.size or Cfg().size end
    -- 序列：現在按下去會放的技能（圖示、冷卻、距離都跟著它）
    local function SeqSpell(d)
        if not d.seq or not SeqCastDB.seqs[d.seq] then return end
        return K.SeqDisplay(d.seq)   -- 技能, 圖示, 物品編號（序列現在要用的是物品時）
    end
    local function Label(d)
        if d.seq then return ns.SequenceLabel(d.seq) end
        return d.spell or (d.item and (GetItemInfo(d.item) or ("物品 " .. d.item))) or ("裝備欄 " .. tostring(d.slot))
    end
    local function Tex(d)
        if d.seq then
            local _, tex = SeqSpell(d)
            return tex or ns.SequenceIcon(d.seq)
        elseif d.spell then
            local _, _, t = GetSpellInfo(d.spell)
            return t
        elseif d.item then
            return GetItemIcon(d.item)
        elseif d.slot then
            return GetInventoryItemTexture("player", d.slot)
        end
    end
    -- 去掉等級「(等級 5)」；但名字本身就有括號的技能（精靈之火(野性)、割碎(獵豹形態)）要保留，
    --   不然會變成查「精靈之火」，對方身上的 debuff 名稱對不上、持續時間不顯示
    local function BaseName(spell)
        local s = tostring(spell)
        local stripped = s:gsub("%s*%b()%s*$", "")
        if stripped ~= s and GetSpellInfo(s) then
            local full = GetSpellInfo(s)
            if full == s then return s end
        end
        return stripped
    end
    -- 按鍵縮寫（放得進圖示左上角）：SHIFT-1 → S1、ALT-CTRL-Q → ACQ、BUTTON4 → M4
    local function ShortKey(k)
        if not k then return "" end
        k = k:gsub("ALT%-", "A"):gsub("CTRL%-", "C"):gsub("SHIFT%-", "S")
        k = k:gsub("NUMPAD", "N"):gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD"):gsub("BUTTON", "M")
        k = k:gsub("SPACE", "Sp"):gsub("PAGEUP", "PU"):gsub("PAGEDOWN", "PD"):gsub("INSERT", "Ins"):gsub("DELETE", "Del")
        return k
    end
    FL.ShortKey = ShortKey

    local function SavePos(b)
        local d = List()[b.idx]
        if not d or not b:GetLeft() then return end
        d.x, d.y = b:GetLeft(), b:GetTop()
    end
    -- 吸附：放開時，旁邊 SNAP 像素內有別的獨立快捷，就貼齊它的邊（左右相鄰／上下相鄰／對齊同一邊）
    local function Snap(b, skip)
        local l, t = b:GetLeft(), b:GetTop()
        if not l then return end
        local w, h = b:GetWidth(), b:GetHeight()
        local c = Cfg()
        if c.snap then
            local gap = c.gap or 2
            local bx, bdx, by, bdy
            for _, o in ipairs(buttons) do
                if o ~= b and not (skip and skip[o]) and o:IsShown() and o:GetLeft() then
                    local ol, ot, ow, oh = o:GetLeft(), o:GetTop(), o:GetWidth(), o:GetHeight()
                    local orr, ob = ol + ow, ot - oh
                    local vNear = (t - h) <= ot + SNAP and t >= ob - SNAP
                    local hNear = l <= orr + SNAP and (l + w) >= ol - SNAP
                    if vNear then
                        for _, cx in ipairs({ orr + gap, ol - gap - w, ol, orr - w }) do
                            local dx = math.abs(cx - l)
                            if dx <= SNAP and (not bdx or dx < bdx) then bx, bdx = cx, dx end
                        end
                    end
                    if hNear then
                        for _, cy in ipairs({ ob - gap, ot + gap + h, ot, ob + h }) do
                            local dy = math.abs(cy - t)
                            if dy <= SNAP and (not bdy or dy < bdy) then by, bdy = cy, dy end
                        end
                    end
                end
            end
            l, t = bx or l, by or t
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
        SavePos(b)
    end
    FL.Snap = Snap

    -- 綁定：貼在一起（間隔幾像素內）的獨立快捷算一組，一路連下去；鎖定的那顆不跟著動，也不會把別顆連起來
    local function Locked(o)
        if Cfg().lock then return true end
        local d = o.idx and List()[o.idx]
        return (d and d.lock) and true or false
    end
    local function Touching(a, o)
        local tol = (Cfg().gap or 2) + 3
        local al, at, ol, ot = a:GetLeft(), a:GetTop(), o:GetLeft(), o:GetTop()
        if not (al and ol) then return false end
        local ar, ab = al + a:GetWidth(), at - a:GetHeight()
        local orr, ob = ol + o:GetWidth(), ot - o:GetHeight()
        return al <= orr + tol and ar >= ol - tol and ab <= ot + tol and at >= ob - tol
    end
    -- all＝全部（Shift＋中鍵）
    local function Group(b, all)
        local out, seen, queue = {}, { [b] = true }, { b }
        while #queue > 0 do
            local cur = table.remove(queue, 1)
            for _, o in ipairs(buttons) do
                if not seen[o] and o.idx and o:IsShown() and not Locked(o) and (all or Touching(cur, o)) then
                    seen[o] = true
                    out[#out + 1] = o
                    queue[#queue + 1] = o
                end
            end
        end
        return out
    end
    FL.Group = Group
    -- 拖曳時同一組的其他顆跟著拖的那顆走
    local follow = CreateFrame("Frame")
    follow:Hide()
    local function PlaceMates(b, mates)
        local l, t = b:GetLeft(), b:GetTop()
        if not l then return end
        for _, m in ipairs(mates or {}) do
            m.btn:ClearAllPoints()
            m.btn:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l + m.dx, t + m.dy)
        end
    end
    follow:SetScript("OnUpdate", function(self)
        if not FL.moving then self:Hide() return end
        PlaceMates(FL.moving, FL.mates)
    end)
    -- mode：group＝整組、single＝只有這顆、all＝全部
    function FL.StartMove(b, mode)
        local l, t = b:GetLeft(), b:GetTop()
        local mates = {}
        if l and mode ~= "single" then
            for _, o in ipairs(Group(b, mode == "all")) do
                mates[#mates + 1] = { btn = o, dx = o:GetLeft() - l, dy = o:GetTop() - t }
            end
        end
        FL.mates = mates
        b:StartMoving()
        FL.moving = b
        if #mates > 0 then follow:Show() end
    end

    local function StopMoving()
        local b = FL.moving
        if not b then return end
        FL.moving = nil
        follow:Hide()
        b:StopMovingOrSizing()
        local mates = FL.mates or {}
        FL.mates = nil
        -- 吸附只看組外的獨立快捷，整組跟著一起貼齊
        local skip = {}
        for _, m in ipairs(mates) do skip[m.btn] = true end
        Snap(b, skip)
        PlaceMates(b, mates)
        for _, m in ipairs(mates) do SavePos(m.btn) end
    end
    FL.StopMoving = StopMoving

    -- 按鍵：覆蓋綁定（點那一顆獨立快捷的左鍵），換角色／重登都會重新套用
    local function ApplyBindings()
        if InCombatLockdown() then pending = true return end
        ClearOverrideBindings(bindOwner)
        for i, d in ipairs(List()) do
            if d.key and buttons[i] then
                SetOverrideBindingClick(bindOwner, false, d.key, buttons[i]:GetName(), "LeftButton")
            end
        end
    end
    FL.ApplyBindings = ApplyBindings

    -- 編輯模式：只有這時候能用中鍵拖動獨立快捷；畫面出現網格方便對齊
    local grid
    local GRID = 32
    local function BuildGrid()
        grid = CreateFrame("Frame", "SeqCastFloatGrid", UIParent)
        grid:SetAllPoints(UIParent)
        grid:SetFrameStrata("BACKGROUND")
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        local function Line(vertical, off, center)
            local t = grid:CreateTexture(nil, "BACKGROUND")
            if center then t:SetTexture(1, 0.2, 0.2, 0.7) else t:SetTexture(0, 0, 0, 0.45) end
            if vertical then
                t:SetWidth(1)
                t:SetPoint("TOP", grid, "TOP", off, 0)
                t:SetPoint("BOTTOM", grid, "BOTTOM", off, 0)
            else
                t:SetHeight(1)
                t:SetPoint("LEFT", grid, "LEFT", 0, off)
                t:SetPoint("RIGHT", grid, "RIGHT", 0, off)
            end
        end
        -- 從畫面中央往外畫，中央那兩條是紅色
        Line(true, 0, true)
        for i = 1, math.ceil(w / 2 / GRID) do Line(true, i * GRID) Line(true, -i * GRID) end
        Line(false, 0, true)
        for i = 1, math.ceil(h / 2 / GRID) do Line(false, i * GRID) Line(false, -i * GRID) end
        -- 上方提示列＋結束按鈕
        local bar = CreateFrame("Frame", nil, grid)
        bar:SetFrameStrata("DIALOG")
        bar:SetWidth(460)
        bar:SetHeight(34)
        bar:SetPoint("TOP", UIParent, "TOP", 0, -60)
        bar:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        bar:SetBackdropColor(0, 0, 0, 0.85)
        bar:EnableMouse(true)
        local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        txt:SetPoint("LEFT", 12, 0)
        txt:SetText("獨立快捷編輯模式：用中鍵拖曳移動")
        local ok = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        ok:SetWidth(110)
        ok:SetHeight(22)
        ok:SetPoint("RIGHT", -8, 0)
        ok:SetText("結束編輯")
        ok:SetScript("OnClick", function() FL.SetEditMode(false) end)
        grid:Hide()
    end
    function FL.IsEditMode() return FL.editMode and true or false end
    function FL.SetEditMode(v)
        FL.editMode = v and true or nil
        if v and not grid then BuildGrid() end
        if grid then if v then grid:Show() else grid:Hide() end end
        if v then
            if InCombatLockdown() then ns.Print("戰鬥中不能移動獨立快捷（遊戲限制），脫離戰鬥再拖。") end
            if Cfg().hidden then ns.Print("獨立快捷目前是隱藏的：到 /sc →「快捷」分頁勾選「顯示獨立快捷」。") end
        elseif FL.moving then
            StopMoving()
        end
        if FL.OnEditMode then FL.OnEditMode(FL.editMode) end
    end

    local function Tooltip(self)
        local d = List()[self.idx]
        if not d then return end
        if Cfg().tipOff and not FL.editMode then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local link = d.spell and GetSpellLink(d.spell)
        if d.seq then
            GameTooltip:SetText("序列：" .. Label(d))
            local sp = SeqSpell(d)
            if sp then GameTooltip:AddLine("現在按會放：" .. sp, 1, 1, 1) end
            if not SeqCastDB.seqs[d.seq] then GameTooltip:AddLine("這個序列已經刪掉了", 1, 0.3, 0.3) end
        elseif link then
            GameTooltip:SetHyperlink(link)
        elseif d.slot then
            GameTooltip:SetInventoryItem("player", d.slot)
        elseif d.item then
            GameTooltip:SetHyperlink("item:" .. d.item)
        end
        GameTooltip:AddLine(" ")
        local sk = d.seq and SeqCastDB.seqs[d.seq] and SeqCastDB.seqs[d.seq].key
        local k = d.key or sk
        GameTooltip:AddLine("左鍵" .. (k and ("（或 " .. (ns.KeyText(k) or k) .. "）") or "") .. (d.seq and "：照序列施放" or "：施放"), 0.2, 1, 0.2)
        if Cfg().lock or d.lock then
            GameTooltip:AddLine("位置已鎖定（Ctrl＋右鍵選單解鎖）", 0.7, 0.7, 0.7)
        elseif not FL.editMode then
            GameTooltip:AddLine("要移動：/sc →「快捷」分頁 →「編輯模式」", 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine("中鍵拖曳：移動" .. (Cfg().group and "（貼在一起的整組一起移動）" or "") .. (Cfg().snap and "，放開會吸附旁邊的" or ""), 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Alt＋中鍵：只拖這一顆　Shift＋中鍵：全部一起拖", 0.7, 0.7, 0.7)
        end
        if d.totem then
            GameTooltip:AddLine("右鍵：收回這一系的圖騰", 1, 0.8, 0.3)
        elseif d.spell then
            GameTooltip:AddLine("右鍵：取消這個效果（身上的 buff、形態、正在引導的法術）", 1, 0.8, 0.3)
        end
        GameTooltip:AddLine("Ctrl＋右鍵：選單（設定按鍵、大小、吸附、隱藏、移除）", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end

    local function Create(i)
        local b = CreateFrame("Button", "SeqCastFloat" .. i, UIParent, "SecureActionButtonTemplate")
        b:SetFrameStrata("MEDIUM")
        b:SetClampedToScreen(true)
        b:SetMovable(true)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("MiddleButton")
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
            insets = { left = 0, right = 0, top = 0, bottom = 0 } })
        b:SetBackdropColor(0, 0, 0, 0.6)
        b:SetBackdropBorderColor(0, 0, 0, 1)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetPoint("TOPLEFT", 1, -1)
        b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
        b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints(b.tex)
        -- 文字疊在冷卻轉圈上面
        local ov = CreateFrame("Frame", nil, b)
        ov:SetAllPoints()
        ov:SetFrameLevel(b:GetFrameLevel() + 5)
        b.key = ov:CreateFontString(nil, "OVERLAY")
        b.key:SetPoint("TOPLEFT", 2, -2)
        b.count = ov:CreateFontString(nil, "OVERLAY")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)
        b.aura = ov:CreateFontString(nil, "OVERLAY")
        b.aura:SetPoint("BOTTOM", 0, 2)
        -- 外框發光：buff／DoT 生效中（綠）
        b.glow = b:CreateTexture(nil, "OVERLAY")
        b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.glow:SetBlendMode("ADD")
        b.glow:SetPoint("CENTER")
        b.glow:Hide()
        -- 亮白框：目前的姿態／形態／光環／領域（跟動作條上「使用中」一樣）
        b.checked = b:CreateTexture(nil, "OVERLAY")
        b.checked:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        b.checked:SetBlendMode("ADD")
        b.checked:SetAllPoints(b.tex)
        b.checked:Hide()
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", Tooltip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnDragStart", function(self)
            local d = List()[self.idx]
            if not FL.editMode or InCombatLockdown() or Cfg().lock or (d and d.lock) then return end
            GameTooltip:Hide()
            local mode = (IsShiftKeyDown() and "all") or ((IsAltKeyDown() or not Cfg().group) and "single") or "group"
            FL.StartMove(self, mode)
        end)
        b:SetScript("OnDragStop", StopMoving)
        b:HookScript("OnClick", function(self, button)
            if button == "RightButton" and IsControlKeyDown() then FL.Menu(self) end
        end)
        return b
    end

    local function Layout1(b, d)
        local s = SizeOf(d)
        b:SetWidth(s)
        b:SetHeight(s)
        b.glow:SetWidth(s * 1.75)
        b.glow:SetHeight(s * 1.75)
        local fs = math.max(8, math.floor(s * 0.30))
        b.key:SetFont(STANDARD_TEXT_FONT, fs, "OUTLINE")
        b.count:SetFont(STANDARD_TEXT_FONT, fs, "OUTLINE")
        b.aura:SetFont(STANDARD_TEXT_FONT, fs, "OUTLINE")
        b.aura:SetTextColor(0.3, 1, 0.3)
    end

    -- 依清單重建所有按鈕（戰鬥外）
    local function Rebuild()
        if InCombatLockdown() then pending = true return end
        pending = false
        local list = List()
        for i, d in ipairs(list) do
            local b = buttons[i] or Create(i)
            buttons[i] = b
            b.idx = i
            for _, a in ipairs({ "type", "type1", "spell1", "macrotext1", "type2", "macrotext2", "totem-slot", "macrotext", "clickbutton1" }) do b:SetAttribute(a, nil) end
            -- Ctrl＋右鍵＝選單：不讓安全按鈕做任何事（選單由下面的 OnClick 打開）
            b:SetAttribute("ctrl-type2", "seqcastmenu")
            -- 右鍵＝取消：圖騰收回這一系；技能取消身上的效果（buff、形態）或停止引導
            if d.totem and EXTRAS[d.totem] then
                b:SetAttribute("type2", "destroytotem")
                b:SetAttribute("totem-slot", EXTRAS[d.totem].slot)
            elseif d.spell then
                local n = BaseName(d.spell)
                b:SetAttribute("type2", "macro")
                b:SetAttribute("macrotext2", "/stopcasting [channeling:" .. n .. "]\n/cancelaura " .. n)
            end
            if d.seq then
                -- 整個序列：點一下＝按一下那個序列的按鈕（跟按序列的按鍵一樣）
                local sb = _G[ns.PREFIX .. d.seq]
                if sb then
                    b:SetAttribute("type1", "click")
                    b:SetAttribute("clickbutton1", sb)
                end
            elseif d.spell then
                b:SetAttribute("type1", "spell")
                b:SetAttribute("spell1", d.spell)
            else
                b:SetAttribute("type1", "macro")
                b:SetAttribute("macrotext1", d.item and ("/use item:" .. d.item) or ("/use " .. tostring(d.slot)))
            end
            Layout1(b, d)
            b:ClearAllPoints()
            if d.x and d.y then
                b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", d.x, d.y)
            else
                b:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            end
            b.tex:SetTexture(Tex(d) or "Interface\\Icons\\INV_Misc_QuestionMark")
            -- 設定裡關掉「顯示」：藏起來（設定的按鍵照樣能用）
            if Cfg().hidden then b:Hide() else b:Show() end
        end
        for i = #list + 1, #buttons do
            buttons[i]:Hide()
            buttons[i].idx = nil
        end
        ApplyBindings()
        FL.Update()
    end
    FL.Rebuild = Rebuild

    -- 從面板拖出來：小圖示 { spell= / item= / slot= }，大圖示 { seq=序列名稱 } 或 { spell= }
    function FL.TearOff(e)
        if InCombatLockdown() then
            ns.Print("戰鬥中不能拖出獨立快捷（遊戲限制），脫離戰鬥再拖。")
            return
        end
        if not e or not (e.spell or e.item or e.slot or e.seq) then return end
        local list = List()
        -- 原本隱藏著：拖出新的就全部顯示回來（不然拖出來看不到）
        if Cfg().hidden then
            Cfg().hidden = nil
            ns.Print("獨立快捷：已重新顯示（拖出了新的一顆）。")
        end
        local d = { spell = e.spell, item = e.item, slot = e.slot, seq = e.seq, totem = e.totem }
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        local sz = SizeOf(d)
        d.x, d.y = x / s - sz / 2, y / s + sz / 2
        list[#list + 1] = d
        Rebuild()
        local b = buttons[#list]
        GameTooltip:Hide()
        b:StartMoving()
        FL.moving = b
    end

    -- 顯示／隱藏全部的獨立快捷（設定分頁的勾勾、選單）；戰鬥中等脫離戰鬥再套用
    function FL.IsShownCfg() return not Cfg().hidden end
    function FL.SetShown(v)
        Cfg().hidden = (not v) or nil
        if InCombatLockdown() then
            pending = true
            ns.Print("獨立快捷：脫離戰鬥後" .. (v and "顯示" or "隱藏") .. "。")
            return
        end
        Rebuild()
    end

    function FL.Remove(idx)
        if InCombatLockdown() then ns.Print("戰鬥中不能移除獨立快捷。") return end
        table.remove(List(), idx)
        Rebuild()
    end

    -- 設定按鍵：跳出一個小視窗，按下要用的鍵（可以加 Shift／Ctrl／Alt；滑鼠中鍵、側鍵也可以）
    local cap = CreateFrame("Frame", "SeqCastFloatKeyCapture", UIParent)
    cap:SetWidth(340)
    cap:SetHeight(86)
    cap:SetPoint("CENTER", 0, 160)
    cap:SetFrameStrata("DIALOG")
    cap:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    cap:EnableKeyboard(true)
    cap:EnableMouse(true)
    cap:Hide()
    cap.text = cap:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cap.text:SetPoint("TOP", 0, -16)
    cap.text:SetWidth(310)
    local function CapButton(label, x, fn)
        local bt = CreateFrame("Button", nil, cap, "UIPanelButtonTemplate")
        bt:SetWidth(90)
        bt:SetHeight(22)
        bt:SetPoint("BOTTOM", x, 12)
        bt:SetText(label)
        bt:SetScript("OnClick", fn)
    end
    local function SetKey(idx, key)
        cap:Hide()
        if InCombatLockdown() then ns.Print("戰鬥中不能改按鍵。") return end
        local list = List()
        local d = list[idx]
        if not d then return end
        if key then
            for i, o in ipairs(list) do
                if i ~= idx and o.key == key then o.key = nil end
            end
            for name, sd in pairs(SeqCastDB.seqs or {}) do
                if sd.key == key and ns.SeqIsActive(name) then
                    ns.Print("|cffff8800注意：|r" .. (ns.KeyText(key) or key) .. " 也是序列「" .. ns.SequenceLabel(name) .. "」的按鍵，兩個會搶同一顆鍵，建議換一顆。")
                end
            end
        end
        d.key = key
        ApplyBindings()
        FL.Update()
        ns.Print(key and ("獨立快捷按鍵設為 " .. (ns.KeyText(key) or key) .. "。") or "已清除這個獨立快捷的按鍵。")
    end
    CapButton("清除按鍵", -50, function() SetKey(cap.idx, nil) end)
    CapButton("取消", 50, function() cap:Hide() end)
    local function Mods()
        return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
    end
    cap:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then self:Hide() return end
        if key:find("SHIFT") or key:find("CTRL") or key:find("ALT") or key == "UNKNOWN" then return end
        SetKey(self.idx, Mods() .. key)
    end)
    cap:SetScript("OnMouseDown", function(self, button)
        local map = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
        if map[button] then SetKey(self.idx, Mods() .. map[button]) end
    end)
    cap:SetScript("OnMouseWheel", function(self, delta)
        SetKey(self.idx, Mods() .. (delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"))
    end)
    cap:EnableMouseWheel(true)
    function FL.CaptureKey(idx)
        if InCombatLockdown() then ns.Print("戰鬥中不能改按鍵。") return end
        local d = List()[idx]
        if not d then return end
        cap.idx = idx
        cap.text:SetText("請按下要給「" .. Label(d) ..
            "」的按鍵\n|cffaaaaaa可以加 Shift／Ctrl／Alt，滑鼠中鍵、側鍵、滾輪也可以；Esc 取消|r")
        cap:Show()
    end

    function FL.Menu(b)
        local idx = b.idx
        local d = idx and List()[idx]
        if not d then return end
        local c = Cfg()
        local sizes = {}
        for _, s in ipairs({ 24, 30, 36, 42, 48, 56, 64 }) do
            sizes[#sizes + 1] = { text = s .. (s == c.size and "（預設）" or ""), checked = (SizeOf(d) == s), func = function()
                if InCombatLockdown() then return end
                d.size = (s ~= c.size) and s or nil
                Rebuild()
            end }
        end
        local allSizes = {}
        for _, s in ipairs({ 24, 30, 36, 42, 48, 56, 64 }) do
            allSizes[#allSizes + 1] = { text = tostring(s), checked = (c.size == s), func = function()
                if InCombatLockdown() then return end
                c.size = s
                for _, o in ipairs(List()) do o.size = nil end
                Rebuild()
            end }
        end
        EasyMenu({
            { text = Label(d), isTitle = true, notCheckable = true },
            { text = "設定按鍵…" .. (d.key and ("（目前 " .. (ns.KeyText(d.key) or d.key) .. "）") or ""), notCheckable = true, func = function() FL.CaptureKey(idx) end },
            { text = "這一顆的大小", notCheckable = true, hasArrow = true, menuList = sizes },
            { text = "全部的大小", notCheckable = true, hasArrow = true, menuList = allSizes },
            { text = "吸附（靠近別的獨立快捷時自動貼齊）", isNotRadio = true, checked = c.snap, func = function() c.snap = not c.snap end },
            { text = "綁定（貼在一起的整組一起移動；Alt＋中鍵只拖一顆）", isNotRadio = true, checked = c.group, func = function()
                c.group = not c.group
                ns.Print(c.group and "獨立快捷：綁定開（貼在一起的整組一起移動）。" or "獨立快捷：綁定關（每顆分開移動）。")
            end },
            { text = "鎖定這一顆的位置", isNotRadio = true, checked = d.lock and true or false, func = function() d.lock = not d.lock or nil end },
            { text = "全部鎖定位置（所有獨立快捷都不能拖動）", isNotRadio = true, checked = c.lock and true or false, func = function()
                c.lock = not c.lock
                ns.Print(c.lock and "獨立快捷：全部鎖定位置。" or "獨立快捷：全部解除鎖定（個別鎖定的那幾顆還是鎖著）。")
            end },
            { text = "顯示按鍵", isNotRadio = true, checked = c.keyOn, func = function() c.keyOn = not c.keyOn FL.Update() end },
            { text = "編輯模式（可以拖動，出現網格）", isNotRadio = true, checked = FL.editMode and true or false, func = function() FL.SetEditMode(not FL.editMode) end },
            { text = "滑鼠指著時顯示提示", isNotRadio = true, checked = not c.tipOff, func = function() c.tipOff = (not c.tipOff) or nil end },
            { text = "隱藏全部獨立快捷（/sc 設定 →「快捷」分頁再打開）", notCheckable = true, func = function() FL.SetShown(false) end },
            { text = "|cffff6060移除這一顆|r", notCheckable = true, func = function() FL.Remove(idx) end },
            { text = "|cffff6060全部移除|r", notCheckable = true, func = function()
                if InCombatLockdown() then return end
                wipe(List())
                Rebuild()
            end },
        }, floatMenu, "cursor", 0, 0, "MENU")
    end

    -- 外觀：冷卻、距離／法力不足、buff／DoT 剩餘、物品數量、按鍵（戰鬥中也能更新）
    -- 圖騰：場上這個圖騰的剩餘秒數（圖騰名稱＝技能名稱開頭，例如「灼熱圖騰 VII」）；沒有回傳 nil
    local isShaman
    local seqSpellCache = {}
    local function TotemLeft(sp)
        if not sp then return end
        local base = BaseName(sp)
        local stex = select(3, GetSpellInfo(base))
        stex = stex and stex:lower()
        for slot = 1, 4 do
            local have, tname, start, dur, ttex = GetTotemInfo(slot)
            -- 名稱開頭相同，或圖示相同（各語系圖騰名稱寫法不一，圖示一定一樣）
            if have and tname and tname ~= "" and (tname:find(base, 1, true) == 1
                or (stex and ttex and ttex:lower() == stex)) then
                if not dur or dur <= 0 then return 0 end
                return math.max(0, start + dur - GetTime())
            end
        end
    end
    -- 從圖騰列拖出來的（d.totem＝"@totem:fire" 等）：這一系現在場上的圖騰
    --   回傳 技能名稱（對得到列裡的技能才有）, 圖示, 剩餘秒數；場上沒有回傳 nil
    local function SlotTotem(d)
        local ex = d.totem and EXTRAS[d.totem]
        if not ex then return end
        local have, tname, start, dur, ttex = GetTotemInfo(ex.slot)
        if not (have and tname and tname ~= "") then return end
        local left = (dur and dur > 0) and math.max(0, start + dur - GetTime()) or 0
        local lt = ttex and ttex:lower()
        for _, e in ipairs(ExtraEntriesRaw(d.totem)) do
            if tname:find(e.spell, 1, true) == 1 or (lt and e.tex and e.tex:lower() == lt) then
                return e.spell, ttex or e.tex, left
            end
        end
        return nil, ttex, left
    end
    FL.SlotTotem = SlotTotem
    local function AuraLeft(d)
        if d.totem then
            local _, _, left = SlotTotem(d)
            return left
        end
        local sp = d.spell or SeqSpell(d)
        if isShaman == nil then isShaman = select(2, UnitClass("player")) == "SHAMAN" end
        if isShaman then
            local t = TotemLeft(sp)
            if t then return t end
            -- 序列：現在要放的不是場上的圖騰時（例如單一圖騰序列放完了），看序列裡的每個技能
            if d.seq then
                -- 序列裡的技能每 2 秒才重新解析一次（獨立快捷每 0.1 秒更新）
                local c = seqSpellCache[d.seq]
                if not c or GetTime() - c.t > 2 then
                    c = { t = GetTime(), list = StaticEntries(d.seq, MINI) }
                    seqSpellCache[d.seq] = c
                end
                for _, e in ipairs(c.list) do
                    t = TotemLeft(e.spell)
                    if t then return t end
                end
            end
        end
        if not sp then return end
        local n = BaseName(sp)
        -- 目標身上的 debuff（自己上的；共用的破甲、精靈之火、獵人印記、審判…隊友上的也算），連層數一起回傳
        local left, count = TargetDebuff(n)
        if left then return left, count end
        local name, _, _, c, _, _, exp = UnitAura("player", n, nil, "HELPFUL")
        if not name then return end
        return (exp and exp > 0) and (exp - GetTime()) or 0, (c and c > 0) and c or 1
    end
    -- 面板上這個序列那一列現在的亮燈（顏色、亮度）；面板關著或沒亮就回傳 nil
    local function RowGlow(name)
        for _, r in ipairs(rows) do
            if r.name == name and r:IsVisible() and r.glow and r.glow:IsShown() then
                local cr, cg, cb = r.glow:GetVertexColor()
                return cr, cg, cb, r.glow:GetAlpha()
            end
        end
    end
    FL.RowGlow = RowGlow
    -- 現在是不是「使用中」：目前的姿態／形態／光環／領域，或正在用的技能（自動射擊、下一擊…）
    local function IsActiveNow(sp)
        local base = BaseName(sp)
        local n = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
        for i = 1, n do
            local _, name, active = GetShapeshiftFormInfo(i)
            if active and name == base then return true end
        end
        return (IsCurrentSpell and IsCurrentSpell(base)) and true or false
    end
    FL.IsActiveNow = IsActiveNow
    local function FmtLeft(s)
        if s >= 60 then return format("%dm", math.ceil(s / 60)) end
        if s >= 10 then return format("%d", math.floor(s)) end
        return format("%.1f", s)
    end
    function FL.Update()
        local c = Cfg()
        for i, d in ipairs(List()) do
            local b = buttons[i]
            if b and b:IsShown() then
                local tex = Tex(d)
                if d.totem then
                    -- 圖騰列拖出來的：跟著目前放置的圖騰換圖示，點擊也改放那個（戰鬥中先換圖示，脫戰才改施放）
                    local cur, ttex = SlotTotem(d)
                    if cur and cur ~= d.spell then
                        d.spell = cur
                        if InCombatLockdown() then pending = true else b:SetAttribute("spell1", cur) end
                    end
                    tex = ttex or Tex(d)
                end
                if tex then b.tex:SetTexture(tex) end
                local start, dur, usable, noMana, range
                local sp, seqTex, seqItem
                if d.spell then sp = d.spell elseif d.seq then sp, seqTex, seqItem = SeqSpell(d) end
                b.count:SetText("")
                if seqItem then
                    -- 序列現在要用的是物品（/use 法力藍寶石）：冷卻、數量讀物品的
                    start, dur = GetItemCooldown(seqItem)
                    local n = GetItemCount(seqItem, nil, true) or 0
                    usable = n > 0 and IsUsableItem(seqItem) ~= false and K.SeqCanCast(d.seq)
                    local stack = select(8, GetItemInfo(seqItem)) or 1
                    if n == 0 then b.count:SetText("|cffff40400|r")
                    elseif n > 1 or stack > 1 then b.count:SetText(n) end
                elseif d.seq and not sp then
                    -- 序列現在沒有可以放的（都在冷卻／條件不符）
                    usable = false
                elseif sp then
                    start, dur = GetSpellCooldown(sp)
                    usable, noMana = IsUsableSpell(sp)
                    if d.seq and not K.SeqCanCast(d.seq) then usable = false end
                    range = UnitExists("target") and IsSpellInRange(BaseName(sp), "target")
                elseif d.item then
                    start, dur = GetItemCooldown(d.item)
                    usable = IsUsableItem(d.item)
                    local n = GetItemCount(d.item, nil, true)
                    b.count:SetText((n and n > 1) and n or "")
                else
                    start, dur = GetInventoryItemCooldown("player", d.slot)
                    usable = true
                end
                local onCD = ShowCD(b.cd, start, dur)
                if range == 0 then
                    b.tex:SetVertexColor(1, 0.3, 0.3)
                elseif noMana then
                    b.tex:SetVertexColor(0.4, 0.5, 1)
                elseif not usable or onCD then
                    b.tex:SetVertexColor(0.45, 0.45, 0.45)
                else
                    b.tex:SetVertexColor(1, 1, 1)
                end
                b.tex:SetDesaturated(onCD and true or false)
                -- 按鍵：自己設的優先；序列沒另外設就顯示那個序列本來的按鍵
                local key = d.key
                if not key and d.seq then
                    local sd = SeqCastDB.seqs[d.seq]
                    key = sd and sd.key and ns.SeqIsActive(d.seq) and sd.key or nil
                end
                b.key:SetText(c.keyOn and ShortKey(key) or "")
                local on = sp and IsActiveNow(sp)
                if on then
                    b.checked:Show()
                    if usable == false or onCD then b.tex:SetVertexColor(1, 1, 1) end
                else
                    b.checked:Hide()
                end
                local left, stacks = AuraLeft(d)
                -- 層數（破甲 5 層…）：顯示在右下角（物品數量才用到那個位置，技能不會衝突）
                if stacks and stacks > 1 and (b.count:GetText() or "") == "" then
                    b.count:SetText("|cffffd200" .. stacks .. "|r")
                end
                if left and on then
                    b.glow:Hide()   -- 姿態本身也是 buff：只亮白框，不另外亮綠框
                    b.aura:SetText(left > 0 and FmtLeft(left) or "")
                elseif left then
                    b.glow:SetVertexColor(0.3, 1, 0.3)
                    b.glow:SetAlpha(1)
                    b.glow:Show()
                    b.aura:SetText(left > 0 and FmtLeft(left) or "")
                else
                    b.glow:Hide()
                    b.aura:SetText("")
                end
                -- 序列：跟面板那一列一樣亮燈（觸發＝金、缺 DoT＝橘紅、冷卻好了＝藍、斷法＝白），優先於綠框
                if d.seq then
                    local r, g, bl, a = RowGlow(d.seq)
                    if r then
                        b.glow:SetVertexColor(r, g, bl)
                        b.glow:SetAlpha(math.max(a or 1, 0.35))
                        b.glow:Show()
                    end
                end
            end
        end
    end

    -- 技能書：中鍵拖技能＝直接拖出成獨立快捷（左鍵拖照舊放動作條）
    --   只在遊戲原本的拖曳處理之後補一段（HookScript），不改技能書本身的施法
    local function HookSpellBook()
        for i = 1, (tonumber(SPELLS_PER_PAGE) or 12) do
            local sb = _G["SpellButton" .. i]
            if type(sb) == "table" and sb.HookScript and not sb.scFloatHooked then
                sb.scFloatHooked = true
                sb:RegisterForDrag("LeftButton", "MiddleButton")
                sb:HookScript("OnDragStart", function(self, button)
                    if button ~= "MiddleButton" then return end
                    ClearCursor()   -- 遊戲原本的處理會把技能拿到游標上，中鍵不要
                    local book = (SpellBookFrame and SpellBookFrame.bookType) or BOOKTYPE_SPELL or "spell"
                    local id = SpellBook_GetSpellID and SpellBook_GetSpellID(self:GetID())
                    if not id or id <= 0 then return end
                    local name = GetSpellName(id, book)
                    if not name or (IsPassiveSpell and IsPassiveSpell(id, book)) then return end
                    FL.TearOff({ spell = name })
                end)
            end
        end
    end
    FL.HookSpellBook = HookSpellBook

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:RegisterEvent("SPELLS_CHANGED")
    ev:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_LOGIN" then
            pcall(HookSpellBook)
            Rebuild()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pending then Rebuild() end
        else
            FL.Update()
        end
    end)
    local acc = 0
    ev:SetScript("OnUpdate", function(self, el)
        -- 拖曳中放開了中鍵卻沒收到「放開」（小圖示在拖曳中被重新排版）：照樣放下並吸附
        if FL.moving and not IsMouseButtonDown("MiddleButton") then StopMoving() end
        acc = acc + el
        if acc < 0.1 then return end
        acc = 0
        if #buttons > 0 then FL.Update() end
    end)
end
K.SetupFloats()
