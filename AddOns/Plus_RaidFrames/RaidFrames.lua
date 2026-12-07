------------------------------------------------------------
-- 團隊框架（仿 Cell）
--   外觀：Cell 風格平面血條（職業色血條＋深色損失血量）、白色名字、底部狀態文字
--   版面配置：可建立多個版面，依「單人／小隊／10／25／40 人團隊／戰場／競技場」自動切換
--   指示器：名字、狀態、血量、能量、坦補輸出、團長、就位確認、團隊標記、仇恨、外部減傷、自身減傷、
--           可驅散、減益列、團隊減益（大圖示＋發光）、缺少增益，以及自訂指示器（圖示／色塊／進度條／文字／邊框／血條顏色）
--   團隊減益：Cell 的巫妖王副本清單（各副本、各首領），可開關、調整優先順序、發光、自己新增
--   點擊施法：滑鼠左／右／中／4／5 鍵、滾輪、鍵盤按鍵＋Shift／Ctrl／Alt，對框施法、選取、選單、巨集
--   設定：/duiraid（或 /plus 插件總覽 →「團隊框架」→「設定」、小地圖按鈕）；/duiraid test 預覽
--   Cell 的授權只允許個人私用修改：這份是自己用的，請不要公開散布
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("raid", "團隊框架",
    "仿 Cell 的團隊框架：版面配置自動切換、指示器、團隊減益、點擊施法；有預覽模式。/duiraid", {
        defaults = { locked = true },
    })
local D = P.RegisterModule("dispel", "一鍵驅散",
    "團隊框架上：可驅散的減益會亮色；右鍵驅散、Shift＋右鍵第二種驅散（可在「點擊施法」改）。", {})

local C = {}
M.C = C
C.M, C.D = M, D
C.MEDIA = "Interface\\AddOns\\Plus_RaidFrames\\Media\\"

------------------------------------------------------------
-- 法術清單（巫妖王版本）
------------------------------------------------------------
-- 外部減傷（別人給的）
C.EXTERNALS = { 33206, 47788, 6940, 10278, 64205, 70940, 31821, 50720, 19752, 51052, 53480, 1044 }
-- 自身減傷
C.DEFENSIVES = { 871, 12975, 2565, 23920, 55694, 20230, 48792, 48707, 55233, 49222, 51271, 49039,
    22812, 61336, 22842, 498, 642, 45438, 47585, 31224, 26669, 19263, 30823, 47986, 20594, 66233 }
-- 減益列不顯示的（虛弱靈魂、自律、力竭、心滿意足、低體溫、剛包紮、逃亡者、復活虛弱、寒冰王座寒氣…）
C.DEBUFF_BLACKLIST = { 6788, 25771, 57723, 57724, 41425, 11196, 26013, 71041, 15007, 8326, 69127, 61987, 57940 }
-- 缺少增益（只檢查自己會的）：每組任一個在身上就算有
C.MISSING = {
    PRIEST = { { 48161, 48162 }, { 48169, 48170 }, { 48073, 48074 } },
    DRUID = { { 48469, 48470 } },
    MAGE = { { 42995, 43002, 61024, 61316 } },
}
-- 驅散：{ 法術ID, 能驅散的類型 }，第一個會的＝右鍵、第二個＝Shift＋右鍵
C.DISPELS = {
    PALADIN = { { 4987, { Magic = true, Poison = true, Disease = true } }, { 1152, { Poison = true, Disease = true } } },
    PRIEST = { { 527, { Magic = true } }, { 552, { Disease = true } }, { 528, { Disease = true } } },
    DRUID = { { 2782, { Curse = true } }, { 2893, { Poison = true } }, { 8946, { Poison = true } } },
    SHAMAN = { { 51886, { Curse = true, Poison = true, Disease = true } }, { 526, { Poison = true, Disease = true } } },
    MAGE = { { 475, { Curse = true } } },
}
-- 預設的「我的增益」自訂指示器（各職業常用 HoT／增益）
C.MYBUFFS = {
    PRIEST = { 48068, 48066, 41635, 10060, 6346 },
    DRUID = { 48441, 48443, 48451, 53251 },
    PALADIN = { 53563, 53601, 6940, 1044, 10278 },
    SHAMAN = { 49284, 61301, 16237 },
    ROGUE = { 57933 }, MAGE = { 54646 }, WARRIOR = { 3411, 50720 }, DEATHKNIGHT = { 49016 },
    HUNTER = { 34477 }, WARLOCK = { 20707 },
}
C.DEBUFF_COLOR = {
    Magic = { 0.2, 0.6, 1 }, Curse = { 0.6, 0, 1 }, Disease = { 0.6, 0.4, 0 }, Poison = { 0, 0.6, 0 },
    none = { 0.8, 0, 0 },
}
C.CLASS_ORDER = "WARRIOR,DEATHKNIGHT,PALADIN,PRIEST,SHAMAN,DRUID,ROGUE,MAGE,WARLOCK,HUNTER"

------------------------------------------------------------
-- 預設值（照 Cell）
------------------------------------------------------------
C.POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
C.POINT_NAMES = { TOPLEFT = "左上", TOP = "上", TOPRIGHT = "右上", LEFT = "左", CENTER = "中間", RIGHT = "右",
    BOTTOMLEFT = "左下", BOTTOM = "下", BOTTOMRIGHT = "右下" }

-- 內建指示器（順序＝清單順序）；name 是設定介面顯示的名字
C.BUILTINS = {
    { key = "nameText", name = "名字", enabled = true, point = "CENTER", rel = "CENTER", x = 0, y = 0, size = 13,
        colorMode = "custom", color = { 1, 1, 1 }, widthPct = 100, showGroup = false },
    { key = "statusText", name = "狀態文字", enabled = true, point = "BOTTOM", x = 0, y = 0, size = 11,
        showTimer = true, showBg = true },
    { key = "healthText", name = "血量文字", enabled = false, point = "TOP", rel = "CENTER", x = 0, y = -6, size = 10,
        format = "percent", hideFull = false, color = { 1, 1, 1 } },
    { key = "powerText", name = "能量文字", enabled = false, point = "BOTTOMRIGHT", rel = "BOTTOMRIGHT", x = 0, y = 3, size = 10,
        format = "number", hideFull = true, color = { 1, 1, 1 } },
    { key = "healthThresholds", name = "血量門檻線", enabled = false, value = 35, thickness = 1, color = { 1, 0, 0, 1 } },
    { key = "roleIcon", name = "坦／補／輸出圖示", enabled = true, point = "TOPLEFT", rel = "TOPLEFT", x = 0, y = 0, size = 11,
        hideDamager = false },
    { key = "leaderIcon", name = "團長／助理／分裝", enabled = true, point = "TOPLEFT", rel = "TOPLEFT", x = 1, y = -10, size = 11,
        hideInCombat = true },
    { key = "combatIcon", name = "戰鬥中圖示", enabled = false, point = "BOTTOMRIGHT", rel = "BOTTOMRIGHT", x = 4, y = -4, size = 16 },
    { key = "readyCheckIcon", name = "就位確認", enabled = true, point = "CENTER", rel = "CENTER", x = 0, y = 0, size = 16 },
    { key = "playerRaidIcon", name = "團隊標記（隊友）", enabled = true, point = "TOP", rel = "TOP", x = 0, y = 3, size = 14, alpha = 77 },
    { key = "targetRaidIcon", name = "團隊標記（隊友的目標）", enabled = false, point = "TOP", rel = "TOP", x = -14, y = 3, size = 14, alpha = 77 },
    { key = "aggroBlink", name = "仇恨（閃爍方塊）", enabled = true, point = "TOPLEFT", rel = "TOPLEFT", x = 0, y = 0, size = 11 },
    { key = "aggroBar", name = "仇恨（上方條）", enabled = true, point = "BOTTOMLEFT", rel = "TOPLEFT", x = 0, y = -1, width = 20, height = 4 },
    { key = "aggroBorder", name = "仇恨（邊框）", enabled = false, thickness = 2 },
    { key = "externalCooldowns", name = "外部減傷", enabled = true, point = "RIGHT", rel = "RIGHT", x = 2, y = 5, width = 12, height = 20,
        num = 2, orientation = "right-to-left", showDuration = true },
    { key = "defensiveCooldowns", name = "自身減傷", enabled = true, point = "LEFT", rel = "LEFT", x = -2, y = 5, width = 12, height = 20,
        num = 2, orientation = "left-to-right", showDuration = true },
    { key = "dispels", name = "可驅散", enabled = true, point = "BOTTOMRIGHT", rel = "BOTTOMRIGHT", x = 0, y = 4, size = 12,
        onlyMine = true, highlight = "gradient-half", orientation = "right-to-left" },
    { key = "debuffs", name = "減益列", enabled = true, point = "BOTTOMLEFT", rel = "BOTTOMLEFT", x = 1, y = 4, size = 15,
        num = 4, orientation = "left-to-right", showDuration = true, onlyDispellable = false, excludeImportant = true,
        blacklist = nil },
    { key = "raidDebuffs", name = "團隊減益（首領）", enabled = true, point = "CENTER", rel = "CENTER", x = 0, y = 3, size = 22,
        num = 1, orientation = "left-to-right", border = 2, showDuration = true },
    { key = "missingBuffs", name = "缺少增益", enabled = false, point = "BOTTOMRIGHT", rel = "BOTTOMRIGHT", x = 0, y = 4, size = 13,
        orientation = "right-to-left" },
}
C.BUILTIN_BY_KEY = {}
for _, b in ipairs(C.BUILTINS) do C.BUILTIN_BY_KEY[b.key] = b end

-- 自訂指示器的種類
C.CUSTOM_TYPES = {
    { "icons", "圖示（多個）" }, { "icon", "圖示（一個）" }, { "rect", "色塊" }, { "bar", "進度條" },
    { "text", "文字（秒數）" }, { "border", "邊框發光" }, { "color", "血條變色" },
}

local function Copy(t)
    if type(t) ~= "table" then return t end
    local n = {}
    for k, v in pairs(t) do n[k] = Copy(v) end
    return n
end
C.Copy = Copy

function C.NewCustom(name, typ, auraType)
    return {
        custom = true, key = "custom" .. math.floor(GetTime() * 1000) % 100000000, name = name, type = typ,
        auraType = auraType or "buff", castBy = "me", auras = {}, enabled = true,
        point = "TOPRIGHT", rel = "TOPRIGHT", x = 0, y = 0, size = 12, width = 12, height = 12,
        num = 3, orientation = "right-to-left", color = { 0, 1, 0, 1 }, showDuration = true, showStack = true, textSize = 11,
    }
end

-- 把所有職業的常用增益加進「我的增益」（已經有的不重複；自己加的保留）
function C.AddAllMyBuffs(ci)
    local have = {}
    for _, id in ipairs(ci.auras) do have[math.abs(tonumber(id) or 0)] = true end
    for _, cls in ipairs({ "PRIEST", "DRUID", "PALADIN", "SHAMAN", "ROGUE", "MAGE", "WARRIOR", "DEATHKNIGHT", "HUNTER", "WARLOCK" }) do
        for _, id in ipairs(C.MYBUFFS[cls] or {}) do
            if not have[id] then have[id] = true ci.auras[#ci.auras + 1] = id end
        end
    end
end

function C.NewLayout()
    local l = {
        width = 100, height = 50, powerSize = 2, orientation = "vertical", anchor = "TOPLEFT",
        spacingX = 3, spacingY = 3, groupSpacing = 0, unitsPerColumn = 5, maxColumns = 8,
        combineGroups = false, sortBy = "group", barOrientation = "horizontal",
        groupFilter = { true, true, true, true, true, true, true, true },
        showSolo = true, showPlayer = true,
        indicators = {},
    }
    for _, b in ipairs(C.BUILTINS) do
        local i = Copy(b)
        i.name = nil
        l.indicators[#l.indicators + 1] = i
    end
    -- 我的增益：所有職業的常用增益都放（只顯示自己放的，別職業的不會出現）；版面是所有角色共用的
    local ci = C.NewCustom("我的增益", "icons", "buff")
    ci.key = "custommybuffs"
    ci.allClassV1 = true
    C.AddAllMyBuffs(ci)
    l.indicators[#l.indicators + 1] = ci
    return l
end

C.APPEARANCE = {
    scale = 1, texture = "cell", font = "default", outline = "shadow",
    barMode = "class", barColor = { 0.2, 0.2, 0.2 },
    lossMode = "class_dark", lossColor = { 0.667, 0, 0 },
    deathOn = false, deathColor = { 0.545, 0, 0 },
    powerMode = "power", powerColor = { 0.7, 0.7, 0.7 },
    barAlpha = 1, lossAlpha = 1, bgAlpha = 1,
    targetHL = true, targetColor = { 1, 0.31, 0.31, 1 },
    hoverHL = true, mouseoverColor = { 1, 1, 1, 0.6 }, highlightSize = 1,
    outOfRangeAlpha = 0.45,
    healPred = true, healCustom = false, healColor = { 1, 1, 1, 0.4 },
    auraAnim = true, decimal = 0,
}
C.GENERAL = { tooltip = true, tooltipCombat = true, gps = true, previewNum = 25 }
C.AUTO = { solo = "預設", party = "預設", raid10 = "預設", raid25 = "預設", raid40 = "預設", bg = "預設", arena = "預設" }
C.AUTO_ORDER = { { "solo", "單人" }, { "party", "小隊" }, { "raid10", "10 人團隊" }, { "raid25", "25 人團隊" },
    { "raid40", "40 人團隊" }, { "bg", "戰場" }, { "arena", "競技場" } }

-- 點擊施法預設：左鍵選取、右鍵驅散（沒有驅散＝選單）、Shift＋右鍵第二種驅散、Ctrl＋右鍵選單
C.CLICKS = {
    { mod = "", key = "Left", action = "target" },
    { mod = "", key = "Right", action = "dispel1" },
    { mod = "shift", key = "Right", action = "dispel2" },
    { mod = "ctrl", key = "Right", action = "menu" },
}
C.ACTIONS = {
    { "target", "選取目標" }, { "menu", "右鍵選單" }, { "focus", "設為專注" }, { "assist", "協助（選取他的目標）" },
    { "spell", "施放法術" }, { "macro", "巨集" }, { "dispel1", "主要驅散（自動）" }, { "dispel2", "第二種驅散（自動）" },
    { "none", "不做任何事" },
}

------------------------------------------------------------
-- 設定檔（M.db.cell）；第一次會把舊版團隊框架的大小、排列、位置搬過來
------------------------------------------------------------
local function Fill(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then dst[k] = Copy(v) end
    end
end
C.Fill = Fill

function C.FixLayout(l)
    Fill(l, C.NewLayout())
    -- 內建指示器：缺的補上（新版加的），已有的補齊欄位
    local have = {}
    for _, i in ipairs(l.indicators) do
        if not i.custom then
            have[i.key] = true
            if C.BUILTIN_BY_KEY[i.key] then Fill(i, C.BUILTIN_BY_KEY[i.key]) i.name = nil end
        else
            Fill(i, C.NewCustom(i.name, i.type, i.auraType))
            -- 一次性：以前「我的增益」只放第一個登入角色的職業技能 → 補上所有職業的
            if i.key == "custommybuffs" and not i.allClassV1 then
                C.AddAllMyBuffs(i)
                i.allClassV1 = true
            end
        end
    end
    for n, b in ipairs(C.BUILTINS) do
        if not have[b.key] then
            local i = Copy(b)
            i.name = nil
            table.insert(l.indicators, math.min(n, #l.indicators + 1), i)
        end
    end
end

function C.InitDB()
    local db = M.db
    if not db.cell then
        local c = { layouts = {}, auto = Copy(C.AUTO), appearance = Copy(C.APPEARANCE), general = Copy(C.GENERAL),
            clicks = Copy(C.CLICKS), rd = {}, rdCustom = {} }
        local l = C.NewLayout()
        -- 舊設定搬過來（大小、排列、間距、隊伍、縮放、距離外透明度）
        if db.width then
            l.width, l.height = db.width, db.height or l.height
            l.orientation = db.orient == "horizontal" and "horizontal" or "vertical"
            l.spacingX, l.spacingY = db.unitGap or 3, db.unitGap or 3
            l.groupSpacing = math.max(0, (db.groupGap or 3) - (db.unitGap or 3))
            l.sortBy = db.sortBy == "class" and "class" or "group"
            l.powerSize = (db.showPower == false) and 0 or math.min(db.powerHeight or 2, 6)
            if db.groups then for g = 1, 8 do l.groupFilter[g] = db.groups[g] ~= false end end
            if db.showParty == false then l.showSolo = false end
            c.appearance.scale = db.scale or 1
            c.appearance.outOfRangeAlpha = db.fadeAlpha or 0.45
            if db.pos then l.pos = Copy(db.pos) end
        end
        c.layouts["預設"] = l
        db.cell = c
    end
    local c = db.cell
    Fill(c, { layouts = {}, auto = {}, appearance = {}, general = {}, clicks = Copy(C.CLICKS), rd = {}, rdCustom = {} })
    Fill(c.appearance, C.APPEARANCE)
    Fill(c.general, C.GENERAL)
    if not next(c.layouts) then c.layouts["預設"] = C.NewLayout() end
    for _, l in pairs(c.layouts) do C.FixLayout(l) end
    for k in pairs(C.AUTO) do
        if not c.auto[k] or not c.layouts[c.auto[k]] then c.auto[k] = c.layouts["預設"] and "預設" or next(c.layouts) end
    end
    C.db = c
end

function C.LayoutNames()
    local t = {}
    for n in pairs(C.db.layouts) do t[#t + 1] = n end
    table.sort(t, function(a, b)
        if a == "預設" then return true elseif b == "預設" then return false end
        return a < b
    end)
    return t
end

-- 指示器的顯示名字
function C.IndName(i)
    if i.custom then return i.name or "自訂" end
    local b = C.BUILTIN_BY_KEY[i.key]
    return b and b.name or i.key
end

-- 副本首領減益清單（取自 Cell 的巫妖王資料，名稱已轉繁體；技能名稱在遊戲裡用 GetSpellInfo 顯示）
--   數字＝用名稱比對、"字串"＝用技能 ID 比對、負數＝預設關閉
local RD_DATA = {
    { id = 753, name = "亞夏梵穹殿", kind = "raid", bosses = {
        { name = "小怪／通用", ids = { 60899, "72120", 60923 } },
        { name = "岩石看守者阿爾卡馮", ids = { 60880 } },
        { name = "火焰看守者科拉隆", ids = { 66684 } },
        { name = "寒冰看守者圖拉旺", ids = { 72090, "72004", -72034 } },
    } },
    { id = 754, name = "納克薩瑪斯", kind = "raid", bosses = {
        { name = "小怪／通用", ids = { 59899, 54708, 54709, 54769, 54772, 54805, 56538, 16856, "29849", "30094", 33661, 55318, 55322, 55331, 55334, 6713, -54714, -28440, -28801 } },
        { name = "阿努比瑞克漢", ids = { 56098, -54022 } },
        { name = "黑女巫法琳娜", ids = { 54099, -54098 } },
        { name = "邁克斯納", ids = { 28622, 28776, 54125 } },
        { name = "藥劑師諾斯", ids = { 54835, 54836, 29212, 54814, 32736 } },
        { name = "骯髒的希爾蓋", ids = { -55011, -29310 } },
        { name = "洛歐塞布", ids = { 55052, 55053, -55593, -29232 } },
        { name = "教官拉蘇維奧斯", ids = { 55550, 55470 } },
        { name = "收割者戈提克", ids = { 55645, 27825 } },
        { name = "天啟四騎士", ids = { 57369, -28832, -28833, -28834, -28835 } },
        { name = "格羅布魯斯", ids = { 28169 } },
        { name = "格拉斯", ids = { 54378, 29306 } },
        { name = "塔迪烏斯", ids = { -28059, -28084 } },
        { name = "薩菲隆", ids = { "28522", 55665, 55699, -55799 } },
        { name = "克爾蘇加德", ids = { 27808, 27819, 28410, "-55802", "-55807" } },
    } },
    { id = 755, name = "黑曜聖所", kind = "raid", bosses = {
        { name = "小怪／通用", ids = { 39647, 13737, 58947, 58940, 57759 } },
        { name = "薩塔里奧", ids = { 57491, 60708, -58105, -61248, -61251 } },
    } },
    { id = 756, name = "永恆之眼", kind = "raid", bosses = {
        { name = "瑪里苟斯", ids = { 60072, 60936, 57429, -56438, -55849, -61071 } },
    } },
    { id = 759, name = "奧杜亞", kind = "raid", bosses = {
        { name = "小怪／通用", ids = { "64847", 64766, 62845, 50370, 64698, 64697, 65102, 64967, 64942, 64971, "64988", 63615, 63673, 64638, 64649, -64653, -64655, 63551, 63568, 63272, 63548, 63549, 64740, 64919, 13704, 63755, 52719, 57807, 63775, -63757, -38064 } },
        { name = "烈焰巨獸", ids = { 62374, 62297, 62376 } },
        { name = "掌爐者伊格尼斯", ids = { 62717, 63536, 63472 } },
        { name = "鋒鱗", ids = { 64757, 64774, 64771, 64021 } },
        { name = "XT-002拆解者", ids = { 65121, 64234, 64236, -62775 } },
        { name = "鋼鐵議會", ids = { 61878, 61888, 63493, 63494, 63490 } },
        { name = "科隆加恩", ids = { 63978, 62055, 62030, 64002 } },
        { name = "歐爾莉亞", ids = { 64666, 64669, 64667, -64679, -64386 } },
        { name = "霍迪爾", ids = { 62469, 61969, 62038 } },
        { name = "托里姆", ids = { 62526, 62605, 62130, 62042, 62470, 62418, 62420, 64151, 32323, 62602, 63540, -35054, -62601, -62326, -62604 } },
        { name = "弗蕾亞", ids = { 62861, 63571, 62865, 62619, 62532 } },
        { name = "米米爾隆", ids = { 65026, 64529, 65192, 64616, -64533 } },
        { name = "維扎克斯將軍", ids = { 63276, -63277, -63420, -62692, -62661 } },
        { name = "尤格-薩隆", ids = { 63134, 63038, 63138, 63120, 63802, 63830, 64126, 64153, 64157, 64152, 64156, 64160, -64189, -64145, -63050 } },
        { name = "觀察者奧爾加隆", ids = { 62169, 64412 } },
    } },
    { id = 757, name = "十字軍試煉", kind = "raid", bosses = {
        { name = "諾森德猛獸", ids = { 66407, 66406, 66331, 66830, 66869, 66823, 66689, 66770, 66320, -66683 } },
        { name = "加拉克蘇斯大王", ids = { "66197", "66199", 66283, 66237, 66532, 66334 } },
        { name = "聯盟的冠軍", ids = { 65542, 66018, 65930, 65960, 66613 } },
        { name = "部落的冠軍", ids = { 65542, 66018, 65930, 65960, 66613 } },
        { name = "瓦格里雙子", ids = { "66069", "66075", 65950, 66001 } },
        { name = "阿努巴拉克", ids = { 67574, 66012, 67721, 66013, 65775, 66193, -66118 } },
    } },
    { id = 760, name = "奧妮克希亞的巢穴", kind = "raid", bosses = {
        { name = "小怪／通用", ids = { 18958, 12097 } },
        { name = "奧妮克希亞", ids = { -18431 } },
    } },
    { id = 758, name = "冰冠城塞", kind = "raid", bosses = {
        { name = "小怪／通用", ids = { 70980, 70964, 69483, 69903, -69911, -69917, -69930, -69975, 70189, -70362, 71089, 71127, 70426, 70423, 70435, 70408, 70451, 70409, 71647, 71257, 71316, "71330", 71320, 71327, "71318", 71386, 71380, -36922 } },
        { name = "瑪洛加爾領主", ids = { 69065, 69146 } },
        { name = "亡語者女士", ids = { 71289, 71237, 70659, 71204, 71001, -71420, -72905 } },
        { name = "死亡使者薩魯法爾", ids = { 72385, 72410, 72769, 72293 } },
        { name = "爛腸", ids = { 69240, 69278, 69290, 72297, 72219, -69291 } },
        { name = "腐面", ids = { 69674, 72272, 69789 } },
        { name = "普崔塞德教授", ids = { 70911, 70672, 70447, 71278, 70853, 72451, -70353, -70308 } },
        { name = "鮮血王子議會", ids = { 71807, 71822, -73001 } },
        { name = "鮮血女王蘭娜瑟爾", ids = { 70867, 70877, "71264", "71265", 70838, 70923 } },
        { name = "踏夢者瓦莉瑟瑞婭", ids = { 70744, 70751, 72963, -70759 } },
        { name = "辛達苟薩", ids = { 69766, 69762, 70127, 70106, 69649, "70157", "-70084" } },
        { name = "巫妖王", ids = { 70338, 70541, 69409, 72133, "73654", 69242, "-73655", -72754, -72350 } },
    } },
    { id = 761, name = "晶紅聖所", kind = "raid", bosses = {
        { name = "小怪／通用", ids = { 74453, 74456, 74509, 74367, 74384, 13737, 15621, 75417 } },
        { name = "海里昂", ids = { 74567, 74562, 74795, 74792, 74531 } },
    } },
    { id = 286, name = "俄特加德之巔", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 56785, 59079, 59239, 49106, 61549 } },
        { name = "席瓦拉·索格蕾", ids = { 48278, 48277 } },
        { name = "戈托克·蒼蹄", ids = { 59263, 59264, 48131, 59271, 48132, 59265, 48144, 59268, -59267 } },
        { name = "殘忍的斯卡迪", ids = { 59330, 59334, 49092, 48639, 60020, 59247 } },
        { name = "伊米隆國王", ids = { 59300, 59304, 51750, -48585 } },
    } },
    { id = 285, name = "俄特加德要塞", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 22427, 59601, 43887, 59608, 59691, -37578, "59611", -59613, "-42702", 42972, 43936, 59605, -59599, 59686 } },
        { name = "凱雷塞斯王子", ids = { 48400, "59397" } },
        { name = "斯卡瓦爾德和達爾隆", ids = { 43650, 43651 } },
        { name = "掠奪者因格瓦爾", ids = { 59735, 42723, -61485 } },
    } },
    { id = 284, name = "勇士試煉", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 67868, 34942, 67237, 67255 } },
        { name = "總冠軍", ids = { 66043, 67534, 67710, 67542, 67594, -66044 } },
        { name = "純潔者耶德瑞克", ids = { 66940, 66862 } },
        { name = "銀色神官帕爾崔絲", ids = { 66538, 66619, 66552, 66620, -66547 } },
        { name = "黑騎士", ids = { 67781, 67823, -67808, -67719, -67722 } },
    } },
    { id = 279, name = "斯坦索姆的抉擇", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 58811, 46190, 58782, 52491, 58758, -15244, -20812, 58816 } },
        { name = "肉鉤", ids = { 58823 } },
        { name = "塑血者沙爾拉姆", ids = { 58845, 52711 } },
        { name = "時光領主埃博克", ids = { 58830, 52772, -52766, -58848 } },
        { name = "瑪爾加尼斯", ids = { 58849, 58852 } },
    } },
    { id = 274, name = "剛德拉克", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 59019, 59023, 58977, 58993, "58994", 58975, 58971, 58978, 61362, 55643, 58967, 58992 } },
        { name = "斯拉德蘭", ids = { 55126, 59842, 58996, 59840, -55093 } },
        { name = "達卡萊巨像", ids = { 59455, 54819, "59451" } },
        { name = "莫拉比", ids = { 59444, 55101, 55142, -55100, -55106 } },
        { name = "兇殘的伊克", ids = { 55814 } },
        { name = "迦爾達拉", ids = { 59827, 59825, 59826 } },
    } },
    { id = 271, name = "安卡罕特：古王國", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 56707, 59108, 19134, 56728, 56632, 61462, 13338, 61563, 34322, -61460, -61461, -59116 } },
        { name = "納多克斯長老", ids = { 59467, 59482 } },
        { name = "塔達拉姆王子", ids = { 59513 } },
        { name = "埃曼尼塔", ids = { 57095, 57061, 57055, -56648 } },
        { name = "傳令官沃拉茲", ids = { 59978, 59974 } },
    } },
    { id = 277, name = "石之大廳", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 59039, 59034, 43104, 46202 } },
        { name = "克萊斯塔盧斯", ids = { 50812, 50836, -50833 } },
        { name = "悲傷聖女", ids = { 59726, 59727 } },
        { name = "遠古法庭", ids = { 59868, 59864, 59865, 58461 } },
        { name = "塑鐵者斯約尼爾", ids = { 59846, 59849 } },
    } },
    { id = 276, name = "倒影大廳", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 72335, 72222, 72318, 72329, 72171, 69222 } },
        { name = "法瑞克", ids = { 72426, 72435, 72428, 72422 } },
        { name = "瑪維恩", ids = { 72383, 72362, 72363 } },
        { name = "逃離阿爾薩斯", ids = { 70176, 70144 } },
    } },
    { id = 280, name = "靈魂熔爐", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 69131, 69060, 69133, 69633 } },
        { name = "布隆亞姆", ids = { 68950, 68921 } },
    } },
    { id = 283, name = "紫羅蘭堡", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 52719, 58504, 59256, 59253, 60204, 32736, 59258 } },
        { name = "埃雷克姆", ids = { 39215, 51876, -54462 } },
        { name = "摩拉格", ids = { 54396, 54417, 59525, 54527 } },
        { name = "謝沃茲", ids = { 59485 } },
        { name = "拉文索爾", ids = { 59470, -59466 } },
        { name = "湮滅者祖拉瑪特", ids = { 59746, 59743, 54343 } },
        { name = "塞安妮苟薩", ids = { 59374, 59281, 59369 } },
    } },
    { id = 272, name = "阿茲歐-奈幽", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 52086, 59348, 59343, 59347, 59352, -59354, -59362 } },
        { name = "看門者克里克希爾", ids = { 59364, 59365, 59367, 59368, 59366, 59363 } },
        { name = "哈多諾克斯", ids = { 59417, 53418, 59419 } },
        { name = "阿努巴拉克", ids = { 59433, 59359, 59349, 59350, -59431 } },
    } },
    { id = 278, name = "薩倫之淵", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 1258997, 1258437, 1261921, 50661, 69578, 70278, 70292, 70388, 70391, 70392, 70393, 69581, 69603, 69579, 34779, 1258434, 1264186, 1258459, 1262930, 1259132, 157736, 1258448, 1258826 } },
        { name = "熔爐之主加弗斯特", ids = { -68786, -68771 } },
        { name = "伊克和科瑞克", ids = { 68987, 68989, 69024 } },
        { name = "天災領主泰蘭努斯", ids = { 69275, 69245, 69238 } },
    } },
    { id = 273, name = "德拉克薩隆要塞", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 50379, 59018, 59007, 46202, 32330, 49704, 59009, 6253, 49711, 35011, 51240, 16856, 36094, 33661, 59011, 59010, -9080 } },
        { name = "托爾戈", ids = { 49637 } },
        { name = "召喚者諾沃斯", ids = { 59856, 47346, 59854, 8147 } },
        { name = "暴龍之王爵德", ids = { 48920, 48878, 48873, 13738, 22686, -59422, -49710 } },
        { name = "先知薩隆亞", ids = { 59972, 49544, 59969, 59971, -49356, -53463 } },
    } },
    { id = 275, name = "雷光大廳", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 59165, 59085, 59142, 59166, -52773, 61510, -22424, 19134, -23600, 59168, 59178, -59151, 32315 } },
        { name = "比亞格里將軍", ids = { 58747, 16856 } },
        { name = "沃爾坎", ids = { 59530 } },
        { name = "艾歐納爾", ids = { 59795, 59834 } },
    } },
    { id = 281, name = "奧核之心", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 56777, 47779, 56776, 56933, 50132, 56860, 47700, -56837, -38384, -48053, -30633 } },
        { name = "指揮官斯托比德", ids = { 19134, 60067 } },
        { name = "指揮官庫魯爾格", ids = { 19134, 60067 } },
        { name = "大魔導師泰蕾絲塔", ids = { 47731, 56935, 47736, -56936 } },
        { name = "阿諾瑪魯斯", ids = { 57063 } },
        { name = "塑樹者奧莫洛克", ids = { 61556 } },
        { name = "克莉斯塔薩", ids = { 48179, 57091, 48095 } },
    } },
    { id = 282, name = "奧核之環", kind = "party", bosses = {
        { name = "小怪／通用", ids = { 50690, 38047, 50731, 59260, 54074, 59269, 59211, -50535, -59278 } },
        { name = "瓦爾洛斯·雲擊", ids = { 59371 } },
        { name = "法師領主伊洛姆", ids = { 59376, 58025, -51103 } },
    } },
}
C.RD_DATA = RD_DATA


------------------------------------------------------------
-- 查表：外部／自身減傷、黑名單、缺少增益、驅散、團隊減益
------------------------------------------------------------
do
local function NameSet(ids)
    local t = {}
    for _, id in ipairs(ids or {}) do
        local n = GetSpellInfo(math.abs(tonumber(id) or 0))
        if n then t[n] = true end
    end
    return t
end
C.NameSet = NameSet

local function Known(id)
    local n = GetSpellInfo(id)
    return n and GetSpellInfo(n) and n
end

function C.ScanDispels()
    C.canDispel = {}
    C.spellRight, C.spellShift = nil, nil
    local _, cls = UnitClass("player")
    for _, d in ipairs(C.DISPELS[cls] or {}) do
        local n = Known(d[1])
        if n then
            if not C.spellRight then C.spellRight = n elseif not C.spellShift and n ~= C.spellRight then C.spellShift = n end
            for t in pairs(d[2]) do C.canDispel[t] = true end
        end
    end
end

function C.BuildSpells()
    C.extNames = NameSet(C.EXTERNALS)
    C.defNames = NameSet(C.DEFENSIVES)
    C.missing = {}
    local _, cls = UnitClass("player")
    for _, grp in ipairs(C.MISSING[cls] or {}) do
        if Known(grp[1]) or (grp[2] and Known(grp[2])) then
            local _, _, icon = GetSpellInfo(grp[1])
            C.missing[#C.missing + 1] = { names = NameSet(grp), icon = icon }
        end
    end
    C.ScanDispels()
end

-- 團隊減益：每個首領的清單（內建＋自己新增，套用自己的開關／順序／發光）
function C.BossKey(inst, boss) return inst.id .. ":" .. boss.name end
function C.BossList(inst, boss)
    local key = C.BossKey(inst, boss)
    local saved = C.db.rd[key] or {}
    local opts = saved.opts or {}
    local byId, list = {}, {}
    local function add(raw, custom)
        local s = tostring(raw)
        local isStr = type(raw) == "string"
        local id = math.abs(tonumber(raw) or 0)
        if id == 0 or byId[id] then return end
        local e = { id = id, byId = isStr, on = not s:find("^%-"), custom = custom }
        local o = opts[id]
        if o then
            if o.on ~= nil then e.on = o.on end
            if o.byId ~= nil then e.byId = o.byId end
            e.glow, e.color = o.glow, o.color
        end
        byId[id] = e
        list[#list + 1] = e
    end
    for _, raw in ipairs(boss.ids) do add(raw, false) end
    for _, raw in ipairs((C.db.rdCustom[key]) or {}) do add(raw, true) end
    -- 自己排過順序：照存的順序，新的放後面
    if saved.order then
        local pos = {}
        for n, id in ipairs(saved.order) do pos[id] = n end
        local base = #saved.order
        for n, e in ipairs(list) do e.sort = pos[e.id] or (base + n) end
        table.sort(list, function(a, b) return a.sort < b.sort end)
    end
    return list, key
end

function C.BuildRD()
    C.rdName, C.rdId = {}, {}
    for _, inst in ipairs(C.RD_DATA) do
        for _, boss in ipairs(inst.bosses) do
            local list = C.BossList(inst, boss)
            local prio = 0
            for _, e in ipairs(list) do
                if e.on then
                    prio = prio + 1
                    local v = { prio = prio, glow = e.glow or "none", color = e.color }
                    if e.byId then
                        if not C.rdId[e.id] or C.rdId[e.id].prio > prio then C.rdId[e.id] = v end
                    else
                        local n = GetSpellInfo(e.id)
                        if n and (not C.rdName[n] or C.rdName[n].prio > prio) then C.rdName[n] = v end
                    end
                end
            end
        end
    end
end
end

------------------------------------------------------------
-- 小元件：圖示（冷卻轉圈＋秒數＋層數＋發光）
------------------------------------------------------------
do
local FLAT = P.FLAT
local BD = { bgFile = FLAT, edgeFile = FLAT, edgeSize = 1, insets = { left = 0, right = 0, top = 0, bottom = 0 } }
C.BD = BD
C.timed = {}   -- 要更新秒數的圖示
C.glows = {}   -- 在發光的圖示

function C.Font(fs, size, outline)
    local a = C.db and C.db.appearance
    local path = STANDARD_TEXT_FONT
    if a and a.font ~= "default" then
        local FS = DragonUI and DragonUI.FontSystem
        local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
        path = (FS and FS.Path and FS.Path(a.font)) or (LSM and LSM:Fetch("font", a.font, true)) or path
    end
    local o = outline or (a and a.outline) or "shadow"
    fs:SetFont(path, size, (o == "shadow" or o == "none") and "" or o)
    if o == "shadow" then fs:SetShadowOffset(1, -1) fs:SetShadowColor(0, 0, 0, 1) else fs:SetShadowOffset(0, 0) end
end

function C.NewIcon(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.isIcon = true
    b:SetBackdrop(BD)
    b:SetBackdropColor(0, 0, 0, 1)
    b:SetBackdropBorderColor(0, 0, 0, 1)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("TOPLEFT", 1, -1)
    b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    b.tex:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    b.cd = CreateFrame("Cooldown", nil, b)
    b.cd:SetAllPoints(b.tex)
    b.cd:SetReverse(true)
    b.cd.noCooldownCount = true
    b.top = CreateFrame("Frame", nil, b)
    b.top:SetAllPoints()
    b.top:SetFrameLevel(b.cd:GetFrameLevel() + 2)
    b.dur = b.top:CreateFontString(nil, "OVERLAY")
    b.dur:SetPoint("BOTTOMRIGHT", 2, -1)
    b.stack = b.top:CreateFontString(nil, "OVERLAY")
    b.stack:SetPoint("TOPRIGHT", 2, 1)
    b:Hide()
    return b
end

-- 設定一個圖示要顯示的光環
function C.SetIcon(b, icon, count, dur, exp, border, showDur, fontSize)
    if b.fs ~= fontSize then
        b.fs = fontSize
        C.Font(b.dur, fontSize or 10, "OUTLINE")
        C.Font(b.stack, (fontSize or 10) - 1, "OUTLINE")
        b.stack:SetTextColor(1, 1, 1)
    end
    b.tex:SetTexture(icon)
    if border then b:SetBackdropBorderColor(border[1], border[2], border[3], 1) else b:SetBackdropBorderColor(0, 0, 0, 1) end
    b.stack:SetText((count and count > 1) and count or "")
    local anim = C.db.appearance.auraAnim
    if dur and dur > 0 and exp and exp > 0 then
        if anim then
            if b.cdExp ~= exp or b.cdDur ~= dur then
                b.cdExp, b.cdDur = exp, dur
                b.cd:SetCooldown(exp - dur, dur)
            end
            b.cd:Show()
        else
            b.cd:Hide()
            b.cdExp = nil
        end
        b.exp = exp
        if showDur then C.timed[b] = true else C.timed[b] = nil b.dur:SetText("") end
    else
        b.cd:Hide()
        b.cdExp, b.exp = nil, nil
        C.timed[b] = nil
        b.dur:SetText("")
    end
    b:Show()
end

-- 發光：none／pixel（閃爍邊框）／shine（外發光）
function C.SetGlow(b, kind, color)
    if not kind or kind == "none" then
        if b.glow then b.glow:Hide() end
        C.glows[b] = nil
        return
    end
    if not b.glow then
        b.glow = CreateFrame("Frame", nil, b)
        b.glow:SetFrameLevel(b.top:GetFrameLevel() + 1)
        b.glow.edge = { }
        b.glow:SetBackdrop({ edgeFile = FLAT, edgeSize = 2 })
        b.glow.shine = b.glow:CreateTexture(nil, "OVERLAY")
        b.glow.shine:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.glow.shine:SetBlendMode("ADD")
        b.glow.shine:SetPoint("CENTER")
    end
    local g = b.glow
    local c = color or { 1, 1, 0.3, 1 }
    g:ClearAllPoints()
    if kind == "shine" then
        g:SetAllPoints()
        g:SetBackdropBorderColor(0, 0, 0, 0)
        g.shine:SetWidth(b:GetWidth() * 1.9)
        g.shine:SetHeight(b:GetHeight() * 1.9)
        g.shine:SetVertexColor(c[1], c[2], c[3], 1)
        g.shine:Show()
    else
        g:SetPoint("TOPLEFT", -3, 3)
        g:SetPoint("BOTTOMRIGHT", 3, -3)
        g:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        g.shine:Hide()
    end
    g:Show()
    C.glows[b] = true
end

-- 一排圖示（依方向接著排）
function C.Row(f, n, point, rel, x, y, w, h, orient, holder)
    f.rows = f.rows or {}
    local list = holder or {}
    for k = 1, n do
        local b = list[k] or C.NewIcon(f.ov)
        list[k] = b
        b:SetWidth(w)
        b:SetHeight(h)
        b:ClearAllPoints()
        if k == 1 then
            b:SetPoint(point, f, rel or point, x, y)
        elseif orient == "right-to-left" then
            b:SetPoint("RIGHT", list[k - 1], "LEFT", 0, 0)
        elseif orient == "top-to-bottom" then
            b:SetPoint("TOP", list[k - 1], "BOTTOM", 0, 0)
        elseif orient == "bottom-to-top" then
            b:SetPoint("BOTTOM", list[k - 1], "TOP", 0, 0)
        else
            b:SetPoint("LEFT", list[k - 1], "RIGHT", 0, 0)
        end
    end
    for k = n + 1, #list do list[k]:Hide() end
    list.n = n
    return list
end
end

------------------------------------------------------------
-- 建立一格（真的安全按鈕或預覽用的假框都用這個）
------------------------------------------------------------
do
local FLAT = P.FLAT
local ROLE_TEX = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
C.ROLE_COORD = {
    tank = { 0, 19 / 64, 22 / 64, 41 / 64 },
    heal = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    dps = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}

function C.Build(f)
    f:SetBackdrop(C.BD)
    f:SetBackdropColor(0, 0, 0, 1)
    f:SetBackdropBorderColor(0, 0, 0, 1)
    f.hp = CreateFrame("StatusBar", nil, f)
    f.hp:SetMinMaxValues(0, 1)
    f.hp:SetStatusBarTexture(FLAT)
    f.loss = f.hp:CreateTexture(nil, "BACKGROUND")
    f.loss:SetTexture(FLAT)
    f.pw = CreateFrame("StatusBar", nil, f)
    f.pw:SetMinMaxValues(0, 1)
    f.pw:SetStatusBarTexture(FLAT)
    f.pwbg = f.pw:CreateTexture(nil, "BACKGROUND")
    f.pwbg:SetAllPoints()
    f.pwbg:SetTexture(FLAT)
    -- 治療預估
    f.heal = CreateFrame("StatusBar", nil, f.hp)
    f.heal:SetStatusBarTexture(FLAT)
    f.heal:SetFrameLevel(f.hp:GetFrameLevel() + 1)
    f.heal:Hide()
    -- 可驅散時血條上的漸層色
    f.hlf = CreateFrame("Frame", nil, f.hp)
    f.hlf:SetAllPoints()
    f.hlf:SetFrameLevel(f.hp:GetFrameLevel() + 2)
    f.dispelHL = f.hlf:CreateTexture(nil, "ARTWORK")
    f.dispelHL:SetTexture(FLAT)
    f.dispelHL:Hide()
    f.thresh = f.hlf:CreateTexture(nil, "OVERLAY")
    f.thresh:SetTexture(FLAT)
    f.thresh:Hide()
    -- 指示器層
    f.ov = CreateFrame("Frame", nil, f)
    f.ov:SetAllPoints()
    f.ov:SetFrameLevel(f.hp:GetFrameLevel() + 6)
    local ov = f.ov
    f.nameText = ov:CreateFontString(nil, "OVERLAY")
    f.statusBg = ov:CreateTexture(nil, "ARTWORK")
    f.statusBg:SetTexture(FLAT)
    f.statusText = ov:CreateFontString(nil, "OVERLAY")
    f.healthText = ov:CreateFontString(nil, "OVERLAY")
    f.powerText = ov:CreateFontString(nil, "OVERLAY")
    f.roleIcon = ov:CreateTexture(nil, "OVERLAY")
    f.roleIcon:SetTexture(ROLE_TEX)
    f.leaderIcon = ov:CreateTexture(nil, "OVERLAY")
    f.mlIcon = ov:CreateTexture(nil, "OVERLAY")
    f.mlIcon:SetTexture("Interface\\GroupFrame\\UI-Group-MasterLooter")
    f.combatIcon = ov:CreateTexture(nil, "OVERLAY")
    f.combatIcon:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
    f.combatIcon:SetTexCoord(0.5, 1, 0, 0.5)
    f.playerRaidIcon = ov:CreateTexture(nil, "OVERLAY")
    f.playerRaidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    f.targetRaidIcon = ov:CreateTexture(nil, "OVERLAY")
    f.targetRaidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    f.aggroBlink = ov:CreateTexture(nil, "OVERLAY")
    f.aggroBlink:SetTexture(FLAT)
    f.aggroBar = CreateFrame("StatusBar", nil, f)
    f.aggroBar:SetStatusBarTexture(FLAT)
    f.aggroBar:SetMinMaxValues(0, 1)
    f.aggroBar:SetValue(1)
    f.aggroBar:SetBackdrop(C.BD)
    f.aggroBar:SetBackdropColor(0, 0, 0, 1)
    f.aggroBar:SetBackdropBorderColor(0, 0, 0, 1)
    f.aggroBorder = CreateFrame("Frame", nil, f)
    f.aggroBorder:SetAllPoints()
    f.aggroBorder:SetFrameLevel(ov:GetFrameLevel() + 1)
    -- 就位確認放最上層
    f.top = CreateFrame("Frame", nil, f)
    f.top:SetAllPoints()
    f.top:SetFrameLevel(ov:GetFrameLevel() + 20)
    f.readyCheckIcon = f.top:CreateTexture(nil, "OVERLAY")
    f.arrow = f.top:CreateTexture(nil, "OVERLAY")
    f.arrow:SetWidth(28)
    f.arrow:SetHeight(28)
    f.arrow:SetPoint("CENTER")
    f.arrow:SetTexture("Interface\\Minimap\\MiniMap-QuestArrow")
    f.arrow:Hide()
    -- 目標框、滑鼠指向框
    f.tgt = CreateFrame("Frame", nil, f)
    f.tgt:SetFrameLevel(ov:GetFrameLevel() + 3)
    f.tgt:Hide()
    f.hover = CreateFrame("Frame", nil, f)
    f.hover:SetFrameLevel(ov:GetFrameLevel() + 3)
    f.hover:Hide()
    -- 圖示列
    f.ext, f.def, f.dbf, f.rdb, f.miss, f.disp = {}, {}, {}, {}, {}, {}
    f.custom = {}
end

-- 依目前版面＋外觀擺放（版面或設定改了才呼叫）
function C.ApplyLook(f, l)
    l = l or C.layout
    if not l then return end
    local a = C.db.appearance
    f.lay = l
    local tex = C.TexturePath(a.texture)
    f.hp:SetStatusBarTexture(tex)
    f.loss:SetTexture(tex)
    f.pw:SetStatusBarTexture(tex)
    f.pwbg:SetTexture(tex)
    f.heal:SetStatusBarTexture(tex)
    f:SetBackdropColor(0, 0, 0, a.bgAlpha)
    local vertical = l.barOrientation == "vertical"
    f.hp:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    f.heal:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    local ps = l.powerSize or 0
    f.hp:ClearAllPoints()
    f.hp:SetPoint("TOPLEFT", 1, -1)
    f.hp:SetPoint("BOTTOMRIGHT", -1, 1 + (ps > 0 and ps + 1 or 0))
    if ps > 0 then
        f.pw:ClearAllPoints()
        f.pw:SetPoint("BOTTOMLEFT", 1, 1)
        f.pw:SetPoint("BOTTOMRIGHT", -1, 1)
        f.pw:SetHeight(ps)
        f.pw:Show()
    else
        f.pw:Hide()
    end
    local fill = f.hp:GetStatusBarTexture()
    f.loss:ClearAllPoints()
    f.heal:ClearAllPoints()
    if vertical then
        f.loss:SetPoint("TOPLEFT", f.hp, "TOPLEFT")
        f.loss:SetPoint("BOTTOMRIGHT", fill, "TOPRIGHT")
        f.heal:SetPoint("LEFT")
        f.heal:SetPoint("RIGHT")
        f.heal:SetPoint("BOTTOM", fill, "TOP")
    else
        f.loss:SetPoint("TOPLEFT", fill, "TOPRIGHT")
        f.loss:SetPoint("BOTTOMRIGHT", f.hp, "BOTTOMRIGHT")
        f.heal:SetPoint("TOP")
        f.heal:SetPoint("BOTTOM")
        f.heal:SetPoint("LEFT", fill, "RIGHT")
    end
    -- 目標／滑鼠指向框
    local hs = a.highlightSize or 1
    f.tgt:ClearAllPoints()
    f.tgt:SetPoint("TOPLEFT", -hs, hs)
    f.tgt:SetPoint("BOTTOMRIGHT", hs, -hs)
    f.tgt:SetBackdrop({ edgeFile = FLAT, edgeSize = hs })
    f.tgt:SetBackdropBorderColor(unpack(a.targetColor))
    f.hover:ClearAllPoints()
    f.hover:SetAllPoints()
    f.hover:SetBackdrop({ edgeFile = FLAT, edgeSize = hs })
    f.hover:SetBackdropBorderColor(unpack(a.mouseoverColor))

    -- 內建指示器
    f.ind = {}
    for _, i in ipairs(l.indicators) do f.ind[i.key] = i end
    local I = f.ind
    local function Place(obj, i, w, h)
        obj:ClearAllPoints()
        obj:SetPoint(i.point or "CENTER", f, i.rel or i.point or "CENTER", i.x or 0, i.y or 0)
        if w then obj:SetWidth(w) obj:SetHeight(h or w) end
    end
    local n = I.nameText
    C.Font(f.nameText, n.size)
    Place(f.nameText, n)
    f.nameText:SetWidth(math.max(10, (l.width - 4) * (n.widthPct or 100) / 100))
    f.nameText:SetHeight(n.size + 2)
    local s = I.statusText
    C.Font(f.statusText, s.size)
    f.statusText:ClearAllPoints()
    f.statusText:SetPoint(s.point == "TOP" and "TOP" or "BOTTOM", f.hp, s.point == "TOP" and "TOP" or "BOTTOM", s.x or 0, s.y or 0)
    f.statusBg:ClearAllPoints()
    f.statusBg:SetPoint("LEFT", f.hp, "LEFT")
    f.statusBg:SetPoint("RIGHT", f.hp, "RIGHT")
    f.statusBg:SetPoint("TOP", f.statusText, "TOP", 0, 1)
    f.statusBg:SetPoint("BOTTOM", f.statusText, "BOTTOM", 0, -1)
    if s.point == "TOP" then
        f.statusBg:SetGradientAlpha("VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.7)
    else
        f.statusBg:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.7, 0, 0, 0, 0)
    end
    C.Font(f.healthText, I.healthText.size)
    Place(f.healthText, I.healthText)
    C.Font(f.powerText, I.powerText.size)
    Place(f.powerText, I.powerText)
    Place(f.roleIcon, I.roleIcon, I.roleIcon.size)
    Place(f.leaderIcon, I.leaderIcon, I.leaderIcon.size)
    f.mlIcon:ClearAllPoints()
    f.mlIcon:SetPoint("LEFT", f.leaderIcon, "RIGHT", 0, 0)
    f.mlIcon:SetWidth(I.leaderIcon.size)
    f.mlIcon:SetHeight(I.leaderIcon.size)
    Place(f.combatIcon, I.combatIcon, I.combatIcon.size)
    Place(f.readyCheckIcon, I.readyCheckIcon, I.readyCheckIcon.size)
    Place(f.playerRaidIcon, I.playerRaidIcon, I.playerRaidIcon.size)
    f.playerRaidIcon:SetAlpha((I.playerRaidIcon.alpha or 100) / 100)
    Place(f.targetRaidIcon, I.targetRaidIcon, I.targetRaidIcon.size)
    f.targetRaidIcon:SetAlpha((I.targetRaidIcon.alpha or 100) / 100)
    Place(f.aggroBlink, I.aggroBlink, I.aggroBlink.size)
    Place(f.aggroBar, I.aggroBar, I.aggroBar.width, I.aggroBar.height)
    local th = I.aggroBorder.thickness or 2
    f.aggroBorder:SetBackdrop({ edgeFile = FLAT, edgeSize = th })
    local t = I.healthThresholds
    f.thresh:SetVertexColor(unpack(t.color))
    -- 圖示列
    local e = I.externalCooldowns
    C.Row(f, e.num, e.point, e.rel, e.x, e.y, e.width, e.height, e.orientation, f.ext)
    e = I.defensiveCooldowns
    C.Row(f, e.num, e.point, e.rel, e.x, e.y, e.width, e.height, e.orientation, f.def)
    e = I.debuffs
    C.Row(f, e.num, e.point, e.rel, e.x, e.y, e.size, e.size, e.orientation, f.dbf)
    e = I.raidDebuffs
    C.Row(f, e.num, e.point, e.rel, e.x, e.y, e.size, e.size, e.orientation, f.rdb)
    for _, b in ipairs(f.rdb) do b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = e.border or 2 }) b.tex:SetPoint("TOPLEFT", e.border or 2, -(e.border or 2)) b.tex:SetPoint("BOTTOMRIGHT", -(e.border or 2), e.border or 2) end
    e = I.missingBuffs
    C.Row(f, 3, e.point, e.rel, e.x, e.y, e.size, e.size, e.orientation, f.miss)
    -- 可驅散：每種類型一個色塊
    e = I.dispels
    for k = 1, 4 do
        local q = f.disp[k]
        if not q then
            q = f.ov:CreateTexture(nil, "OVERLAY")
            f.disp[k] = q
        end
        q:SetWidth(e.size)
        q:SetHeight(e.size)
        q:ClearAllPoints()
        if k == 1 then
            q:SetPoint(e.point, f, e.rel or e.point, e.x, e.y)
        elseif e.orientation == "left-to-right" then
            q:SetPoint("LEFT", f.disp[k - 1], "RIGHT", 0, 0)
        else
            q:SetPoint("RIGHT", f.disp[k - 1], "LEFT", 0, 0)
        end
        q:Hide()
    end
    -- 自訂指示器
    -- 先全部停用，再只建這個版面有的（換版面後舊的自訂指示器不會殘留）
    for _, o in pairs(f.custom) do C.HideCustom(o) o.ind = nil end
    for _, i in ipairs(l.indicators) do
        if i.custom then
            local o = f.custom[i.key] or {}
            f.custom[i.key] = o
            C.BuildCustom(f, i, o)
        end
    end
end

-- 自訂指示器的物件
function C.HideCustom(o)
    if o.icons then for _, b in ipairs(o.icons) do b:Hide() end end
    if o.rect then o.rect:Hide() end
    if o.bar then o.bar:Hide() end
    if o.text then o.text:Hide() end
    if o.border then o.border:Hide() end
    o.active = nil
end
function C.BuildCustom(f, i, o)
    o.ind = i
    C.HideCustom(o)
    local t = i.type
    if t == "icons" or t == "icon" then
        o.icons = C.Row(f, t == "icon" and 1 or (i.num or 3), i.point, i.rel, i.x, i.y, i.size, i.size, i.orientation, o.icons)
    elseif t == "rect" then
        o.rect = o.rect or CreateFrame("Frame", nil, f.ov)
        o.rect:SetBackdrop(C.BD)
        o.rect:SetBackdropBorderColor(0, 0, 0, 1)
        o.rect:ClearAllPoints()
        o.rect:SetPoint(i.point, f, i.rel or i.point, i.x, i.y)
        o.rect:SetWidth(i.width)
        o.rect:SetHeight(i.height)
        o.rect.stack = o.rect.stack or o.rect:CreateFontString(nil, "OVERLAY")
        o.rect.stack:SetPoint("CENTER", 1, 0)
        C.Font(o.rect.stack, i.textSize or 10, "OUTLINE")
    elseif t == "bar" then
        o.bar = o.bar or CreateFrame("StatusBar", nil, f.ov)
        o.bar.isBar = true
        o.bar:SetStatusBarTexture(P.FLAT)
        o.bar:SetBackdrop(C.BD)
        o.bar:SetBackdropColor(0, 0, 0, 0.8)
        o.bar:SetBackdropBorderColor(0, 0, 0, 1)
        o.bar:SetMinMaxValues(0, 1)
        o.bar:ClearAllPoints()
        o.bar:SetPoint(i.point, f, i.rel or i.point, i.x, i.y)
        o.bar:SetWidth(i.width)
        o.bar:SetHeight(i.height)
    elseif t == "text" then
        o.text = o.text or f.ov:CreateFontString(nil, "OVERLAY")
        o.text.isText = true
        C.Font(o.text, i.textSize or 11, "OUTLINE")
        o.text:ClearAllPoints()
        o.text:SetPoint(i.point, f, i.rel or i.point, i.x, i.y)
    elseif t == "border" then
        o.border = o.border or CreateFrame("Frame", nil, f)
        o.border:SetFrameLevel(f.ov:GetFrameLevel() + 2)
        o.border:SetAllPoints()
        o.border:SetBackdrop({ edgeFile = P.FLAT, edgeSize = math.max(1, i.size and math.min(i.size, 6) or 2) })
    end
    -- 比對用的名稱
    o.names = C.NameSet(i.auras)
    o.ids = {}
    for _, id in ipairs(i.auras or {}) do o.ids[math.abs(tonumber(id) or 0)] = true end
end

function C.TexturePath(key)
    if key == "cell" then return C.MEDIA .. "cell_statusbar" end
    if key == "flat" then return P.FLAT end
    if key == "blizzard" then return "Interface\\TargetingFrame\\UI-StatusBar" end
    -- 巨龍風格血條：要有裝 DragonUI 才有這個材質，沒有就用遊戲內建的
    if key == "dragon" then
        if P.HasDragonUI() then return P.TEX .. "Textures\\Partyframe\\UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Status" end
        return "Interface\\TargetingFrame\\UI-StatusBar"
    end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    return (LSM and LSM:Fetch("statusbar", key, true)) or P.FLAT
end
end


------------------------------------------------------------
-- 讀取隊友資料
------------------------------------------------------------
do
local HealComm = LibStub and LibStub("LibHealComm-4.0", true)
C.HealComm = HealComm
C.readyActive = false
C.statusSince = {}   -- [GUID] = { 狀態, 開始時間 }

function C.GatherHealth(u, i)
    i.hp, i.max = UnitHealth(u), UnitHealthMax(u)
    i.connected = UnitIsConnected(u)
    i.dead = UnitIsDeadOrGhost(u)
    i.ghost = UnitIsGhost(u)
    i.afk = UnitIsAFK(u)
    if C.db.appearance.healPred and HealComm then
        local guid = UnitGUID(u)
        local all = HealComm:GetHealAmount(guid, HealComm.ALL_HEALS) or 0
        local mine = HealComm:GetHealAmount(guid, HealComm.ALL_HEALS, nil, UnitGUID("player")) or 0
        local mod = HealComm:GetHealModifier(guid) or 1
        i.inc = all * mod
    else
        i.inc = nil
    end
end
function C.GatherPower(u, i)
    i.power, i.pmax, i.ptype = UnitPower(u), UnitPowerMax(u), UnitPowerType(u)
end
function C.GatherStatic(u, i)
    local _, cls = UnitClass(u)
    i.name, i.class = UnitName(u), cls
    local tank, heal, dps = UnitGroupRolesAssigned(u)
    i.role = tank and "tank" or heal and "heal" or dps and "dps" or nil
    i.mark = GetRaidTargetIndex(u)
    i.tmark = UnitExists(u .. "target") and GetRaidTargetIndex(u .. "target") or nil
    i.threat = UnitThreatSituation(u) or 0
    i.combat = UnitAffectingCombat(u)
    i.isTarget = UnitIsUnit(u, "target")
    i.ready = C.readyActive and GetReadyCheckStatus(u) or nil
    i.leader, i.ml, i.group = nil, nil, nil
    if UnitIsPartyLeader(u) then i.leader = "leader"
    elseif UnitInRaid(u) and UnitIsRaidOfficer(u) then i.leader = "assist" end
    local method, partyML, raidML = GetLootMethod()
    if method == "master" then
        if raidML and UnitIsUnit(u, "raid" .. raidML) then i.ml = true
        elseif partyML == 0 and UnitIsUnit(u, "player") then i.ml = true
        elseif partyML and partyML > 0 and UnitIsUnit(u, "party" .. partyML) then i.ml = true end
    end
    local r = UnitInRaid(u)
    if r then i.group = select(3, GetRaidRosterInfo(r + 1)) end
end
local function ScanAuras(u, fn, list)
    local n = 0
    for k = 1, 40 do
        local name, _, icon, count, dtype, dur, exp, caster, _, _, id = fn(u, k)
        if not name then break end
        n = n + 1
        local a = list[n] or {}
        list[n] = a
        a.name, a.icon, a.count, a.type, a.dur, a.exp, a.id, a.index = name, icon, count, dtype, dur, exp, id, k
        a.mine = caster == "player" or caster == "pet" or caster == "vehicle"
    end
    for k = n + 1, #list do list[k] = nil end
end
function C.GatherAuras(u, i)
    i.buffs = i.buffs or {}
    i.debuffs = i.debuffs or {}
    ScanAuras(u, UnitBuff, i.buffs)
    ScanAuras(u, UnitDebuff, i.debuffs)
end
function C.Gather(u, i)
    i = i or {}
    if not u or not UnitExists(u) then return nil end
    C.GatherStatic(u, i)
    C.GatherHealth(u, i)
    C.GatherPower(u, i)
    C.GatherAuras(u, i)
    i.inRange = UnitIsUnit(u, "player") or (UnitInRange(u) and true or false)
    return i
end
end

------------------------------------------------------------
-- 畫出來
------------------------------------------------------------
do
local function ClassColor(i)
    local c = i.class and RAID_CLASS_COLORS[i.class]
    if c then return c.r, c.g, c.b end
    return 0.5, 0.5, 0.5
end
local function Gradient(p)
    -- 紅（0）→ 黃（0.5）→ 綠（1）
    if p < 0.5 then return 1, p * 2 * 0.7, 0 end
    return 1 - (p - 0.5) * 2 * 0.3, 0.7 + (p - 0.5) * 2 * 0.3, 0
end
local function Short(v)
    if v >= 1000000 then return format("%.1fm", v / 1000000) end
    if v >= 1000 then return format("%.1fk", v / 1000) end
    return tostring(v)
end
C.Short = Short

function C.RenderHealth(f)
    local i, l, a = f.info, f.lay, C.db.appearance
    if not i or not l then return end
    local I = f.ind
    local pct = (i.max and i.max > 0) and (i.hp / i.max) or 0
    if not i.connected or i.dead then pct = 0 end
    f.hp:SetValue(pct)
    local r, g, b = ClassColor(i)
    local br, bg, bb, lr, lg, lb
    if a.barMode == "custom" then br, bg, bb = unpack(a.barColor)
    elseif a.barMode == "class_dark" then br, bg, bb = r * 0.2, g * 0.2, b * 0.2
    elseif a.barMode == "gradient" then br, bg, bb = Gradient(pct)
    else br, bg, bb = r, g, b end
    if a.lossMode == "custom" then lr, lg, lb = unpack(a.lossColor)
    elseif a.lossMode == "class" then lr, lg, lb = r, g, b
    elseif a.lossMode == "gradient" then lr, lg, lb = Gradient(pct)
    else lr, lg, lb = r * 0.2, g * 0.2, b * 0.2 end
    if not i.connected then
        br, bg, bb, lr, lg, lb = 0.4, 0.4, 0.4, 0.25, 0.25, 0.25
    elseif i.dead and a.deathOn then
        lr, lg, lb = unpack(a.deathColor)
    end
    -- 自訂「血條變色」指示器
    if f.colorOverride then br, bg, bb = unpack(f.colorOverride) end
    f.hp:SetStatusBarColor(br, bg, bb, a.barAlpha)
    f.loss:SetVertexColor(lr, lg, lb, a.lossAlpha)
    -- 治療預估
    if a.healPred and i.inc and i.inc > 0 and i.connected and not i.dead and i.max > 0 then
        local missing = math.max(0, i.max - i.hp)
        local v = math.min(i.inc, missing) / i.max
        if v > 0 then
            local vertical = l.barOrientation == "vertical"
            if vertical then f.heal:SetHeight(f.hp:GetHeight() * v) else f.heal:SetWidth(f.hp:GetWidth() * v) end
            f.heal:SetMinMaxValues(0, 1)
            f.heal:SetValue(1)
            if a.healCustom then f.heal:SetStatusBarColor(unpack(a.healColor))
            else f.heal:SetStatusBarColor(br, bg, bb, 0.4) end
            f.heal:Show()
        else
            f.heal:Hide()
        end
    else
        f.heal:Hide()
    end
    -- 血量文字
    local ht = I.healthText
    if ht.enabled and i.connected and not i.dead and not (ht.hideFull and i.hp >= i.max) then
        local d = i.max - i.hp
        local fm, s = ht.format
        if fm == "deficit" then s = d > 0 and ("-" .. Short(d)) or ""
        elseif fm == "current" then s = Short(i.hp)
        elseif fm == "current_max" then s = Short(i.hp) .. "/" .. Short(i.max)
        elseif fm == "current_percent" then s = Short(i.hp) .. " " .. format("%d%%", pct * 100 + 0.5)
        else s = format("%d%%", pct * 100 + 0.5) end
        f.healthText:SetText(s)
        f.healthText:SetTextColor(unpack(ht.color))
        f.healthText:Show()
    else
        f.healthText:Hide()
    end
    -- 血量門檻線
    local t = I.healthThresholds
    if t.enabled then
        local v = (t.value or 35) / 100
        f.thresh:ClearAllPoints()
        if l.barOrientation == "vertical" then
            f.thresh:SetPoint("LEFT", f.hp, "BOTTOMLEFT", 0, f.hp:GetHeight() * v)
            f.thresh:SetPoint("RIGHT", f.hp, "BOTTOMRIGHT", 0, f.hp:GetHeight() * v)
            f.thresh:SetHeight(t.thickness or 1)
        else
            f.thresh:SetPoint("TOP", f.hp, "TOPLEFT", f.hp:GetWidth() * v, 0)
            f.thresh:SetPoint("BOTTOM", f.hp, "BOTTOMLEFT", f.hp:GetWidth() * v, 0)
            f.thresh:SetWidth(t.thickness or 1)
        end
        f.thresh:Show()
    else
        f.thresh:Hide()
    end
    C.RenderStatus(f)
end

-- 狀態文字：離線／死亡／靈魂／暫離（＋經過時間）
function C.RenderStatus(f)
    local i, s = f.info, f.ind.statusText
    local st, col
    if not i.connected then st, col = "離線", { 1, 0.19, 0.19 }
    elseif i.ghost then st, col = "靈魂", { 1, 0.19, 0.19 }
    elseif i.dead then st, col = "死亡", { 1, 0.19, 0.19 }
    elseif i.afk then st, col = "暫離", { 1, 0.19, 0.19 } end
    if s.enabled and st then
        local key = f.guid or i.name or ""
        local rec = C.statusSince[key]
        if not rec or rec[1] ~= st then rec = { st, GetTime() } C.statusSince[key] = rec end
        local txt = st
        if s.showTimer then
            local e = GetTime() - rec[2]
            if e >= 1 then txt = st .. " " .. (e >= 60 and format("%d:%02d", e / 60, e % 60) or format("%d", e)) end
        end
        f.statusText:SetText(txt)
        f.statusText:SetTextColor(col[1], col[2], col[3])
        f.statusText:Show()
        if s.showBg then f.statusBg:Show() else f.statusBg:Hide() end
        f.statusOn = true
    else
        if f.guid then C.statusSince[f.guid] = nil end
        f.statusText:Hide()
        f.statusBg:Hide()
        f.statusOn = nil
    end
end

function C.RenderPower(f)
    local i, a = f.info, C.db.appearance
    if not i or not f.lay then return end
    f.pw:SetValue((i.pmax and i.pmax > 0) and (i.power / i.pmax) or 0)
    local r, g, b
    if a.powerMode == "class" then r, g, b = ClassColor(i)
    elseif a.powerMode == "custom" then r, g, b = unpack(a.powerColor)
    else
        local pc = PowerBarColor[i.ptype or 0] or PowerBarColor.MANA
        r, g, b = pc.r, pc.g, pc.b
    end
    f.pw:SetStatusBarColor(r, g, b, a.barAlpha)
    f.pwbg:SetVertexColor(r * 0.2, g * 0.2, b * 0.2, a.lossAlpha)
    local pt = f.ind.powerText
    if pt.enabled and i.pmax and i.pmax > 0 and not (pt.hideFull and i.power >= i.pmax) then
        f.powerText:SetText(pt.format == "percent" and format("%d%%", i.power / i.pmax * 100 + 0.5) or Short(i.power))
        f.powerText:SetTextColor(unpack(pt.color))
        f.powerText:Show()
    else
        f.powerText:Hide()
    end
end

local READY = { ready = READY_CHECK_READY_TEXTURE, notready = READY_CHECK_NOT_READY_TEXTURE, waiting = READY_CHECK_WAITING_TEXTURE }
function C.RenderStatic(f)
    local i, a, I = f.info, C.db.appearance, f.ind
    if not i or not f.lay then return end
    -- 名字
    local n = I.nameText
    if n.enabled then
        local name = i.name or ""
        if n.showGroup and i.group then name = i.group .. " " .. name end
        f.nameText:SetText(name)
        if n.colorMode == "class" then f.nameText:SetTextColor(ClassColor(i))
        else f.nameText:SetTextColor(unpack(n.color)) end
        f.nameText:Show()
    else
        f.nameText:Hide()
    end
    -- 坦補輸出
    local ri = I.roleIcon
    if ri.enabled and i.role and C.ROLE_COORD[i.role] and not (ri.hideDamager and i.role == "dps") then
        f.roleIcon:SetTexCoord(unpack(C.ROLE_COORD[i.role]))
        f.roleIcon:Show()
    else
        f.roleIcon:Hide()
    end
    local li = I.leaderIcon
    local showLeader = li.enabled and not (li.hideInCombat and InCombatLockdown())
    if showLeader and i.leader then
        f.leaderIcon:SetTexture(i.leader == "leader" and "Interface\\GroupFrame\\UI-Group-LeaderIcon" or "Interface\\GroupFrame\\UI-Group-AssistantIcon")
        f.leaderIcon:Show()
    else
        f.leaderIcon:Hide()
    end
    if showLeader and i.ml then f.mlIcon:Show() else f.mlIcon:Hide() end
    if I.combatIcon.enabled and i.combat then f.combatIcon:Show() else f.combatIcon:Hide() end
    if I.playerRaidIcon.enabled and i.mark then SetRaidTargetIconTexture(f.playerRaidIcon, i.mark) f.playerRaidIcon:Show() else f.playerRaidIcon:Hide() end
    if I.targetRaidIcon.enabled and i.tmark then SetRaidTargetIconTexture(f.targetRaidIcon, i.tmark) f.targetRaidIcon:Show() else f.targetRaidIcon:Hide() end
    -- 就位確認：黃色勾勾／問號／紅色叉叉
    if I.readyCheckIcon.enabled and i.ready and READY[i.ready] then
        f.readyCheckIcon:SetTexture(READY[i.ready])
        if i.ready == "ready" then
            f.readyCheckIcon:SetDesaturated(true)
            f.readyCheckIcon:SetVertexColor(1, 0.85, 0)
        else
            f.readyCheckIcon:SetDesaturated(false)
            f.readyCheckIcon:SetVertexColor(1, 1, 1)
        end
        f.readyCheckIcon:Show()
    else
        f.readyCheckIcon:Hide()
    end
    -- 仇恨
    local th = i.threat or 0
    local tr, tg, tb = GetThreatStatusColor(th)
    f.aggroBlinkOn = I.aggroBlink.enabled and th >= 2
    if f.aggroBlinkOn then f.aggroBlink:SetVertexColor(tr, tg, tb) f.aggroBlink:Show() else f.aggroBlink:Hide() end
    if I.aggroBar.enabled and th >= 1 then f.aggroBar:SetStatusBarColor(tr, tg, tb) f.aggroBar:Show() else f.aggroBar:Hide() end
    if I.aggroBorder.enabled and th >= 2 then f.aggroBorder:SetBackdropBorderColor(tr, tg, tb, 1) f.aggroBorder:Show() else f.aggroBorder:Hide() end
    -- 目標框
    if a.targetHL and i.isTarget then f.tgt:Show() else f.tgt:Hide() end
end

-- 光環類：外部／自身減傷、團隊減益、可驅散、減益列、缺少增益、自訂
local function Remaining(x) return (x.exp and x.exp > 0) and (x.exp - GetTime()) or 9999 end
local function ByLeft(x, y) return Remaining(x) < Remaining(y) end
local tmp1, tmp2, tmp3 = {}, {}, {}
-- 重畫時重複使用的暫存表（打團時每秒會重畫上百次，每次新建表會產生大量垃圾，清記憶體時畫面會卡）
local EMPTY = {}
local rdShown, dTypes = {}, {}
local CD_PAIRS = { { "externalCooldowns", "ext", "extNames" }, { "defensiveCooldowns", "def", "defNames" } }

function C.RenderAuras(f)
    local i, I = f.info, f.ind
    if not i or not f.lay then return end
    local buffs, debuffs = i.buffs or EMPTY, i.debuffs or EMPTY
    -- 外部、自身減傷
    for _, pair in ipairs(CD_PAIRS) do
        local ind, row, set = I[pair[1]], f[pair[2]], C[pair[3]]
        local n = 0
        if ind.enabled then
            for _, x in ipairs(buffs) do
                if set[x.name] and n < (row.n or 0) then
                    n = n + 1
                    C.SetIcon(row[n], x.icon, x.count, x.dur, x.exp, nil, ind.showDuration, 10)
                end
            end
        end
        for k = n + 1, #row do row[k]:Hide() C.timed[row[k]] = nil end
    end
    -- 團隊減益（首領）：依優先順序
    wipe(tmp1)
    wipe(rdShown)
    local rd = I.raidDebuffs
    if rd.enabled then
        for _, x in ipairs(debuffs) do
            local v = (x.id and C.rdId[x.id]) or C.rdName[x.name]
            if v then x.rd = v tmp1[#tmp1 + 1] = x end
        end
        table.sort(tmp1, function(p, q) return p.rd.prio < q.rd.prio end)
    end
    local n = 0
    for _, x in ipairs(tmp1) do
        if n >= (f.rdb.n or 0) then break end
        n = n + 1
        rdShown[x.index] = true
        local col = x.type and C.DEBUFF_COLOR[x.type]
        C.SetIcon(f.rdb[n], x.icon, x.count, x.dur, x.exp, col, rd.showDuration, 12)
        C.SetGlow(f.rdb[n], x.rd.glow, x.rd.color)
    end
    for k = n + 1, #f.rdb do f.rdb[k]:Hide() C.timed[f.rdb[k]] = nil C.SetGlow(f.rdb[k], "none") end
    -- 可驅散
    local dp = I.dispels
    local types, first = dTypes, nil
    wipe(types)
    if dp.enabled and (P.IsEnabled("dispel") or not dp.onlyMine) then
        for _, x in ipairs(debuffs) do
            if x.type and C.DEBUFF_COLOR[x.type] and (not dp.onlyMine or C.canDispel[x.type]) and not types[x.type] then
                types[x.type] = true
                types[#types + 1] = x.type
                first = first or x.type
            end
        end
    end
    for k = 1, 4 do
        local q, ty = f.disp[k], types[k]
        if ty then
            q:SetTexture(C.MEDIA .. "Debuffs\\" .. ty)
            q:Show()
        else
            q:Hide()
        end
    end
    local hl = dp.highlight
    if first and hl and hl ~= "none" then
        local c = C.DEBUFF_COLOR[first]
        local h = f.dispelHL
        h:ClearAllPoints()
        if hl == "entire" then
            h:SetAllPoints(f.hp)
            h:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], 0.5, c[1], c[2], c[3], 0.5)
        elseif hl == "gradient" then
            h:SetAllPoints(f.hp)
            h:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 0.8)
        else -- gradient-half
            h:SetPoint("TOPLEFT", f.hp, "TOPLEFT")
            h:SetPoint("TOPRIGHT", f.hp, "TOPRIGHT")
            h:SetHeight(f.hp:GetHeight() / 2)
            h:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 0.8)
        end
        h:Show()
    else
        f.dispelHL:Hide()
    end
    -- 減益列
    local db = I.debuffs
    n = 0
    if db.enabled then
        local black = C.blackNames
        for _, x in ipairs(debuffs) do
            if n >= (f.dbf.n or 0) then break end
            local skip = black[x.name] or (db.excludeImportant and rdShown[x.index])
                or (db.onlyDispellable and not (x.type and C.canDispel[x.type]))
            if not skip then
                n = n + 1
                local col = x.type and C.DEBUFF_COLOR[x.type] or nil
                C.SetIcon(f.dbf[n], x.icon, x.count, x.dur, x.exp, col, db.showDuration, 10)
            end
        end
    end
    for k = n + 1, #f.dbf do f.dbf[k]:Hide() C.timed[f.dbf[k]] = nil end
    -- 缺少增益（自己會放的）
    n = 0
    if I.missingBuffs.enabled and i.connected and not i.dead then
        for _, m in ipairs(C.missing or {}) do
            local has = false
            for _, x in ipairs(buffs) do if m.names[x.name] then has = true break end end
            if not has and n < #f.miss then
                n = n + 1
                C.SetIcon(f.miss[n], m.icon, nil, nil, nil, nil, false, 9)
            end
        end
    end
    for k = n + 1, #f.miss do f.miss[k]:Hide() end
    -- 自訂指示器
    f.colorOverride = nil
    for _, o in pairs(f.custom) do
        local ci = o.ind
        if ci and ci.enabled and f.lay.indicators and o.names then
            C.RenderCustom(f, o, ci, ci.auraType == "debuff" and debuffs or buffs)
        else
            C.HideCustom(o)
        end
    end
end

function C.RenderCustom(f, o, ci, list)
    wipe(tmp2)
    for _, x in ipairs(list) do
        if (o.names[x.name] or (x.id and o.ids[x.id])) and
            (ci.castBy == "anyone" or (ci.castBy == "me" and x.mine) or (ci.castBy == "others" and not x.mine)) then
            tmp2[#tmp2 + 1] = x
        end
    end
    local t = ci.type
    local x = tmp2[1]
    if t == "icons" or t == "icon" then
        if not o.icons then return end
        local n = 0
        for _, y in ipairs(tmp2) do
            if n >= #o.icons or (t == "icon" and n >= 1) then break end
            n = n + 1
            C.SetIcon(o.icons[n], y.icon, ci.showStack and y.count or nil, y.dur, y.exp, nil, ci.showDuration, ci.textSize or 10)
        end
        for k = n + 1, #o.icons do o.icons[k]:Hide() C.timed[o.icons[k]] = nil end
    elseif t == "rect" then
        if x then
            o.rect:SetBackdropColor(unpack(ci.color))
            o.rect.stack:SetText((ci.showStack and x.count and x.count > 1) and x.count or "")
            o.rect:Show()
        else
            o.rect:Hide()
        end
    elseif t == "bar" then
        if x then
            o.bar:SetStatusBarColor(unpack(ci.color))
            o.bar.exp, o.bar.dur = x.exp, x.dur
            o.bar:SetValue((x.dur and x.dur > 0) and math.max(0, (x.exp - GetTime()) / x.dur) or 1)
            C.timed[o.bar] = (x.dur and x.dur > 0) and true or nil
            o.bar:Show()
        else
            o.bar:Hide()
            C.timed[o.bar] = nil
        end
    elseif t == "text" then
        if x then
            o.text:SetTextColor(unpack(ci.color))
            o.text.exp, o.text.count, o.text.show = x.exp, x.count, ci.showStack
            C.timed[o.text] = true
            C.UpdateTimed(o.text, GetTime())
            o.text:Show()
        else
            o.text:Hide()
            C.timed[o.text] = nil
        end
    elseif t == "border" then
        if x then o.border:SetBackdropBorderColor(unpack(ci.color)) o.border:Show() else o.border:Hide() end
    elseif t == "color" then
        if x then f.colorOverride = ci.color end
    end
end

-- 秒數文字（每 0.1 秒）：圖示、進度條、文字指示器
function C.FmtLeft(left)
    if left >= 60 then return format("%dm", left / 60 + 0.5) end
    local dec = C.db.appearance.decimal or 0
    if dec > 0 and left < 10 then return format("%.1f", left) end
    return format("%d", left + 0.5)
end
function C.UpdateTimed(b, now)
    if b.isBar then
        if b.exp and b.dur and b.dur > 0 then b:SetValue(math.max(0, (b.exp - now) / b.dur)) end
    elseif b.isText then
        local left = (b.exp and b.exp > 0) and (b.exp - now) or nil
        local txt = (left and left > 0) and C.FmtLeft(left) or ""
        if b.show and b.count and b.count > 1 then txt = txt .. " x" .. b.count end
        b:SetText(txt)
    else
        local left = b.exp and (b.exp - now) or nil
        if not left or left <= 0 or left >= 60 then b.dur:SetText("") return end
        b.dur:SetText(C.FmtLeft(left))
        if left < 5 then b.dur:SetTextColor(1, 0.3, 0.3) else b.dur:SetTextColor(1, 1, 1) end
    end
end
function C.RenderAll(f)
    if not f.info then return end

    C.RenderStatic(f)
    C.RenderPower(f)
    C.RenderAuras(f)
    C.RenderHealth(f)
    local a = C.db.appearance
    f:SetAlpha(f.info.inRange == false and a.outOfRangeAlpha or 1)
end
end


------------------------------------------------------------
-- 真的格子（安全群組範本建立）
------------------------------------------------------------
do
C.frames, C.byGuid = {}, {}

local function MapGuid(f, guid)
    if f.guid and C.byGuid[f.guid] then C.byGuid[f.guid][f] = nil end
    f.guid = guid
    if guid then
        C.byGuid[guid] = C.byGuid[guid] or {}
        C.byGuid[guid][f] = true
    end
end

function C.SetUnit(f, unit)
    f.unit = unit
    if not unit or not UnitExists(unit) then
        MapGuid(f, nil)
        f.info = nil
        return
    end
    MapGuid(f, UnitGUID(unit))
    f.info = C.Gather(unit, f.info or {})
    if f.lay then C.RenderAll(f) end
end

-- 對某個單位的所有格子做事
function C.ForUnit(unit, fn)
    local guid = unit and UnitGUID(unit)
    local set = guid and C.byGuid[guid]
    if not set then return end
    for f in pairs(set) do
        if f.unit and f:IsVisible() and f.info then fn(f) end
    end
end

-- 右鍵選單
C.dropdown = CreateFrame("Frame", "DUIPlusRaidDropDown", UIParent, "UIDropDownMenuTemplate")
local function RaidIndex(u)
    local n = u and u:match("^raid(%d+)$")
    if n then return tonumber(n) end
    for k = 1, GetNumRaidMembers() do if UnitIsUnit("raid" .. k, u) then return k end end
end
UIDropDownMenu_Initialize(C.dropdown, function(self)
    local u = self.unit
    if not u or not UnitExists(u) then return end
    local name = UnitName(u)
    if UnitIsUnit(u, "player") then
        UnitPopup_ShowMenu(self, "SELF", "player")
    elseif UnitIsUnit(u, "pet") then
        UnitPopup_ShowMenu(self, "PET", "pet")
    elseif GetNumRaidMembers() > 0 and RaidIndex(u) then
        UnitPopup_ShowMenu(self, "RAID_PLAYER", u, name, RaidIndex(u))
    else
        UnitPopup_ShowMenu(self, "PARTY", u, name)
    end
end, "MENU")
function C.ShowMenu(f)
    C.dropdown.unit = f.unit
    ToggleDropDownMenu(1, nil, C.dropdown, "cursor", 0, 0)
end

function DUIPlusRaid_OnLoad(self)
    C.frames[#C.frames + 1] = self
    C.Build(self)
    if C.layout then C.ApplyLook(self) end
    self.menu = C.ShowMenu
    self:SetScript("OnAttributeChanged", function(s, name, value)
        if name == "unit" then C.SetUnit(s, value) end
    end)
    self:SetScript("OnEnter", function(s)
        s.hovered = true
        if C.db.appearance.hoverHL then s.hover:Show() end
        local g = C.db.general
        if s.unit and g.tooltip and (g.tooltipCombat or not InCombatLockdown()) then
            GameTooltip_SetDefaultAnchor(GameTooltip, s)
            GameTooltip:SetUnit(s.unit)
            GameTooltip:Show()
        end
    end)
    self:SetScript("OnLeave", function(s)
        s.hovered = nil
        s.hover:Hide()
        s.arrow:Hide()
        GameTooltip:Hide()
    end)
    self:RegisterForClicks("AnyUp")
    C.Wrap(self)
    C.ApplyClicks(self)
end

------------------------------------------------------------
-- 點擊施法
------------------------------------------------------------
C.MOUSE = { Left = 1, Right = 2, Middle = 3, Button4 = 4, Button5 = 5 }
C.KEY_NAMES = { Left = "左鍵", Right = "右鍵", Middle = "中鍵", Button4 = "滑鼠 4", Button5 = "滑鼠 5",
    MOUSEWHEELUP = "滾輪上", MOUSEWHEELDOWN = "滾輪下" }
C.MOD_NAMES = { shift = "Shift", ctrl = "Ctrl", alt = "Alt" }
function C.BindText(b)
    local t = {}
    for m in (b.mod or ""):gmatch("[^%-]+") do t[#t + 1] = C.MOD_NAMES[m] or m end
    t[#t + 1] = C.KEY_NAMES[b.key] or b.key
    return table.concat(t, "＋")
end

C.clickHandler = CreateFrame("Frame", "DUIPlusRaidClickHandler", UIParent, "SecureHandlerBaseTemplate")
C.needWrap = {}
function C.Wrap(f)
    if f.wrapped then return end
    if InCombatLockdown() then C.needWrap[f] = true return end
    -- 滑鼠指著格子時，把滾輪／鍵盤按鍵暫時綁到這一格（離開就解除）
    C.clickHandler:WrapScript(f, "OnEnter", [[
        self:ClearBindings()
        local n = self:GetAttribute("dui-nbind") or 0
        for i = 1, n do
            local key = self:GetAttribute("dui-bkey" .. i)
            if key then self:SetBindingClick(true, key, self, "duib" .. i) end
        end
    ]])
    C.clickHandler:WrapScript(f, "OnLeave", [[ self:ClearBindings() ]])
    f.wrapped = true
    C.needWrap[f] = nil
end

function C.Resolve(b)
    local a = b.action
    if a == "spell" then return (b.spell and b.spell ~= "") and "spell" or nil, b.spell end
    if a == "macro" then return (b.macro and b.macro ~= "") and "macro" or nil, b.macro end
    if a == "dispel1" then
        if P.IsEnabled("dispel") and C.spellRight then return "spell", C.spellRight end
        return "menu"
    end
    if a == "dispel2" then
        if P.IsEnabled("dispel") and C.spellShift then return "spell", C.spellShift end
        return nil
    end
    if a == "none" then return nil end
    return a
end

function C.ApplyClicks(f)
    if InCombatLockdown() then C.pendingClicks = true return end
    f.duiAttr = f.duiAttr or {}
    for k in pairs(f.duiAttr) do f:SetAttribute(k, nil) end
    wipe(f.duiAttr)
    for _, k in ipairs({ "*type1", "type1", "type2", "shift-type2", "spell2", "shift-spell2" }) do f:SetAttribute(k, nil) end
    local function set(k, v)
        f:SetAttribute(k, v)
        f.duiAttr[k] = true
    end
    local nk = 0
    for _, b in ipairs(C.db.clicks) do
        local typ, val = C.Resolve(b)
        if typ then
            local num = C.MOUSE[b.key]
            local pre = (b.mod and b.mod ~= "") and (b.mod .. "-") or ""
            local suffix
            if num then
                suffix = tostring(num)
            else
                nk = nk + 1
                suffix = "-duib" .. nk
                pre = "*"
                set("dui-bkey" .. nk, ((b.mod and b.mod ~= "") and (b.mod:upper() .. "-") or "") .. b.key)
            end
            set(pre .. "type" .. suffix, typ)
            if typ == "spell" then set(pre .. "spell" .. suffix, val)
            elseif typ == "macro" then set(pre .. "macrotext" .. suffix, val) end
        end
    end
    set("dui-nbind", nk)
end

function C.ApplyClicksAll()
    for _, f in ipairs(C.frames) do C.ApplyClicks(f) end
end

------------------------------------------------------------
-- 排列（每隊一個群組範本；合併時一個；小隊／單人一個）
------------------------------------------------------------
local anchor, mover
C.headers = {}

local function NewHeader(name)
    local h = CreateFrame("Frame", name, anchor, "SecureGroupHeaderTemplate")
    h:SetAttribute("template", "DUIPlusRaidUnitTemplate")
    h:SetAttribute("templateType", "Button")
    return h
end

function C.CreateHeaders()
    if anchor then return end
    anchor = CreateFrame("Frame", "DUIPlusRaidAnchor", UIParent)
    anchor:SetWidth(10)
    anchor:SetHeight(10)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    C.anchor = anchor
    for g = 1, 8 do C.headers[g] = NewHeader("DUIPlusRaidGroup" .. g) end
    C.headers.raid = NewHeader("DUIPlusRaidHeader")
    C.headers.party = NewHeader("DUIPlusPartyHeader")
    -- 解鎖時的拖曳框（蓋住整個團隊框架）
    mover = CreateFrame("Frame", nil, UIParent)
    mover:SetFrameStrata("HIGH")
    mover:SetBackdrop(C.BD)
    mover:SetBackdropColor(1, 0.27, 0.4, 0.25)
    mover:SetBackdropBorderColor(1, 0.27, 0.4, 0.9)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover.text = mover:CreateFontString(nil, "OVERLAY")
    mover.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    mover.text:SetPoint("BOTTOM", mover, "TOP", 0, 3)
    mover:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        anchor:StartMoving()
    end)
    mover:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        local p, _, rp, x, y = anchor:GetPoint()
        if C.layout then C.layout.pos = { p, rp, x, y } end
    end)
    mover:Hide()
    C.mover = mover
end

-- 整個團隊框架的大小（拖曳框、預覽用）
local function TotalSize(l, groups, perGroup)
    local w, h = l.width, l.height
    local vertical = l.orientation ~= "horizontal"
    local cols, rows = groups, perGroup
    if l.combineGroups then
        local total = groups * perGroup
        rows = math.min(total, l.unitsPerColumn)
        cols = math.min(l.maxColumns, math.ceil(total / l.unitsPerColumn))
        if vertical then
            return cols * w + (cols - 1) * l.spacingX, rows * h + (rows - 1) * l.spacingY
        end
        return rows * w + (rows - 1) * l.spacingX, cols * h + (cols - 1) * l.spacingY
    end
    if vertical then
        return cols * w + (cols - 1) * (l.spacingX + l.groupSpacing), rows * h + (rows - 1) * l.spacingY
    end
    return rows * w + (rows - 1) * l.spacingX, cols * h + (cols - 1) * (l.spacingY + l.groupSpacing)
end
C.TotalSize = TotalSize

local function SetupHeader(h, l, filter)
    local ap = l.anchor or "TOPLEFT"
    local top = ap:find("TOP") and true or false
    local left = ap:find("LEFT") and true or false
    local vertical = l.orientation ~= "horizontal"
    h:SetAttribute("groupFilter", filter)
    if vertical then
        h:SetAttribute("point", top and "TOP" or "BOTTOM")
        h:SetAttribute("xOffset", 0)
        h:SetAttribute("yOffset", top and -l.spacingY or l.spacingY)
        h:SetAttribute("columnAnchorPoint", left and "LEFT" or "RIGHT")
        h:SetAttribute("columnSpacing", l.spacingX)
    else
        h:SetAttribute("point", left and "LEFT" or "RIGHT")
        h:SetAttribute("xOffset", left and l.spacingX or -l.spacingX)
        h:SetAttribute("yOffset", 0)
        h:SetAttribute("columnAnchorPoint", top and "TOP" or "BOTTOM")
        h:SetAttribute("columnSpacing", l.spacingY)
    end
    h:SetAttribute("initialConfigFunction", format("self:SetWidth(%d) self:SetHeight(%d)", l.width, l.height))
    h:ClearAllPoints()
end

function C.ConfigureHeaders()
    if not anchor or not C.layout then return end
    if InCombatLockdown() then C.pendingConfig = true return end
    C.pendingConfig = false
    local l = C.layout
    local a = C.db.appearance
    local ap = l.anchor or "TOPLEFT"
    local xs = ap:find("LEFT") and 1 or -1
    local ys = ap:find("TOP") and -1 or 1
    local vertical = l.orientation ~= "horizontal"
    anchor:SetScale(a.scale or 1)
    -- 位置（每個版面自己記）
    anchor:ClearAllPoints()
    local pos = l.pos
    if pos then anchor:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else anchor:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -200) end
    local hide = C.preview or not P.IsEnabled("raid")
    -- 小隊框架的「團隊中自動隱藏」先拿掉（下面要顯示時再裝回去）
    UnregisterStateDriver(C.headers.party, "visibility")
    for _, h in pairs(C.headers) do h:Hide() end
    -- 小隊／單人
    local ph = C.headers.party
    SetupHeader(ph, l, nil)
    ph:SetAttribute("groupFilter", nil)
    ph:SetAttribute("showRaid", false)
    ph:SetAttribute("showParty", true)
    ph:SetAttribute("showPlayer", l.showPlayer)
    ph:SetAttribute("showSolo", l.showSolo)
    ph:SetAttribute("sortMethod", "INDEX")
    ph:SetAttribute("unitsPerColumn", 5)
    ph:SetAttribute("maxColumns", 1)
    ph:SetPoint(ap, anchor, ap, 0, 0)
    -- 團隊
    local shown = {}
    for g = 1, 8 do if l.groupFilter[g] ~= false then shown[#shown + 1] = g end end
    if l.combineGroups then
        local h = C.headers.raid
        SetupHeader(h, l, #shown > 0 and table.concat(shown, ",") or "9")
        h:SetAttribute("showRaid", true)
        h:SetAttribute("showParty", false)
        h:SetAttribute("showPlayer", true)
        h:SetAttribute("showSolo", false)
        if l.sortBy == "class" then
            h:SetAttribute("groupBy", "CLASS")
            h:SetAttribute("groupingOrder", C.CLASS_ORDER)
            h:SetAttribute("sortMethod", "NAME")
        elseif l.sortBy == "name" then
            h:SetAttribute("groupBy", nil)
            h:SetAttribute("sortMethod", "NAME")
        else
            h:SetAttribute("groupBy", "GROUP")
            h:SetAttribute("groupingOrder", "1,2,3,4,5,6,7,8")
            h:SetAttribute("sortMethod", "INDEX")
        end
        h:SetAttribute("unitsPerColumn", l.unitsPerColumn)
        h:SetAttribute("maxColumns", l.maxColumns)
        h:SetPoint(ap, anchor, ap, 0, 0)
        if not hide then h:Show() end
    else
        for slot, g in ipairs(shown) do
            local h = C.headers[g]
            SetupHeader(h, l, tostring(g))
            h:SetAttribute("showRaid", true)
            h:SetAttribute("showParty", false)
            h:SetAttribute("showPlayer", true)
            h:SetAttribute("showSolo", false)
            h:SetAttribute("groupBy", nil)
            h:SetAttribute("sortMethod", "INDEX")
            h:SetAttribute("unitsPerColumn", 5)
            h:SetAttribute("maxColumns", 1)
            local k = slot - 1
            if vertical then
                h:SetPoint(ap, anchor, ap, xs * k * (l.width + l.spacingX + l.groupSpacing), 0)
            else
                h:SetPoint(ap, anchor, ap, 0, ys * k * (l.height + l.spacingY + l.groupSpacing))
            end
            if not hide then h:Show() end
        end
    end
    -- 小隊框架：在團隊中一定要隱藏。遊戲的規則是「團隊中但沒設顯示團隊」會改成顯示自己這一小隊，
    --   會把自己那一隊再畫一次疊在團隊框架上；用安全狀態切換，戰鬥中變成團隊也會自動隱藏
    if not hide then RegisterStateDriver(ph, "visibility", "[group:raid] hide; show") end
    -- 已經建立的格子：改大小、外觀
    for _, f in ipairs(C.frames) do
        f:SetWidth(l.width)
        f:SetHeight(l.height)
        C.ApplyLook(f, l)
        if f.info then C.RenderAll(f) end
    end
    C.UpdateMover()
    C.LayoutFakes()
end

-- 進本、換團時遊戲會臨時新建格子：新格子的大小可能還是範本預設（76×42），外觀也可能沒跟上
--   隊伍變動後 0.3 秒、脫離戰鬥時，把每一格的大小、外觀對回目前的版面（戰鬥中不能改大小：等脫離戰鬥）
local fixer = CreateFrame("Frame")
fixer:Hide()
fixer:SetScript("OnUpdate", function(self, el)
    self.t = (self.t or 0) + el
    if self.t < 0.3 then return end
    self:Hide()
    C.FixFrames()
end)
function C.QueueFix()
    fixer.t = 0
    fixer:Show()
end
function C.FixFrames()
    local l = C.layout
    if not l then return end
    for _, f in ipairs(C.frames) do
        if math.abs((f:GetWidth() or 0) - l.width) > 0.5 or math.abs((f:GetHeight() or 0) - l.height) > 0.5 then
            if InCombatLockdown() then
                C.pendingConfig = true
            else
                f:SetWidth(l.width)
                f:SetHeight(l.height)
            end
        end
        C.ApplyLook(f, l)
        if f.info then C.RenderAll(f) end
    end
end

function C.UpdateMover()
    if not mover or not C.layout then return end
    local l = C.layout
    local raid = GetNumRaidMembers() > 0 or (C.preview and (C.db.general.previewNum or 25) > 5)
    local groups = 0
    for g = 1, 8 do if l.groupFilter[g] ~= false then groups = groups + 1 end end
    if not raid then groups = 1 end
    if C.preview then groups = math.min(groups, math.ceil((C.db.general.previewNum or 25) / 5)) end
    local w, h = TotalSize(l, math.max(1, groups), 5)
    local s = C.db.appearance.scale or 1
    mover:SetScale(s)
    mover:SetWidth(w)
    mover:SetHeight(h)
    mover:ClearAllPoints()
    mover:SetPoint(l.anchor or "TOPLEFT", anchor, l.anchor or "TOPLEFT")
    mover.text:SetText("團隊框架：版面「" .. (C.layoutName or "") .. "」（拖曳移動）")
    if not M.db.locked and P.IsEnabled("raid") then mover:Show() else mover:Hide() end
end

function C.SetLocked(v)
    M.db.locked = v and true or false
    C.UpdateMover()
end

------------------------------------------------------------
-- 版面自動切換
------------------------------------------------------------
function C.GroupType()
    local inInst, it = IsInInstance()
    if it == "pvp" then return "bg" end
    if it == "arena" then return "arena" end
    local n = GetNumRaidMembers()
    if n > 0 then
        if inInst and it == "raid" then
            local diff = GetInstanceDifficulty()
            if diff == 1 or diff == 3 then return "raid10" end
            if diff == 2 or diff == 4 then return "raid25" end
        end
        if n <= 10 then return "raid10" elseif n <= 25 then return "raid25" end
        return "raid40"
    end
    if GetNumPartyMembers() > 0 then return "party" end
    return "solo"
end

function C.SetLayout(name, force)
    if not C.db.layouts[name] then name = C.db.layouts["預設"] and "預設" or next(C.db.layouts) end
    if name == C.layoutName and not force then return end
    if InCombatLockdown() then C.pendingLayout = name return end
    C.pendingLayout = nil
    C.layoutName = name
    C.layout = C.db.layouts[name]
    C.RebuildBlacklist()
    C.ConfigureHeaders()
    if C.OnLayoutChanged then C.OnLayoutChanged() end
end

function C.CheckLayout()
    if not C.db then return end
    C.SetLayout(C.db.auto[C.GroupType()] or "預設")
end

function C.RebuildBlacklist()
    local ids = {}
    for _, id in ipairs(C.DEBUFF_BLACKLIST) do ids[#ids + 1] = id end
    local d = C.layout and C.layout.indicators
    for _, i in ipairs(d or {}) do
        if i.key == "debuffs" and i.blacklist then
            for _, id in ipairs(i.blacklist) do ids[#ids + 1] = id end
        end
    end
    C.blackNames = C.NameSet(ids)
end

-- 改了設定：重新套用（不切換版面）
function C.Refresh()
    C.RebuildBlacklist()
    C.ConfigureHeaders()
end

------------------------------------------------------------
-- 預覽（假的隊友，照目前版面排）
------------------------------------------------------------
C.fakes = {}
local FAKE_CLASSES = { "WARRIOR", "PALADIN", "PRIEST", "DRUID", "SHAMAN", "MAGE", "WARLOCK", "HUNTER", "ROGUE", "DEATHKNIGHT" }
local FAKE_NAMES = { "坦克甲", "坦克乙", "奶媽一", "奶媽二", "奶媽三", "奶媽四", "法師", "術士", "獵人", "盜賊",
    "死騎", "薩滿", "德魯伊", "牧師", "戰士", "聖騎", "火法", "冰法", "暗牧", "鳥德", "增強", "惡魔術", "射擊獵", "戰鬥賊", "冰霜死騎" }
local function Aura(id, dur, left, count, dtype, mine)
    local name, _, icon = GetSpellInfo(id)
    if not name then return nil end
    return { name = name, icon = icon, count = count or 0, type = dtype, dur = dur, exp = dur and (GetTime() + left) or 0,
        id = id, index = id, mine = mine }
end
local function FakeInfo(n)
    local cls = FAKE_CLASSES[(n - 1) % #FAKE_CLASSES + 1]
    local max = 20000 + (n * 731) % 15000
    local hp = math.floor(max * (0.25 + ((n * 37) % 75) / 100))
    local i = {
        name = FAKE_NAMES[(n - 1) % #FAKE_NAMES + 1] .. (n > #FAKE_NAMES and n or ""), class = cls,
        hp = math.min(hp, max), max = max, connected = (n ~= 13), dead = (n == 7), ghost = false, afk = (n == 19),
        power = (n * 911) % 10000, pmax = 10000,
        ptype = (cls == "WARRIOR") and 1 or (cls == "ROGUE") and 3 or (cls == "DEATHKNIGHT") and 6 or 0,
        role = (n <= 2) and "tank" or (n <= 6) and "heal" or "dps",
        mark = (n == 1) and 8 or (n == 2) and 7 or nil, tmark = (n == 1) and 8 or nil,
        leader = (n == 3) and "leader" or (n == 4) and "assist" or nil, ml = (n == 3),
        threat = (n == 1) and 3 or (n == 2) and 1 or 0, combat = (n <= 6),
        isTarget = (n == 5), group = math.ceil(n / 5),
        ready = (n % 5 == 0) and "ready" or (n == 9) and "notready" or (n == 14) and "waiting" or nil,
        inRange = (n ~= 20 and n ~= 24),
        inc = (n % 3 == 0) and math.floor(max * 0.15) or nil,
        buffs = {}, debuffs = {},
    }
    local b, d = i.buffs, i.debuffs
    if n == 1 then b[#b + 1] = Aura(33206, 8, 6) b[#b + 1] = Aura(871, 12, 9) end
    if n == 2 then b[#b + 1] = Aura(47788, 10, 4) b[#b + 1] = Aura(48792, 12, 10) end
    if n == 8 then b[#b + 1] = Aura(45438, 10, 7) end
    local _, me = UnitClass("player")
    for k, id in ipairs(C.MYBUFFS[me] or {}) do
        if (n + k) % 3 == 0 then b[#b + 1] = Aura(id, 15, 3 + (n * k) % 12, (k == 1 and n % 4 == 0) and 2 or 0, nil, true) end
    end
    if n == 4 or n == 11 or n == 22 then d[#d + 1] = Aura(48125, 18, 9, 0, ({ "Magic", "Curse", "Poison", "Disease" })[(n % 4) + 1]) end
    if n == 8 or n == 17 then d[#d + 1] = Aura(69065, 30, 20, 0) end           -- 穿刺（瑪洛加爾）
    if n == 12 then d[#d + 1] = Aura(71224, 20, 12, 0, "Disease") end           -- 變異感染
    if n % 6 == 0 then d[#d + 1] = Aura(6788, 15, 10) end                      -- 虛弱靈魂（黑名單）
    if n == 10 or n == 16 then d[#d + 1] = Aura(47437, 30, 21, 3) d[#d + 1] = Aura(49800, 12, 4) end
    return i
end

function C.LayoutFakes()
    if not anchor then return end
    if not C.preview or not C.layout then
        for _, f in ipairs(C.fakes) do f:Hide() end
        return
    end
    local l = C.layout
    local num = C.db.general.previewNum or 25
    local ap = l.anchor or "TOPLEFT"
    local xs = ap:find("LEFT") and 1 or -1
    local ys = ap:find("TOP") and -1 or 1
    local vertical = l.orientation ~= "horizontal"
    local shown = {}
    for g = 1, 8 do if l.groupFilter[g] ~= false then shown[#shown + 1] = g end end
    if num <= 5 then shown = { 1 } end
    local idx = 0
    for n = 1, num do
        local g = math.ceil(n / 5)
        local slot
        for s, sg in ipairs(shown) do if sg == g then slot = s end end
        if slot or l.combineGroups then
            idx = idx + 1
            local f = C.fakes[idx]
            if not f then
                f = CreateFrame("Frame", nil, anchor)
                f.fake = true
                C.Build(f)
                f:EnableMouse(true)
                f:SetScript("OnEnter", function(s) if C.db.appearance.hoverHL then s.hover:Show() end end)
                f:SetScript("OnLeave", function(s) s.hover:Hide() end)
                C.fakes[idx] = f
            end
            f:SetWidth(l.width)
            f:SetHeight(l.height)
            C.ApplyLook(f, l)
            local col, row
            if l.combineGroups then
                col, row = math.floor((idx - 1) / l.unitsPerColumn), (idx - 1) % l.unitsPerColumn
            else
                col, row = slot - 1, (n - 1) % 5
            end
            local gap = l.combineGroups and 0 or l.groupSpacing
            f:ClearAllPoints()
            if vertical then
                f:SetPoint(ap, anchor, ap, xs * col * (l.width + l.spacingX + gap), ys * row * (l.height + l.spacingY))
            else
                f:SetPoint(ap, anchor, ap, xs * row * (l.width + l.spacingX), ys * col * (l.height + l.spacingY + gap))
            end
            f.info = FakeInfo(n)
            f.guid = "fake" .. n
            C.RenderAll(f)
            f:Show()
        end
    end
    for k = idx + 1, #C.fakes do C.fakes[k]:Hide() end
end

function C.SetPreview(v)
    C.preview = v and true or false
    if InCombatLockdown() then C.pendingConfig = true end
    C.ConfigureHeaders()
    if not C.preview then C.LayoutFakes() end
end
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
do
local ev = CreateFrame("Frame")
C.ev = ev
local HP = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_CONNECTION = true, UNIT_FLAGS = true }
local PW = { UNIT_MANA = true, UNIT_RAGE = true, UNIT_ENERGY = true, UNIT_RUNIC_POWER = true, UNIT_MAXMANA = true,
    UNIT_MAXRAGE = true, UNIT_MAXENERGY = true, UNIT_MAXRUNIC_POWER = true, UNIT_DISPLAYPOWER = true }
local function All(fn)
    for _, f in ipairs(C.frames) do if f.unit and f:IsVisible() and f.info then fn(f) end end
end
local function Static(f) C.GatherStatic(f.unit, f.info) C.RenderStatic(f) end
local function Full(f) C.SetUnit(f, f.unit) end

ev:SetScript("OnEvent", function(self, event, unit)
    if HP[event] then
        C.ForUnit(unit, function(f)
            C.GatherHealth(f.unit, f.info)
            if event == "UNIT_FLAGS" then f.info.combat = UnitAffectingCombat(f.unit) C.RenderStatic(f) end
            C.RenderHealth(f)
        end)
    elseif PW[event] then
        C.ForUnit(unit, function(f) C.GatherPower(f.unit, f.info) C.RenderPower(f) end)
    elseif event == "UNIT_AURA" then
        C.ForUnit(unit, function(f) C.GatherAuras(f.unit, f.info) C.RenderAuras(f) C.RenderHealth(f) end)
    elseif event == "UNIT_NAME_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_TARGET" then
        C.ForUnit(unit, Static)
    elseif event == "PLAYER_REGEN_ENABLED" then
        for f in pairs(C.needWrap) do C.Wrap(f) end
        if C.pendingLayout then C.SetLayout(C.pendingLayout) end
        if C.pendingConfig then C.ConfigureHeaders() end
        if C.pendingClicks then C.pendingClicks = false C.ApplyClicksAll() end
        C.FixFrames()
        All(Static)
    elseif event == "PLAYER_REGEN_DISABLED" then
        All(Static)
    elseif event == "SPELLS_CHANGED" then
        C.BuildSpells()
        C.ApplyClicksAll()
    elseif event == "READY_CHECK" then
        C.readyActive = true
        All(Static)
    elseif event == "READY_CHECK_CONFIRM" then
        All(Static)
    elseif event == "READY_CHECK_FINISHED" then
        All(Static)
        C.readyHide = GetTime() + 6
    elseif event == "RAID_ROSTER_UPDATE" or event == "PARTY_MEMBERS_CHANGED" or event == "PLAYER_ENTERING_WORLD"
        or event == "ZONE_CHANGED_NEW_AREA" then
        C.CheckLayout()
        C.UpdateMover()
        All(Full)
        C.QueueFix()
    else
        All(Static)
    end
end)

-- 每 0.1 秒：秒數、發光、仇恨閃爍；每 0.2 秒：距離、方向箭頭；每 1 秒：狀態計時
local acc, acc2, acc3 = 0, 0, 0
local function Facing(px, py, tx, ty)
    local dx, dy = (tx - px) * 1.5, ty - py
    return math.atan2(-dx, -dy) - (GetPlayerFacing() or 0)
end
local function RotateTex(tex, angle)
    local c, s = math.cos(angle), math.sin(angle)
    tex:SetTexCoord(0.5 + (-c + s) * 0.5, 0.5 + (-s - c) * 0.5, 0.5 + (-c - s) * 0.5, 0.5 + (-s + c) * 0.5,
        0.5 + (c + s) * 0.5, 0.5 + (s - c) * 0.5, 0.5 + (c - s) * 0.5, 0.5 + (s + c) * 0.5)
end
ev:SetScript("OnUpdate", function(self, el)
    acc, acc2, acc3 = acc + el, acc2 + el, acc3 + el
    if acc < 0.1 then return end
    acc = 0
    local now = GetTime()
    for b in pairs(C.timed) do
        if b:IsVisible() then C.UpdateTimed(b, now) elseif not b:IsShown() then C.timed[b] = nil end
    end
    local pulse = 0.55 + 0.45 * math.sin(now * 6)
    for b in pairs(C.glows) do
        if b.glow and b.glow:IsShown() then b.glow:SetAlpha(pulse) else C.glows[b] = nil end
    end
    local blink = (math.floor(now * 4) % 2 == 0) and 1 or 0.2
    for _, f in ipairs(C.frames) do if f.aggroBlinkOn then f.aggroBlink:SetAlpha(blink) end end
    for _, f in ipairs(C.fakes) do if f.aggroBlinkOn and f:IsShown() then f.aggroBlink:SetAlpha(blink) end end
    if C.readyHide and now > C.readyHide then
        C.readyHide = nil
        C.readyActive = false
        All(Static)
    end
    if acc2 >= 0.2 then
        acc2 = 0
        local px, py
        local oor = C.db.appearance.outOfRangeAlpha
        for _, f in ipairs(C.frames) do
            if f.unit and f.info and f:IsVisible() then
                local inRange = UnitIsUnit(f.unit, "player") or (UnitInRange(f.unit) and true or false)
                f.info.inRange = inRange
                f:SetAlpha(inRange and 1 or oor)
                if C.db.general.gps and f.hovered and not inRange then
                    if not px then
                        SetMapToCurrentZone()
                        px, py = GetPlayerMapPosition("player")
                    end
                    local tx, ty = GetPlayerMapPosition(f.unit)
                    if px and px > 0 and tx and tx > 0 then
                        RotateTex(f.arrow, Facing(px, py, tx, ty))
                        f.arrow:Show()
                    else
                        f.arrow:Hide()
                    end
                else
                    f.arrow:Hide()
                end
            end
        end
    end
    if acc3 >= 1 then
        acc3 = 0
        for _, f in ipairs(C.frames) do if f.statusOn and f:IsVisible() then C.RenderStatus(f) end end
    end
end)

C.EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_AURA", "UNIT_MANA", "UNIT_RAGE",
    "UNIT_ENERGY", "UNIT_RUNIC_POWER", "UNIT_MAXMANA", "UNIT_MAXRAGE", "UNIT_MAXENERGY", "UNIT_MAXRUNIC_POWER",
    "UNIT_DISPLAYPOWER", "UNIT_NAME_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_TARGET", "RAID_ROSTER_UPDATE",
    "PARTY_MEMBERS_CHANGED", "RAID_TARGET_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED",
    "PLAYER_ROLES_ASSIGNED", "PLAYER_TARGET_CHANGED", "PARTY_LEADER_CHANGED", "PARTY_LOOT_METHOD_CHANGED",
    "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }
end

------------------------------------------------------------
-- 模組開關
------------------------------------------------------------
function M:Init()
    C.InitDB()
end

function M:Enable()
    if not C.db then C.InitDB() end
    C.BuildSpells()
    C.BuildRD()
    C.CreateHeaders()
    local HealComm = C.HealComm
    if HealComm and not self.hcRegistered then
        self.hcRegistered = true
        local function OnHeal(event, casterGUID, spellID, healType, endTime, ...)
            for n = 1, select("#", ...) do
                local set = C.byGuid[select(n, ...)]
                if set then
                    for f in pairs(set) do
                        if f.unit and f.info and f:IsVisible() then C.GatherHealth(f.unit, f.info) C.RenderHealth(f) end
                    end
                end
            end
        end
        HealComm.RegisterCallback(M, "HealComm_HealStarted", OnHeal)
        HealComm.RegisterCallback(M, "HealComm_HealUpdated", OnHeal)
        HealComm.RegisterCallback(M, "HealComm_HealDelayed", OnHeal)
        HealComm.RegisterCallback(M, "HealComm_HealStopped", OnHeal)
        HealComm.RegisterCallback(M, "HealComm_ModifierChanged", function(event, guid) OnHeal(event, nil, nil, nil, nil, guid) end)
    end
    for _, e in ipairs(C.EVENTS) do pcall(C.ev.RegisterEvent, C.ev, e) end
    C.ev:Show()
    C.layoutName = nil
    C.SetLayout(C.db.auto[C.GroupType()] or "預設", true)
    if not self.mm then
        self.mm = P.MinimapButton("raid", "Interface\\Icons\\Spell_Holy_PrayerOfHealing", "團隊框架",
            { "左鍵：團隊框架設定（版面配置、外觀、指示器、團隊減益、點擊施法）", "Shift＋左鍵：預覽開關" }, function()
                if IsShiftKeyDown() then C.SetPreview(not C.preview) else M:ToggleConfig() end
            end, 105)
    end
end

function M:Disable()
    C.ev:UnregisterAllEvents()
    C.ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    C.preview = false
    C.LayoutFakes()
    if not InCombatLockdown() then
        UnregisterStateDriver(C.headers.party, "visibility")
        for _, h in pairs(C.headers) do h:Hide() end
    else
        C.pendingConfig = true
    end
    if C.mover then C.mover:Hide() end
end

function M:OpenButton() self:ToggleConfig() end
function M:RefreshAll() C.Refresh() end

function D:Enable()
    C.BuildSpells()
    if C.db then C.ApplyClicksAll() C.Refresh() end
    if not self.mm then
        self.mm = P.MinimapButton("dispel", "Interface\\Icons\\Spell_Holy_DispelMagic", "一鍵驅散",
            { "團隊框架上：可驅散的減益會亮色", "右鍵＝主要驅散　Shift＋右鍵＝第二種驅散（可在團隊框架「點擊施法」改）", "左鍵：顯示目前的驅散設定" },
            function() D:OpenButton() end, 135)
    end
end
function D:Disable()
    if C.db then C.ApplyClicksAll() C.Refresh() end
end
function D:OpenButton()
    C.BuildSpells()
    P.Print("右鍵驅散：" .. (C.spellRight or "無") .. "　Shift＋右鍵：" .. (C.spellShift or "無"))
end

SLASH_DUIPLUSRAID1 = "/duiraid"
SlashCmdList.DUIPLUSRAID = function(msg)
    msg = (msg or ""):lower()
    if msg:find("test") or msg:find("preview") then C.SetPreview(not C.preview)
    elseif msg:find("unlock") or msg:find("lock") then C.SetLocked(not M.db.locked)
    else M:ToggleConfig() end
end


------------------------------------------------------------
-- 設定介面元件（Cell 風格：深灰底、黑框、職業色強調）
------------------------------------------------------------
local W = {}
C.W = W
-- 設定介面的錯誤：印在聊天框（遊戲預設不顯示 Lua 錯誤，不印出來就不知道哪裡壞）
local reported = {}
function C.ReportError(err)
    err = tostring(err)
    if reported[err] then return end
    reported[err] = true
    P.Print("|cffff4040團隊框架錯誤|r：" .. err)
end
-- 呼叫設定的寫入函式：出錯也不影響介面更新
function C.SafeSet(set, ...)
    local ok, err = pcall(set, ...)
    if not ok then C.ReportError(err) end
end
do
local FLAT = P.FLAT
local BD = C.BD
local function Accent()
    local _, cls = UnitClass("player")
    local c = RAID_CLASS_COLORS[cls] or { r = 1, g = 0.27, b = 0.4 }
    return c.r, c.g, c.b
end
W.Accent = Accent
W.BG = { 0.1, 0.1, 0.1, 0.95 }
W.WIDGET = { 0.115, 0.115, 0.115, 0.9 }

function W.Skin(f, bg, border)
    f:SetBackdrop(BD)
    f:SetBackdropColor(unpack(bg or W.WIDGET))
    f:SetBackdropBorderColor(unpack(border or { 0, 0, 0, 1 }))
end

function W.Text(parent, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size or 12, "")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetJustifyH("LEFT")
    return fs
end

-- 區塊標題（職業色文字＋底線）
function W.Title(parent, text, w)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(20)
    f:SetWidth(w or 300)
    f.text = W.Text(f, 13, Accent())
    f.text:SetPoint("BOTTOMLEFT", 0, 4)
    f.text:SetText(text)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetTexture(FLAT)
    local r, g, b = Accent()
    line:SetVertexColor(r, g, b, 0.6)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    return f
end

function W.Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w or 100)
    b:SetHeight(h or 20)
    W.Skin(b)
    b.text = W.Text(b, 12)
    b.text:SetPoint("CENTER")
    b.text:SetJustifyH("CENTER")
    b.text:SetText(text or "")
    b:SetScript("OnEnter", function(self)
        local r, g, bb = Accent()
        self:SetBackdropColor(r, g, bb, 0.6)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        if self.active then local r, g, bb = Accent() self:SetBackdropColor(r, g, bb, 0.9)
        else self:SetBackdropColor(unpack(W.WIDGET)) end
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", onClick)
    function b:SetActive(v)
        self.active = v
        if v then local r, g, bb = Accent() self:SetBackdropColor(r, g, bb, 0.9) else self:SetBackdropColor(unpack(W.WIDGET)) end
    end
    function b:SetEnabledState(v)
        if v then self:Enable() self.text:SetTextColor(1, 1, 1) else self:Disable() self.text:SetTextColor(0.4, 0.4, 0.4) end
    end
    return b
end

function W.Check(parent, text, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetWidth(14)
    b.box:SetHeight(14)
    b.box:SetPoint("LEFT", 1, 0)
    W.Skin(b.box)
    b.mark = b.box:CreateTexture(nil, "OVERLAY")
    b.mark:SetTexture(FLAT)
    b.mark:SetPoint("TOPLEFT", 2, -2)
    b.mark:SetPoint("BOTTOMRIGHT", -2, 2)
    b.text = W.Text(b, 12)
    b.text:SetPoint("LEFT", b.box, "RIGHT", 5, 0)
    b.text:SetText(text)
    b:SetWidth(b.text:GetStringWidth() + 24)
    function b:Refresh()
        local r, g, bb = Accent()
        self.mark:SetVertexColor(r, g, bb, 0.8)
        if get() then self.mark:Show() else self.mark:Hide() end
    end
    b:SetScript("OnClick", function(self)
        local v = not get()
        C.SafeSet(set, v)
        self:Refresh()
    end)
    b:SetScript("OnEnter", function(self)
        local r, g, bb = Accent()
        self.box:SetBackdropBorderColor(r, g, bb, 1)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self) self.box:SetBackdropBorderColor(0, 0, 0, 1) GameTooltip:Hide() end)
    b:Refresh()
    return b
end

local sliderN = 0
function W.Slider(parent, label, minV, maxV, step, get, set, w)
    sliderN = sliderN + 1
    local h = CreateFrame("Frame", nil, parent)
    h:SetWidth(w or 140)
    h:SetHeight(34)
    h.label = W.Text(h, 11, 0.9, 0.9, 0.9)
    h.label:SetPoint("TOPLEFT", 0, 0)
    h.value = W.Text(h, 11, Accent())
    h.value:SetPoint("TOPRIGHT", 0, 0)
    h.value:SetJustifyH("RIGHT")
    local s = CreateFrame("Slider", "DUIPlusCellSlider" .. sliderN, h)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(10)
    s:SetPoint("TOPLEFT", 0, -16)
    s:SetPoint("TOPRIGHT", 0, -16)
    W.Skin(s)
    s:SetThumbTexture(FLAT)
    local th = s:GetThumbTexture()
    th:SetVertexColor(Accent())
    th:SetWidth(8)
    th:SetHeight(10)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    s:EnableMouseWheel(true)
    local function Show(v)
        h.label:SetText(label)
        if step < 1 then h.value:SetText(format("%.2f", v)) else h.value:SetText(format("%d", v)) end
        if h.edit and not h.edit:HasFocus() then h.edit:SetText(format("%d", v)) end
    end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        if v < minV then v = minV elseif v > maxV then v = maxV end
        Show(v)
        if not self.syncing and v ~= self.last then self.last = v C.SafeSet(set, v) end
    end)
    s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
    function h:Refresh()
        s.syncing = true
        local v = get() or minV
        s.last = v
        s:SetValue(v)
        Show(v)
        s.syncing = false
    end
    h.slider = s
    h:Refresh()
    return h
end

-- 偏移：滑桿＋可以直接打數字＋「－／＋」一次 1 點微調
function W.Offset(parent, label, minV, maxV, get, set, w)
    local h = W.Slider(parent, label, minV, maxV, 1, get, set, w)
    h.value:Hide()
    local function Put(v)
        v = math.max(minV, math.min(maxV, math.floor((tonumber(v) or 0) + 0.5)))
        set(v)
        h:Refresh()
    end
    local e = W.Edit(h, 42, 16, function(txt) Put(txt) end)
    e:SetPoint("TOPRIGHT", -18, 3)
    e:SetJustifyH("CENTER")
    e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(0, 0, 0, 1) Put(self:GetText()) end)
    h.edit = e
    local plus = W.Button(h, "+", 16, 16, function() Put((get() or 0) + 1) end)
    plus:SetPoint("LEFT", e, "RIGHT", 2, 0)
    local minus = W.Button(h, "-", 16, 16, function() Put((get() or 0) - 1) end)
    minus:SetPoint("RIGHT", e, "LEFT", -2, 0)
    h:Refresh()
    return h
end

-- 下拉選單（共用一個彈出清單）
local popup
local function Popup()
    if popup then return popup end
    popup = CreateFrame("Frame", "DUIPlusCellPopup", UIParent)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    W.Skin(popup, { 0.1, 0.1, 0.1, 0.98 })
    popup:EnableMouse(true)
    popup:EnableMouseWheel(true)
    popup.rows = {}
    popup:Hide()
    popup:SetScript("OnMouseWheel", function(self, d)
        self.offset = math.max(0, math.min((self.offset or 0) - d * 3, math.max(0, #self.items - self.visible)))
        self:Draw()
    end)
    function popup:Draw()
        for k = 1, self.visible do
            local r = self.rows[k]
            local it = self.items[k + (self.offset or 0)]
            if it then
                r.text:SetText(it[2])
                r.value = it[1]
                if it[3] then r.icon:SetTexture(it[3]) r.icon:Show() r.text:SetPoint("LEFT", 22, 0) else r.icon:Hide() r.text:SetPoint("LEFT", 5, 0) end
                if it[1] == self.cur then r.text:SetTextColor(Accent()) else r.text:SetTextColor(1, 1, 1) end
                r:Show()
            else
                r:Hide()
            end
        end
    end
    -- 點到其他地方就關：清單後面鋪一層全螢幕的透明按鈕（點到它＝點在清單外面）
    local blocker = CreateFrame("Button", nil, UIParent)
    blocker:SetAllPoints(UIParent)
    blocker:SetFrameStrata("FULLSCREEN")
    blocker:EnableMouse(true)
    blocker:RegisterForClicks("AnyUp")
    blocker:SetScript("OnClick", function() popup:Hide() end)
    blocker:Hide()
    popup.blocker = blocker
    popup:SetScript("OnShow", function(self) self.blocker:Show() end)
    popup:SetScript("OnHide", function(self) self.blocker:Hide() end)
    return popup
end
function W.OpenPopup(owner, items, cur, onPick, width)
    local p = Popup()
    if p:IsShown() and p.owner == owner then p:Hide() return end
    p.owner, p.items, p.cur, p.onPick = owner, items, cur, onPick
    p.visible = math.min(#items, 14)
    p.offset = 0
    for k, it in ipairs(items) do if it[1] == cur and k > p.visible then p.offset = math.min(k - 1, #items - p.visible) end end
    p:SetWidth(width or owner:GetWidth())
    p:SetHeight(p.visible * 18 + 4)
    for k = 1, p.visible do
        local r = p.rows[k]
        if not r then
            r = CreateFrame("Button", nil, p)
            r:SetHeight(18)
            r.hl = r:CreateTexture(nil, "BACKGROUND")
            r.hl:SetAllPoints()
            r.hl:SetTexture(FLAT)
            r.hl:Hide()
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetWidth(14)
            r.icon:SetHeight(14)
            r.icon:SetPoint("LEFT", 4, 0)
            r.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
            r.text = W.Text(r, 12)
            r.text:SetPoint("LEFT", 5, 0)
            r.text:SetPoint("RIGHT", -4, 0)
            r:SetScript("OnEnter", function(self) local a, b, c = Accent() self.hl:SetVertexColor(a, b, c, 0.5) self.hl:Show() end)
            r:SetScript("OnLeave", function(self) self.hl:Hide() end)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r:SetScript("OnClick", function(self)
                local pick, v = p.onPick, self.value
                p:Hide()
                if pick then pick(v) end
            end)
            p.rows[k] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 2, -2 - (k - 1) * 18)
        r:SetPoint("TOPRIGHT", -2, -2 - (k - 1) * 18)
    end
    for k = p.visible + 1, #p.rows do p.rows[k]:Hide() end
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -1)
    -- 選項一定要比清單底板高一層，不然點到的是底板（3.3.5 改父框層級不會帶動子框）
    local lv = p:GetFrameLevel()
    for k = 1, #p.rows do p.rows[k]:SetFrameLevel(lv + 2) end
    p:Draw()
    p:Show()
end

function W.Dropdown(parent, label, w, items, get, set)
    local h = CreateFrame("Frame", nil, parent)
    h:SetWidth(w or 140)
    h:SetHeight(label and 36 or 20)
    if label then
        h.label = W.Text(h, 11, 0.9, 0.9, 0.9)
        h.label:SetPoint("TOPLEFT", 0, 0)
        h.label:SetText(label)
    end
    local b = CreateFrame("Button", nil, h)
    b:SetHeight(20)
    b:SetPoint("BOTTOMLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", 0, 0)
    W.Skin(b)
    b.text = W.Text(b, 12)
    b.text:SetPoint("LEFT", 5, 0)
    b.text:SetPoint("RIGHT", -16, 0)
    b.arrow = W.Text(b, 10, Accent())
    b.arrow:SetPoint("RIGHT", -5, 0)
    b.arrow:SetText("▼")
    local function List() return type(items) == "function" and items() or items end
    b:SetScript("OnClick", function(self)
        W.OpenPopup(self, List(), get(), function(v) C.SafeSet(set, v) h:Refresh() end, math.max(self:GetWidth(), 120))
    end)
    b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(Accent()) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0, 0, 0, 1) end)
    function h:Refresh()
        local cur, txt = get(), nil
        for _, it in ipairs(List()) do if it[1] == cur then txt = it[2] end end
        b.text:SetText(txt or (cur and tostring(cur)) or "")
    end
    h.button = b
    h:Refresh()
    return h
end

function W.Edit(parent, w, h, onCommit, multi)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetWidth(w or 120)
    e:SetHeight(h or 20)
    W.Skin(e)
    e:SetFontObject(ChatFontNormal)
    e:SetTextInsets(5, 5, 2, 2)
    e:SetAutoFocus(false)
    if multi then e:SetMultiLine(true) end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self)
        if multi and not IsControlKeyDown() then self:Insert("\n") return end
        self:ClearFocus()
        if onCommit then onCommit(self:GetText()) end
    end)
    e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(Accent()) end)
    e:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(0, 0, 0, 1)
        if multi and onCommit then onCommit(self:GetText()) end
    end)
    return e
end

-- 顏色（點一下開調色盤）
function W.Color(parent, label, get, set, hasAlpha)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    b.sw = CreateFrame("Frame", nil, b)
    b.sw:SetWidth(16)
    b.sw:SetHeight(16)
    b.sw:SetPoint("LEFT", 0, 0)
    W.Skin(b.sw)
    b.text = W.Text(b, 12)
    b.text:SetPoint("LEFT", b.sw, "RIGHT", 5, 0)
    b.text:SetText(label)
    b:SetWidth(b.text:GetStringWidth() + 26)
    function b:Refresh()
        local c = get()
        self.sw:SetBackdropColor(c[1], c[2], c[3], c[4] or 1)
    end
    b:SetScript("OnClick", function(self)
        local c = get()
        local old = { c[1], c[2], c[3], c[4] }
        local function Apply()
            local r, g, bb = ColorPickerFrame:GetColorRGB()
            local a = hasAlpha and (1 - OpacitySliderFrame:GetValue()) or nil
            set({ r, g, bb, a or c[4] })
            self:Refresh()
        end
        ColorPickerFrame.func = Apply
        ColorPickerFrame.opacityFunc = Apply
        ColorPickerFrame.cancelFunc = function() set(old) self:Refresh() end
        ColorPickerFrame.hasOpacity = hasAlpha and true or false
        ColorPickerFrame.opacity = hasAlpha and (1 - (c[4] or 1)) or 0
        ColorPickerFrame.previousValues = old
        ColorPickerFrame:SetColorRGB(c[1], c[2], c[3])
        ColorPickerFrame:Hide()
        ShowUIPanel(ColorPickerFrame)
        ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    end)
    b:Refresh()
    return b
end

-- 可捲動的清單：items = { { text=, icon=, color=, checked=, data= } }
function W.List(parent, w, h, rowH)
    rowH = rowH or 20
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(w)
    f:SetHeight(h)
    W.Skin(f, { 0.08, 0.08, 0.08, 0.9 })
    f:EnableMouseWheel(true)
    f.rows, f.items, f.offset = {}, {}, 0
    f.visible = math.floor((h - 4) / rowH)
    f.bar = f:CreateTexture(nil, "OVERLAY")
    f.bar:SetTexture(FLAT)
    f.bar:SetWidth(3)
    f:SetScript("OnMouseWheel", function(self, d)
        self.offset = math.max(0, math.min(self.offset - d * 2, math.max(0, #self.items - self.visible)))
        self:Draw()
    end)
    for k = 1, f.visible do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(rowH)
        r:SetPoint("TOPLEFT", 2, -2 - (k - 1) * rowH)
        r:SetPoint("TOPRIGHT", -6, -2 - (k - 1) * rowH)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetTexture(FLAT)
        r.bg:Hide()
        r.check = CreateFrame("Button", nil, r)
        r.check:SetWidth(12)
        r.check:SetHeight(12)
        r.check:SetPoint("LEFT", 3, 0)
        W.Skin(r.check)
        r.check.mark = r.check:CreateTexture(nil, "OVERLAY")
        r.check.mark:SetTexture(FLAT)
        r.check.mark:SetPoint("TOPLEFT", 2, -2)
        r.check.mark:SetPoint("BOTTOMRIGHT", -2, 2)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetWidth(rowH - 4)
        r.icon:SetHeight(rowH - 4)
        r.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        r.text = W.Text(r, 12)
        r.text:SetPoint("RIGHT", -2, 0)
        r.text:SetHeight(rowH)
        r:SetScript("OnEnter", function(self)
            if not self.sel then local a, b, c = Accent() self.bg:SetVertexColor(a, b, c, 0.25) self.bg:Show() end
            local it = self.item
            if it and it.spell then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink("spell:" .. it.spell)
                GameTooltip:AddLine("技能ID " .. it.spell, 0.5, 0.8, 1)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self) if not self.sel then self.bg:Hide() end GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, btn)
            if not self.item then return end
            f.selected = self.item.data
            f:Draw()
            if f.onSelect then f.onSelect(self.item.data, self.item, btn) end
        end)
        r.check:SetScript("OnClick", function(self)
            local it = self:GetParent().item
            if it and f.onCheck then f.onCheck(it.data, not it.checked) end
        end)
        f.rows[k] = r
    end
    function f:SetItems(items)
        self.items = items or {}
        self.offset = math.max(0, math.min(self.offset, math.max(0, #self.items - self.visible)))
        self:Draw()
    end
    function f:ScrollTo(data)
        for k, it in ipairs(self.items) do
            if it.data == data then
                if k <= self.offset then self.offset = k - 1
                elseif k > self.offset + self.visible then self.offset = k - self.visible end
            end
        end
        self:Draw()
    end
    function f:Draw()
        local a, b, c = Accent()
        for k = 1, self.visible do
            local r = self.rows[k]
            local it = self.items[k + self.offset]
            r.item = it
            if it then
                local x = 4
                if it.checked ~= nil then
                    r.check:Show()
                    r.check.mark:SetVertexColor(a, b, c, 0.8)
                    if it.checked then r.check.mark:Show() else r.check.mark:Hide() end
                    x = 20
                else
                    r.check:Hide()
                end
                if it.icon then
                    r.icon:ClearAllPoints()
                    r.icon:SetPoint("LEFT", x, 0)
                    r.icon:SetTexture(it.icon)
                    r.icon:Show()
                    x = x + rowH - 1
                else
                    r.icon:Hide()
                end
                r.text:ClearAllPoints()
                r.text:SetPoint("LEFT", x, 0)
                r.text:SetPoint("RIGHT", -2, 0)
                r.text:SetText(it.text)
                if it.color then r.text:SetTextColor(unpack(it.color)) else r.text:SetTextColor(1, 1, 1) end
                r.sel = (self.selected ~= nil and it.data == self.selected)
                if r.sel then r.bg:SetVertexColor(a, b, c, 0.55) r.bg:Show() else r.bg:Hide() end
                r:Show()
            else
                r:Hide()
            end
        end
        -- 捲軸
        if #self.items > self.visible then
            local hh = self:GetHeight() - 4
            local bh = math.max(12, hh * self.visible / #self.items)
            self.bar:SetHeight(bh)
            self.bar:ClearAllPoints()
            self.bar:SetPoint("TOPRIGHT", -2, -2 - (hh - bh) * self.offset / (#self.items - self.visible))
            self.bar:SetVertexColor(a, b, c, 0.7)
            self.bar:Show()
        else
            self.bar:Hide()
        end
    end
    return f
end

-- 技能清單編輯：一排清單＋輸入技能ID＋新增／刪除
function W.Spells(parent, w, h, getList, onChange)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(w)
    f:SetHeight(h)
    f.list = W.List(f, w, h - 26, 20)
    f.list:SetPoint("TOPLEFT")
    f.edit = W.Edit(f, w - 116, 20)
    f.edit:SetPoint("BOTTOMLEFT", 0, 0)
    local function Add()
        local id = tonumber(f.edit:GetText())
        if id and GetSpellInfo(id) then
            local l = getList()
            for _, v in ipairs(l) do if math.abs(tonumber(v) or 0) == id then f.edit:SetText("") return end end
            l[#l + 1] = id
            f.edit:SetText("")
            f:Refresh()
            onChange()
        else
            P.Print("找不到這個技能 ID：" .. (f.edit:GetText() or ""))
        end
    end
    f.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() Add() end)
    f.add = W.Button(f, "新增", 54, 20, Add)
    f.add:SetPoint("LEFT", f.edit, "RIGHT", 4, 0)
    f.del = W.Button(f, "刪除", 54, 20, function()
        local l = getList()
        for k, v in ipairs(l) do
            if math.abs(tonumber(v) or 0) == f.list.selected then table.remove(l, k) break end
        end
        f.list.selected = nil
        f:Refresh()
        onChange()
    end)
    f.del:SetPoint("LEFT", f.add, "RIGHT", 4, 0)
    function f:Refresh()
        local items = {}
        for _, v in ipairs(getList() or {}) do
            local id = math.abs(tonumber(v) or 0)
            local name, _, icon = GetSpellInfo(id)
            items[#items + 1] = { text = (name or "?") .. " |cff888888" .. id .. "|r", icon = icon, data = id, spell = id }
        end
        self.list:SetItems(items)
    end
    f:Refresh()
    return f
end
end


------------------------------------------------------------
-- 設定視窗（像 Cell：上方分頁）
------------------------------------------------------------
do
local W = C.W

function C.RefreshLook()
    if not C.layout then return end
    for _, f in ipairs(C.frames) do
        C.ApplyLook(f, C.layout)
        if f.info then C.RenderAll(f) end
    end
    C.LayoutFakes()
end
function C.RefreshAuras()
    for _, f in ipairs(C.frames) do
        if f.info then C.RenderAuras(f) C.RenderHealth(f) end
    end
    C.LayoutFakes()
end

-- 輸入名字／確認的小視窗
StaticPopupDialogs["DUIPLUS_CELL_NAME"] = {
    text = "%s", button1 = OKAY, button2 = CANCEL, hasEditBox = 1, maxLetters = 24,
    OnAccept = function(self)
        local t = _G[self:GetName() .. "EditBox"]:GetText()
        if self.cb then self.cb(t) end
    end,
    EditBoxOnEnterPressed = function(self)
        local d = self:GetParent()
        if d.cb then d.cb(self:GetText()) end
        d:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}
StaticPopupDialogs["DUIPLUS_CELL_CONFIRM"] = {
    text = "%s", button1 = YES, button2 = NO,
    OnAccept = function(self) if self.cb then self.cb() end end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}
local function AskName(text, def, cb)
    local d = StaticPopup_Show("DUIPLUS_CELL_NAME", text)
    if d then
        d.cb = cb
        local e = _G[d:GetName() .. "EditBox"]
        e:SetText(def or "")
        e:HighlightText()
        e:SetFocus()
    end
end
local function Confirm(text, cb)
    local d = StaticPopup_Show("DUIPLUS_CELL_CONFIRM", text)
    if d then d.cb = cb end
end
C.AskName, C.Confirm = AskName, Confirm

-- 依序往下排的表單
local function Form(parent, x, y)
    local fm = { parent = parent, x = x, y = y, ctl = {} }
    function fm:Add(w, h, dx)
        w:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x + (dx or 0), -self.y)
        self.y = self.y + (h or 24)
        self.ctl[#self.ctl + 1] = w
        return w
    end
    function fm:Space(h) self.y = self.y + (h or 8) end
    function fm:Refresh() for _, c in ipairs(self.ctl) do if c.Refresh then c:Refresh() end end end
    return fm
end
C.Form = Form

local function PointItems()
    local t = {}
    for _, p in ipairs(C.POINTS) do t[#t + 1] = { p, C.POINT_NAMES[p] } end
    return t
end
local ORIENT = { { "left-to-right", "往右排" }, { "right-to-left", "往左排" }, { "top-to-bottom", "往下排" }, { "bottom-to-top", "往上排" } }
local ORIENT2 = { { "left-to-right", "往右排" }, { "right-to-left", "往左排" } }

------------------------------------------------------------
-- 視窗
------------------------------------------------------------
local PAGES = {
    { "general", "一般" }, { "appearance", "外觀" }, { "layouts", "版面配置" }, { "indicators", "指示器" },
    { "raiddebuffs", "團隊減益" }, { "clicks", "點擊施法" },
}
C.pageBuilders = {}

function C.BuildWindow()
    local f = CreateFrame("Frame", "DUIPlusCellOptions", UIParent)
    f:SetWidth(700)
    f:SetHeight(590)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    W.Skin(f, W.BG)
    f:Hide()
    tinsert(UISpecialFrames, "DUIPlusCellOptions")
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(24)
    W.Skin(bar, { 0.06, 0.06, 0.06, 1 }, { 0, 0, 0, 0 })
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    local title = W.Text(bar, 13, W.Accent())
    title:SetPoint("LEFT", 8, 0)
    title:SetText("團隊框架（Cell 風格）")
    local line = bar:CreateTexture(nil, "OVERLAY")
    line:SetTexture(P.FLAT)
    line:SetVertexColor(W.Accent())
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    local close = W.Button(bar, "×", 22, 20, function() f:Hide() end)
    close:SetPoint("RIGHT", -2, 0)
    f.tabs, f.pages = {}, {}
    for k, pg in ipairs(PAGES) do
        local b = W.Button(f, pg[2], 108, 22, function() C.ShowPage(pg[1]) end)
        b:SetPoint("TOPLEFT", 8 + (k - 1) * 114, -30)
        f.tabs[pg[1]] = b
    end
    f.content = CreateFrame("Frame", nil, f)
    f.content:SetPoint("TOPLEFT", 10, -62)
    f.content:SetPoint("BOTTOMRIGHT", -10, 10)
    f:SetScript("OnShow", function() C.ShowPage(C.page or "general") end)
    f:SetScript("OnHide", function() if DUIPlusCellPopup then DUIPlusCellPopup:Hide() end end)
    C.win = f
end

function C.ShowPage(key)
    local f = C.win
    C.page = key
    for k, b in pairs(f.tabs) do b:SetActive(k == key) end
    for k, p in pairs(f.pages) do if k ~= key then p:Hide() end end
    local p = f.pages[key]
    if not p then
        p = CreateFrame("Frame", nil, f.content)
        p:SetAllPoints()
        C.pageBuilders[key](p)
        f.pages[key] = p
    end
    p:Show()
    if p.Refresh then p:Refresh() end
end

function M:ToggleConfig()
    if not C.db then C.InitDB() end
    if not C.win then C.BuildWindow() end
    if C.win:IsShown() then C.win:Hide() else C.win:Show() end
end
C.OnLayoutChanged = function()
    if C.win and C.win:IsShown() and C.page then
        local p = C.win.pages[C.page]
        if p and p.Refresh then p:Refresh() end
    end
end

-- 正在編輯的版面（版面配置、指示器分頁共用）
function C.EditName()
    if not C.editLayout or not C.db.layouts[C.editLayout] then C.editLayout = C.layoutName end
    return C.editLayout
end
function C.EditLayout() return C.db.layouts[C.EditName()] end
local function LayoutItems()
    local t = {}
    for _, n in ipairs(C.LayoutNames()) do t[#t + 1] = { n, n == C.layoutName and (n .. "（使用中）") or n } end
    return t
end
-- 改到使用中的版面才重排
local function LayoutChanged()
    if C.EditName() == C.layoutName then
        if InCombatLockdown() then P.Print("戰鬥中：版面變更會在脫離戰鬥後套用。") end
        C.Refresh()
    end
end

------------------------------------------------------------
-- 一般
------------------------------------------------------------
C.pageBuilders.general = function(p)
    local fm = Form(p, 0, 0)
    local g = function() return C.db.general end
    fm:Add(W.Title(p, "一般", 320), 26)
    fm:Add(W.Check(p, "預覽（顯示假的隊友，照目前版面排）", function() return C.preview end, function(v) C.SetPreview(v) end))
    fm:Add(W.Dropdown(p, "預覽人數", 150, { { 5, "5 人（小隊）" }, { 10, "10 人" }, { 25, "25 人" }, { 40, "40 人" } },
        function() return g().previewNum end, function(v) g().previewNum = v C.LayoutFakes() C.UpdateMover() end), 42)
    fm:Add(W.Check(p, "解鎖位置（拖曳粉紅色框移動）", function() return not M.db.locked end, function(v) C.SetLocked(not v) end))
    fm:Add(W.Check(p, "滑鼠指著顯示提示", function() return g().tooltip end, function(v) g().tooltip = v end))
    fm:Add(W.Check(p, "戰鬥中也顯示提示", function() return g().tooltipCombat end, function(v) g().tooltipCombat = v end))
    fm:Add(W.Check(p, "方向箭頭（滑鼠指著距離外的隊友）", function() return g().gps end, function(v) g().gps = v end))
    fm:Add(W.Check(p, "一鍵驅散（可驅散的減益亮色、右鍵驅散）", function() return P.IsEnabled("dispel") end,
        function(v) P.SetEnabled("dispel", v) end))
    fm:Space(10)
    fm:Add(W.Title(p, "目前狀態", 320), 26)
    local info = W.Text(p, 12, 0.85, 0.85, 0.85)
    fm:Add(info, 60)
    info:SetWidth(320)
    fm:Add(W.Button(p, "全部恢復 Cell 預設", 160, 22, function()
        Confirm("團隊框架的所有設定（版面、外觀、指示器、團隊減益、點擊施法）都恢復預設？", function()
            M.db.cell = nil
            C.InitDB()
            C.BuildRD()
            C.ApplyClicksAll()
            C.SetLayout(C.db.auto[C.GroupType()] or "預設", true)
            for k, pg in pairs(C.win.pages) do pg:Hide() C.win.pages[k] = nil end
            C.ShowPage("general")
        end)
    end), 30)
    local help = W.Text(p, 12, 0.7, 0.7, 0.7)
    help:SetPoint("TOPLEFT", 350, -6)
    help:SetWidth(310)
    help:SetText("指令\n  /duiraid：打開這個視窗\n  /duiraid test：預覽開關\n  /duiraid lock：解鎖／鎖定位置\n\n" ..
        "小地圖按鈕：左鍵＝設定、Shift＋左鍵＝預覽\n\n" ..
        "「版面配置」可以建立多個版面，小隊、10／25／40 人團隊、戰場、競技場各自用不同的版面，會自動切換。\n\n" ..
        "「指示器」每個版面各自一份：名字、狀態、減益列、外部減傷…都可以改位置大小，也可以新增自訂指示器追蹤任何 buff／debuff。\n\n" ..
        "「團隊減益」是 Cell 的巫妖王副本首領減益清單，打勾的會顯示在框中間。\n\n" ..
        "「點擊施法」：滑鼠指著框按下設定的鍵就施放。")
    function p:Refresh()
        fm:Refresh()
        local gt = C.GroupType()
        local name
        for _, a in ipairs(C.AUTO_ORDER) do if a[1] == gt then name = a[2] end end
        info:SetText("目前版面：|cffffd100" .. (C.layoutName or "?") .. "|r\n目前隊伍類型：" .. (name or gt) ..
            "\n位置：" .. (M.db.locked and "已鎖定" or "|cffff6060解鎖中|r"))
    end
end

------------------------------------------------------------
-- 外觀
------------------------------------------------------------
local function TextureItems()
    local t = { { "cell", "Cell" }, { "flat", "平面" }, { "blizzard", "遊戲預設" }, { "dragon", "巨龍 UI" } }
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        for _, n in ipairs(LSM:List("statusbar")) do t[#t + 1] = { n, n } end
    end
    return t
end
local function FontItems()
    local t = { { "default", "遊戲預設" } }
    local FS = DragonUI and DragonUI.FontSystem
    if FS and FS.ORDER then
        for _, k in ipairs(FS.ORDER) do if k ~= "default" then t[#t + 1] = { k, FS.FONTS[k] } end end
    end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local seen = {}
        for _, it in ipairs(t) do seen[it[2]] = true end
        for _, n in ipairs(LSM:List("font")) do if not seen[n] then t[#t + 1] = { n, n } end end
    end
    return t
end
C.pageBuilders.appearance = function(p)
    local a = function() return C.db.appearance end
    local fm, fm2 = Form(p, 0, 0), Form(p, 345, 0)
    local function Look() C.RefreshLook() end
    local function dd(f, text, k, items, fn) return f:Add(W.Dropdown(p, text, 200, items, function() return a()[k] end, function(v) a()[k] = v; (fn or Look)() end), 42) end
    local function sl(f, text, k, lo, hi, st, fn) return f:Add(W.Slider(p, text, lo, hi, st, function() return a()[k] end, function(v) a()[k] = v; (fn or Look)() end, 200), 38) end
    local function ck(f, text, k, fn) return f:Add(W.Check(p, text, function() return a()[k] end, function(v) a()[k] = v; (fn or Look)() end), 22) end
    local function co(f, text, k, alpha) return f:Add(W.Color(p, text, function() return a()[k] end, function(v) a()[k] = v Look() end, alpha), 22) end
    fm:Add(W.Title(p, "外觀", 320), 26)
    sl(fm, "整體縮放", "scale", 0.5, 2, 0.05, function() C.Refresh() end)
    dd(fm, "血條材質", "texture", TextureItems)
    dd(fm, "字型", "font", FontItems)
    dd(fm, "文字外框", "outline", { { "shadow", "陰影" }, { "OUTLINE", "描邊" }, { "THICKOUTLINE", "粗描邊" }, { "none", "無" } })
    fm:Add(W.Title(p, "顏色", 320), 26)
    dd(fm, "血條顏色", "barMode", { { "class", "職業顏色" }, { "class_dark", "深色職業顏色" }, { "gradient", "依血量（紅→綠）" }, { "custom", "自訂" } })
    co(fm, "自訂血條顏色", "barColor")
    dd(fm, "損失血量顏色", "lossMode", { { "class_dark", "深色職業顏色" }, { "class", "職業顏色" }, { "gradient", "依血量（紅→綠）" }, { "custom", "自訂" } })
    co(fm, "自訂損失血量顏色", "lossColor")
    ck(fm, "死亡時整條變成死亡顏色", "deathOn")
    co(fm, "死亡顏色", "deathColor")
    dd(fm, "能量條顏色", "powerMode", { { "power", "能量顏色" }, { "class", "職業顏色" }, { "custom", "自訂" } })
    co(fm, "自訂能量條顏色", "powerColor")

    fm2:Add(W.Title(p, "透明度", 320), 26)
    sl(fm2, "血條", "barAlpha", 0, 1, 0.05)
    sl(fm2, "損失血量", "lossAlpha", 0, 1, 0.05)
    sl(fm2, "背景", "bgAlpha", 0, 1, 0.05)
    sl(fm2, "距離外", "outOfRangeAlpha", 0.05, 1, 0.05)
    fm2:Add(W.Title(p, "高亮", 320), 26)
    ck(fm2, "目標高亮", "targetHL")
    co(fm2, "目標顏色", "targetColor", true)
    ck(fm2, "滑鼠指向高亮", "hoverHL")
    co(fm2, "滑鼠指向顏色", "mouseoverColor", true)
    sl(fm2, "高亮粗細", "highlightSize", 1, 5, 1)
    fm2:Add(W.Title(p, "治療預估與光環圖示", 320), 26)
    ck(fm2, "治療預估（LibHealComm）", "healPred")
    ck(fm2, "治療預估用自訂顏色", "healCustom")
    co(fm2, "治療預估顏色", "healColor", true)
    ck(fm2, "光環圖示冷卻轉圈", "auraAnim")
    dd(fm2, "秒數小數點", "decimal", { { 0, "不顯示小數" }, { 1, "10 秒內顯示一位小數" } })
    local rst = W.Button(p, "外觀恢復 Cell 預設", 150, 22, function()
        Confirm("外觀恢復 Cell 預設？", function()
            local s = C.db.appearance.scale
            C.db.appearance = C.Copy(C.APPEARANCE)
            C.db.appearance.scale = s
            C.RefreshLook()
            p:Refresh()
        end)
    end)
    rst:SetPoint("BOTTOMRIGHT", -4, 0)
    function p:Refresh() fm:Refresh() fm2:Refresh() end
end

------------------------------------------------------------
-- 版面配置
------------------------------------------------------------
C.pageBuilders.layouts = function(p)
    local L = function() return C.EditLayout() end
    local top = Form(p, 0, 0)
    local sel = W.Dropdown(p, "編輯哪個版面", 200, LayoutItems, function() return C.EditName() end, function(v) C.editLayout = v p:Refresh() end)
    top:Add(sel, 42)
    local function NewName(base)
        local n, k = base, 2
        while C.db.layouts[n] do n = base .. " " .. k k = k + 1 end
        return n
    end
    local bNew = W.Button(p, "新增", 60, 20, function()
        AskName("新版面的名字", NewName("新版面"), function(t)
            t = strtrim(t or "")
            if t == "" or C.db.layouts[t] then P.Print("名字是空的或已經有了。") return end
            C.db.layouts[t] = C.NewLayout()
            C.editLayout = t
            p:Refresh()
        end)
    end)
    bNew:SetPoint("BOTTOMLEFT", sel, "BOTTOMRIGHT", 6, 0)
    local bCopy = W.Button(p, "複製", 60, 20, function()
        AskName("複製成新版面，名字：", NewName(C.EditName() .. " 複製"), function(t)
            t = strtrim(t or "")
            if t == "" or C.db.layouts[t] then P.Print("名字是空的或已經有了。") return end
            C.db.layouts[t] = C.Copy(C.EditLayout())
            C.db.layouts[t].pos = nil
            C.editLayout = t
            p:Refresh()
        end)
    end)
    bCopy:SetPoint("LEFT", bNew, "RIGHT", 4, 0)
    local bRen = W.Button(p, "重新命名", 70, 20, function()
        local old = C.EditName()
        if old == "預設" then P.Print("「預設」不能改名。") return end
        AskName("新的名字", old, function(t)
            t = strtrim(t or "")
            if t == "" or C.db.layouts[t] then return end
            C.db.layouts[t], C.db.layouts[old] = C.db.layouts[old], nil
            for k, v in pairs(C.db.auto) do if v == old then C.db.auto[k] = t end end
            if C.layoutName == old then C.layoutName = t end
            C.editLayout = t
            p:Refresh()
        end)
    end)
    bRen:SetPoint("LEFT", bCopy, "RIGHT", 4, 0)
    local bDel = W.Button(p, "刪除", 60, 20, function()
        local old = C.EditName()
        if old == "預設" then P.Print("「預設」不能刪除。") return end
        Confirm("刪除版面「" .. old .. "」？", function()
            C.db.layouts[old] = nil
            for k, v in pairs(C.db.auto) do if v == old then C.db.auto[k] = "預設" end end
            C.editLayout = "預設"
            if C.layoutName == old then C.SetLayout("預設", true) end
            p:Refresh()
        end)
    end)
    bDel:SetPoint("LEFT", bRen, "RIGHT", 4, 0)
    local bPrev = W.Button(p, "預覽", 60, 20, function() C.SetPreview(not C.preview) end)
    bPrev:SetPoint("LEFT", bDel, "RIGHT", 14, 0)

    -- 自動切換
    top:Add(W.Title(p, "自動切換（這種隊伍時用哪個版面）", 670), 26)
    local autos = {}
    for k, a in ipairs(C.AUTO_ORDER) do
        local d = W.Dropdown(p, a[2], 155, LayoutItems, function() return C.db.auto[a[1]] end,
            function(v) C.db.auto[a[1]] = v C.CheckLayout() end)
        d:SetPoint("TOPLEFT", ((k - 1) % 4) * 168, -top.y - math.floor((k - 1) / 4) * 42)
        autos[#autos + 1] = d
    end
    top.y = top.y + 88
    local head = W.Title(p, "", 670)
    top:Add(head, 26)
    local y0 = top.y
    local fm, fm2, fm3 = Form(p, 0, y0), Form(p, 230, y0), Form(p, 460, y0)
    local function sl(f, text, k, lo, hi) return f:Add(W.Slider(p, text, lo, hi, 1, function() return L()[k] end, function(v) L()[k] = v LayoutChanged() end, 200), 38) end
    local function dd(f, text, k, items) return f:Add(W.Dropdown(p, text, 200, items, function() return L()[k] end, function(v) L()[k] = v LayoutChanged() end), 42) end
    local function ck(f, text, k) return f:Add(W.Check(p, text, function() return L()[k] end, function(v) L()[k] = v LayoutChanged() end), 22) end
    sl(fm, "寬度", "width", 20, 300)
    sl(fm, "高度", "height", 16, 200)
    sl(fm, "能量條高度（0＝不顯示）", "powerSize", 0, 12)
    sl(fm, "單位間距（左右）", "spacingX", 0, 30)
    sl(fm, "單位間距（上下）", "spacingY", 0, 30)
    sl(fm, "隊伍之間多空", "groupSpacing", 0, 40)
    dd(fm2, "排列", "orientation", { { "vertical", "每隊一欄（直的）" }, { "horizontal", "每隊一列（橫的）" } })
    dd(fm2, "從哪個角開始", "anchor", { { "TOPLEFT", "左上" }, { "TOPRIGHT", "右上" }, { "BOTTOMLEFT", "左下" }, { "BOTTOMRIGHT", "右下" } })
    dd(fm2, "血條方向", "barOrientation", { { "horizontal", "橫向（左→右）" }, { "vertical", "直向（下→上）" } })
    ck(fm2, "單人時也顯示", "showSolo")
    ck(fm2, "小隊時顯示自己", "showPlayer")
    ck(fm3, "合併隊伍（不分隊排在一起）", "combineGroups")
    sl(fm3, "合併時：每欄（列）幾個", "unitsPerColumn", 1, 40)
    sl(fm3, "合併時：最多幾欄（列）", "maxColumns", 1, 40)
    dd(fm3, "合併時排序", "sortBy", { { "group", "依小隊" }, { "class", "依職業" }, { "name", "依名字" } })
    -- 顯示哪幾隊
    local gy = math.max(fm.y, fm2.y, fm3.y) + 4
    local gt = W.Text(p, 12, 0.9, 0.9, 0.9)
    gt:SetPoint("TOPLEFT", 0, -gy)
    gt:SetText("團隊時顯示哪幾隊：")
    local gchecks = {}
    for g = 1, 8 do
        local cb = W.Check(p, "隊伍 " .. g, function() return L().groupFilter[g] ~= false end,
            function(v) L().groupFilter[g] = v and true or false LayoutChanged() end)
        cb:SetPoint("TOPLEFT", 120 + (g - 1) * 68, -gy)
        gchecks[g] = cb
    end
    function p:Refresh()
        top:Refresh()
        for _, d in ipairs(autos) do d:Refresh() end
        head.text:SetText("版面設定：" .. C.EditName() .. (C.EditName() == C.layoutName and "（使用中）" or "（目前沒在使用，改了不會馬上看到）"))
        fm:Refresh() fm2:Refresh() fm3:Refresh()
        for _, cb in ipairs(gchecks) do cb:Refresh() end
    end
end
end


------------------------------------------------------------
-- 指示器
------------------------------------------------------------
do
local W, Form = C.W, C.Form
local ORIENT = { { "left-to-right", "往右排" }, { "right-to-left", "往左排" }, { "top-to-bottom", "往下排" }, { "bottom-to-top", "往上排" } }
local ORIENT2 = { { "left-to-right", "往右排" }, { "right-to-left", "往左排" } }
local function PointItems()
    local t = {}
    for _, p in ipairs(C.POINTS) do t[#t + 1] = { p, C.POINT_NAMES[p] } end
    return t
end
local function LayoutItems()
    local t = {}
    for _, n in ipairs(C.LayoutNames()) do t[#t + 1] = { n, n == C.layoutName and (n .. "（使用中）") or n } end
    return t
end
-- 預覽第一格上的拖曳框：直接拖指示器改位置
local function IndObject(f, ind)
    if ind.custom then
        local o = f.custom[ind.key]
        if not o then return nil end
        return (o.icons and o.icons[1]) or o.rect or o.bar or o.text
    end
    local map = { nameText = f.nameText, healthText = f.healthText, powerText = f.powerText, statusText = f.statusText,
        roleIcon = f.roleIcon, leaderIcon = f.leaderIcon, combatIcon = f.combatIcon, readyCheckIcon = f.readyCheckIcon,
        playerRaidIcon = f.playerRaidIcon, targetRaidIcon = f.targetRaidIcon, aggroBlink = f.aggroBlink, aggroBar = f.aggroBar,
        externalCooldowns = f.ext[1], defensiveCooldowns = f.def[1], dispels = f.disp[1], debuffs = f.dbf[1],
        raidDebuffs = f.rdb[1], missingBuffs = f.miss[1] }
    return map[ind.key]
end
local box
function C.PlaceDrag()
    if not box then return end
    local ind, f = box.ind, C.fakes[1]
    if not ind or not ind.point or not C.preview or not f or not f:IsShown() or C.EditName() ~= C.layoutName
        or not (C.win and C.win:IsShown() and C.page == "indicators") then
        box:Hide()
        return
    end
    box.f = f
    local obj = IndObject(f, ind)
    box:ClearAllPoints()
    if obj and obj:IsShown() and (obj:GetWidth() or 0) > 1 then
        box:SetPoint("TOPLEFT", obj, "TOPLEFT", -2, 2)
        box:SetPoint("BOTTOMRIGHT", obj, "BOTTOMRIGHT", 2, -2)
    else
        -- 預覽這格剛好沒東西顯示（例如沒有減益）：在對齊點放一個小方塊
        box:SetWidth(12)
        box:SetHeight(12)
        box:SetPoint("CENTER", f, ind.rel or ind.point, ind.x or 0, ind.y or 0)
    end
    box:Show()
end
function C.ShowDrag(ind)
    if not box then
        box = CreateFrame("Frame", nil, UIParent)
        box:SetFrameStrata("DIALOG")
        box:SetBackdrop(C.BD)
        local r, g, b = W.Accent()
        box:SetBackdropColor(r, g, b, 0.25)
        box:SetBackdropBorderColor(r, g, b, 1)
        box:EnableMouse(true)
        box:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("按住拖曳移動「" .. C.IndName(self.ind) .. "」", 1, 1, 1)
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
        box:SetScript("OnMouseDown", function(self, btn)
            if btn ~= "LeftButton" or not self.f then return end
            local s = self.f:GetEffectiveScale()
            local x, y = GetCursorPosition()
            self.sx, self.sy, self.x0, self.y0 = x / s, y / s, self.ind.x or 0, self.ind.y or 0
            self.dragging = true
        end)
        box:SetScript("OnMouseUp", function(self)
            if not self.dragging then return end
            self.dragging = nil
            C.RefreshLook()
            C.PlaceDrag()
            if C.OnDragDone then C.OnDragDone() end
        end)
        box:SetScript("OnUpdate", function(self)
            if not self.dragging then return end
            local s = self.f:GetEffectiveScale()
            local x, y = GetCursorPosition()
            local nx = math.max(-150, math.min(150, math.floor(self.x0 + x / s - self.sx + 0.5)))
            local ny = math.max(-150, math.min(150, math.floor(self.y0 + y / s - self.sy + 0.5)))
            if nx ~= self.ind.x or ny ~= self.ind.y then
                self.ind.x, self.ind.y = nx, ny
                C.ApplyLook(self.f, C.layout)
                C.RenderAll(self.f)
                C.PlaceDrag()
                if C.OnDragDone then C.OnDragDone() end
            end
        end)
    end
    box.ind = ind
    C.PlaceDrag()
end
function C.HideDrag() if box then box:Hide() box.dragging = nil end end

-- 這個指示器在使用中的版面才需要重畫
local function Changed(ind)
    local ok, err = xpcall(function()
        if C.EditName() == C.layoutName then C.RefreshLook() end
        C.PlaceDrag()
    end, function(e) return tostring(e) .. " ｜ " .. (debugstack(2, 3, 0) or ""):gsub("\n", " ／ ") end)
    if not ok then C.ReportError(err) end
end

-- 右邊的設定面板（依指示器種類產生）
local function BuildPanel(area, ind, rebuild)
    local p = CreateFrame("Frame", nil, area)
    p:SetAllPoints()
    local fm, fm2 = Form(p, 0, 0), Form(p, 222, 0)
    local function upd() Changed(ind) end
    local function ck(f, text, k, fn) return f:Add(W.Check(p, text, function() return ind[k] end, function(v) ind[k] = v; (fn or upd)() end), 22) end
    local function sl(f, text, k, lo, hi, st) return f:Add(W.Slider(p, text, lo, hi, st or 1, function() return ind[k] end, function(v) ind[k] = v upd() end, 200), 38) end
    local function dd(f, text, k, items, fn) return f:Add(W.Dropdown(p, text, 200, items, function() return ind[k] end, function(v) ind[k] = v; (fn or upd)() end), 42) end
    local function co(f, text, k, alpha) return f:Add(W.Color(p, text, function() return ind[k] end, function(v) ind[k] = v upd() end, alpha), 22) end
    local function off(f, text, k) return f:Add(W.Offset(p, text, -150, 150, function() return ind[k] or 0 end, function(v) ind[k] = v upd() end, 200), 40) end
    local t = W.Title(p, C.IndName(ind) .. (ind.custom and "（自訂）" or ""), 430)
    fm:Add(t, 26)
    p.title = t
    fm2.y = 26
    ck(fm, "啟用", "enabled")
    local k = ind.key
    local hasPos = ind.point and k ~= "statusText"
    if hasPos then
        dd(fm, "位置（指示器的哪個點）", "point", PointItems)
        dd(fm, "對齊框的哪個點", "rel", PointItems)
        off(fm, "左右偏移（正數往右）", "x")
        off(fm, "上下偏移（正數往上）", "y")
    end
    if ind.point then
        local tip = W.Text(p, 11, 1, 0.82, 0)
        tip:SetWidth(210)
        tip:SetText("也可以直接拖曳：預覽第一格上的彩色框就是這個指示器，按住拖到想要的位置。")
        fm:Add(tip, 30)
    end
    if ind.custom then
        local nm = W.Edit(p, 200, 20, function(txt)
            txt = strtrim(txt or "")
            if txt ~= "" then ind.name = txt t.text:SetText(txt .. "（自訂）") if area.onRename then area.onRename() end end
        end)
        nm:SetText(ind.name or "")
        local lab = W.Text(p, 11, 0.9, 0.9, 0.9)
        lab:SetText("名字（按 Enter 存）")
        fm2:Add(lab, 14)
        fm2:Add(nm, 26)
        dd(fm2, "種類", "type", C.CUSTOM_TYPES, function() upd() rebuild() end)
        dd(fm2, "追蹤", "auraType", { { "buff", "增益（buff）" }, { "debuff", "減益（debuff）" } })
        dd(fm2, "誰放的", "castBy", { { "me", "自己（含寵物）" }, { "others", "別人" }, { "anyone", "任何人" } })
        local ty = ind.type
        if ty == "icons" or ty == "icon" then
            sl(fm2, "圖示大小", "size", 6, 50)
            if ty == "icons" then sl(fm2, "最多幾個", "num", 1, 8) dd(fm2, "排列方向", "orientation", ORIENT) end
            ck(fm2, "顯示秒數", "showDuration")
            ck(fm2, "顯示層數", "showStack")
        elseif ty == "rect" or ty == "bar" then
            sl(fm2, "寬", "width", 2, 100)
            sl(fm2, "高", "height", 2, 60)
            co(fm2, "顏色", "color", true)
            if ty == "rect" then ck(fm2, "顯示層數", "showStack") end
        elseif ty == "text" then
            sl(fm2, "文字大小", "textSize", 6, 30)
            co(fm2, "顏色", "color", true)
            ck(fm2, "顯示層數", "showStack")
        elseif ty == "border" then
            sl(fm2, "邊框粗細", "size", 1, 6)
            co(fm2, "顏色", "color", true)
        elseif ty == "color" then
            co(fm2, "血條顏色", "color", true)
        end
        ind.auras = ind.auras or {}
        local lab2 = W.Text(p, 11, 0.9, 0.9, 0.9)
        lab2:SetText("要追蹤的技能（輸入技能ID 新增）")
        lab2:SetPoint("TOPLEFT", 0, -math.max(fm.y, 300) - 4)
        local sp = W.Spells(p, 200, 150, function() return ind.auras end, function()
            for _, f in ipairs(C.frames) do local o = f.custom[ind.key] if o then o.names = C.NameSet(ind.auras) o.ids = {} for _, id in ipairs(ind.auras) do o.ids[math.abs(tonumber(id) or 0)] = true end end end
            upd()
        end)
        sp:SetPoint("TOPLEFT", 0, -math.max(fm.y, 300) - 20)
        p.spells = sp
    elseif k == "nameText" then
        sl(fm2, "文字大小", "size", 6, 30)
        dd(fm2, "顏色", "colorMode", { { "custom", "自訂（預設白色）" }, { "class", "職業顏色" } })
        co(fm2, "自訂顏色", "color")
        sl(fm2, "最大寬度（%）", "widthPct", 20, 100)
        ck(fm2, "名字前面顯示隊伍編號", "showGroup")
    elseif k == "statusText" then
        dd(fm, "位置", "point", { { "BOTTOM", "血條下緣" }, { "TOP", "血條上緣" } })
        off(fm, "左右偏移（正數往右）", "x")
        off(fm, "上下偏移（正數往上）", "y")
        sl(fm2, "文字大小", "size", 6, 30)
        ck(fm2, "顯示經過時間", "showTimer")
        ck(fm2, "文字後面加暗色背景", "showBg")
    elseif k == "healthText" then
        sl(fm2, "文字大小", "size", 6, 30)
        dd(fm2, "格式", "format", { { "percent", "百分比 75%" }, { "deficit", "缺血量 -1.2k" }, { "current", "目前血量 24.5k" },
            { "current_max", "目前／最大 24.5k/30k" }, { "current_percent", "目前＋百分比" } })
        ck(fm2, "滿血時不顯示", "hideFull")
        co(fm2, "顏色", "color")
    elseif k == "powerText" then
        sl(fm2, "文字大小", "size", 6, 30)
        dd(fm2, "格式", "format", { { "number", "數值" }, { "percent", "百分比" } })
        ck(fm2, "滿的時候不顯示", "hideFull")
        co(fm2, "顏色", "color")
    elseif k == "healthThresholds" then
        sl(fm2, "血量低於（%）畫一條線", "value", 1, 99)
        sl(fm2, "粗細", "thickness", 1, 5)
        co(fm2, "顏色", "color", true)
    elseif k == "roleIcon" then
        sl(fm2, "大小", "size", 6, 40)
        ck(fm2, "輸出不顯示", "hideDamager")
    elseif k == "leaderIcon" then
        sl(fm2, "大小", "size", 6, 40)
        ck(fm2, "戰鬥中隱藏", "hideInCombat")
    elseif k == "playerRaidIcon" or k == "targetRaidIcon" then
        sl(fm2, "大小", "size", 6, 40)
        sl(fm2, "不透明度（%）", "alpha", 10, 100)
    elseif k == "aggroBar" then
        sl(fm2, "寬", "width", 4, 100)
        sl(fm2, "高", "height", 1, 20)
    elseif k == "aggroBorder" then
        sl(fm2, "粗細", "thickness", 1, 6)
    elseif k == "externalCooldowns" or k == "defensiveCooldowns" then
        sl(fm2, "寬", "width", 6, 50)
        sl(fm2, "高", "height", 6, 50)
        sl(fm2, "最多幾個", "num", 1, 5)
        dd(fm2, "排列方向", "orientation", ORIENT)
        ck(fm2, "顯示秒數", "showDuration")
    elseif k == "dispels" then
        sl(fm2, "大小", "size", 6, 40)
        dd(fm2, "排列方向", "orientation", ORIENT2)
        ck(fm2, "只顯示我能驅散的", "onlyMine")
        dd(fm2, "血條上的提示", "highlight", { { "gradient-half", "上半部漸層" }, { "gradient", "整條漸層" },
            { "entire", "整條變色" }, { "none", "不要" } })
    elseif k == "debuffs" then
        sl(fm2, "大小", "size", 6, 40)
        sl(fm2, "最多幾個", "num", 1, 10)
        dd(fm2, "排列方向", "orientation", ORIENT)
        ck(fm2, "顯示秒數", "showDuration")
        ck(fm2, "只顯示我能驅散的", "onlyDispellable")
        ck(fm2, "團隊減益顯示過的不重複", "excludeImportant")
        ind.blacklist = ind.blacklist or {}
        local lab2 = W.Text(p, 11, 0.9, 0.9, 0.9)
        lab2:SetText("另外不顯示的減益（內建已排除虛弱靈魂、自律、力竭…）")
        lab2:SetPoint("TOPLEFT", 0, -math.max(fm.y, fm2.y) - 4)
        local sp = W.Spells(p, 300, 130, function() return ind.blacklist end, function() C.RebuildBlacklist() C.RefreshAuras() end)
        sp:SetPoint("TOPLEFT", 0, -math.max(fm.y, fm2.y) - 20)
        p.spells = sp
    elseif k == "raidDebuffs" then
        sl(fm2, "大小", "size", 8, 60)
        sl(fm2, "最多幾個", "num", 1, 3)
        dd(fm2, "排列方向", "orientation", ORIENT)
        sl(fm2, "邊框粗細", "border", 1, 5)
        ck(fm2, "顯示秒數", "showDuration")
        local tip = W.Text(p, 11, 0.7, 0.7, 0.7)
        tip:SetPoint("TOPLEFT", 222, -fm2.y - 6)
        tip:SetWidth(210)
        tip:SetText("要顯示哪些減益、優先順序、發光，在「團隊減益」分頁設定。")
    elseif k == "missingBuffs" then
        sl(fm2, "大小", "size", 6, 40)
        dd(fm2, "排列方向", "orientation", ORIENT2)
        local tip = W.Text(p, 11, 0.7, 0.7, 0.7)
        tip:SetPoint("TOPLEFT", 222, -fm2.y - 6)
        tip:SetWidth(210)
        tip:SetText("只檢查你自己會放的：耐力、暗影防護、神聖之靈、野性印記、秘法智力。")
    elseif k == "combatIcon" or k == "readyCheckIcon" or k == "aggroBlink" then
        sl(fm2, "大小", "size", 6, 40)
    end
    function p:Refresh()
        fm:Refresh() fm2:Refresh()
        if self.spells then self.spells:Refresh() end
    end
    return p
end

C.pageBuilders.indicators = function(p)
    local L = function() return C.EditLayout() end
    local sel = W.Dropdown(p, "編輯哪個版面的指示器", 200, LayoutItems, function() return C.EditName() end,
        function(v) C.editLayout = v p.cur = nil p:Refresh() end)
    sel:SetPoint("TOPLEFT", 0, 0)
    local list = W.List(p, 210, 400, 20)
    list:SetPoint("TOPLEFT", 0, -46)
    local area = CreateFrame("Frame", nil, p)
    area:SetPoint("TOPLEFT", 225, -46)
    area:SetPoint("BOTTOMRIGHT", 0, 0)
    local panels = {}
    local function Show(ind)
        for _, pn in pairs(panels) do pn:Hide() end
        p.cur = ind
        if not ind then return end
        local pn = panels[ind]
        if not pn then
            pn = BuildPanel(area, ind, function()
                panels[ind]:Hide()
                panels[ind] = nil
                Show(ind)
            end)
            panels[ind] = pn
        end
        pn:Show()
        pn:Refresh()
        C.ShowDrag(ind)
    end
    C.OnDragDone = function()
        local pn = p.cur and panels[p.cur]
        if pn then pn:Refresh() end
    end
    -- 進這一頁自動打開預覽（離開時關回去），改了馬上看得到
    p:SetScript("OnHide", function()
        C.HideDrag()
        if p.autoPreview then
            p.autoPreview = nil
            C.SetPreview(false)
        end
    end)
    local function Fill()
        local items = {}
        for _, ind in ipairs(L().indicators) do
            items[#items + 1] = { text = C.IndName(ind), checked = ind.enabled and true or false, data = ind,
                color = ind.custom and { 1, 0.82, 0 } or nil }
        end
        list.selected = p.cur
        list:SetItems(items)
    end
    area.onRename = Fill
    list.onSelect = function(ind) Show(ind) end
    list.onCheck = function(ind, v)
        ind.enabled = v
        Changed(ind)
        Fill()
        if panels[ind] and p.cur == ind then panels[ind]:Refresh() end
    end
    local bAdd = W.Button(p, "新增自訂", 68, 20, function()
        local n = 1
        for _, i in ipairs(L().indicators) do if i.custom then n = n + 1 end end
        local ind = C.NewCustom("自訂 " .. n, "icons", "buff")
        ind.key = "custom" .. math.floor(GetTime() * 1000) % 100000000 .. n
        table.insert(L().indicators, ind)
        Changed(ind)
        p.cur = ind
        Fill()
        list:ScrollTo(ind)
        Show(ind)
    end)
    bAdd:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -6)
    local bDel = W.Button(p, "刪除", 66, 20, function()
        local ind = p.cur
        if not ind or not ind.custom then P.Print("內建的指示器不能刪除（可以取消勾選關掉）。") return end
        C.Confirm("刪除自訂指示器「" .. (ind.name or "") .. "」？", function()
            for n, i in ipairs(L().indicators) do if i == ind then table.remove(L().indicators, n) break end end
            if panels[ind] then panels[ind]:Hide() panels[ind] = nil end
            p.cur = nil
            Changed()
            Fill()
        end)
    end)
    bDel:SetPoint("LEFT", bAdd, "RIGHT", 4, 0)
    local bCopy = W.Button(p, "套用到全部版面", 68, 20, function()
        local ind = p.cur
        if not ind then return end
        C.Confirm("把「" .. C.IndName(ind) .. "」的設定套用到其他所有版面？", function()
            for name, l in pairs(C.db.layouts) do
                if l ~= L() then
                    local found
                    for n, i in ipairs(l.indicators) do
                        if i.key == ind.key then l.indicators[n] = C.Copy(ind) found = true end
                    end
                    if not found and ind.custom then l.indicators[#l.indicators + 1] = C.Copy(ind) end
                end
            end
            C.RefreshLook()
            P.Print("已套用到其他版面。")
        end)
    end)
    bCopy:SetPoint("LEFT", bDel, "RIGHT", 4, 0)
    bCopy.text:SetFont(STANDARD_TEXT_FONT, 10, "")
    function p:Refresh()
        sel:Refresh()
        if not C.preview and not InCombatLockdown() then
            C.SetPreview(true)
            p.autoPreview = true
        end
        -- 版面換了：舊的面板都不要了
        if p.layoutRef ~= L() then
            for _, pn in pairs(panels) do pn:Hide() end
            wipe(panels)
            p.layoutRef = L()
            p.cur = nil
        end
        Fill()
        if not p.cur then p.cur = L().indicators[1] Fill() end
        Show(p.cur)
    end
end

------------------------------------------------------------
-- 團隊減益
------------------------------------------------------------
C.pageBuilders.raiddebuffs = function(p)
    local tip = W.Text(p, 11, 0.7, 0.7, 0.7)
    tip:SetPoint("TOPLEFT", 0, 0)
    tip:SetText("打勾＝會顯示在團隊框架中間的大圖示（越上面越優先）。資料來自 Cell 的巫妖王副本清單，也可以自己新增。")
    local li = W.List(p, 170, 470, 20)
    li:SetPoint("TOPLEFT", 0, -18)
    local lb = W.List(p, 170, 470, 20)
    lb:SetPoint("TOPLEFT", 178, -18)
    local ld = W.List(p, 322, 300, 22)
    ld:SetPoint("TOPLEFT", 356, -18)
    local cur = {}
    local function Saved()
        local key = C.BossKey(cur.inst, cur.boss)
        C.db.rd[key] = C.db.rd[key] or {}
        local s = C.db.rd[key]
        s.opts = s.opts or {}
        return s, key
    end
    local function Opt(id)
        local s = Saved()
        s.opts[id] = s.opts[id] or {}
        return s.opts[id]
    end
    local function Apply()
        C.BuildRD()
        C.RefreshAuras()
    end
    local detail = CreateFrame("Frame", nil, p)
    detail:SetPoint("TOPLEFT", ld, "BOTTOMLEFT", 0, -8)
    detail:SetWidth(322)
    detail:SetHeight(160)
    local dIcon = detail:CreateTexture(nil, "ARTWORK")
    dIcon:SetWidth(28)
    dIcon:SetHeight(28)
    dIcon:SetPoint("TOPLEFT", 0, 0)
    dIcon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    local dName = W.Text(detail, 12)
    dName:SetPoint("LEFT", dIcon, "RIGHT", 6, 0)
    dName:SetWidth(280)
    local function DrawDebuffs()
        if not cur.boss then ld:SetItems({}) return end
        local list = C.BossList(cur.inst, cur.boss)
        cur.list = list
        local items = {}
        for _, e in ipairs(list) do
            local name, _, icon = GetSpellInfo(e.id)
            local txt = (name or ("技能 " .. e.id)) .. " |cff888888" .. e.id .. "|r"
            if e.custom then txt = txt .. " |cffffd100自己加的|r" end
            if e.glow and e.glow ~= "none" then txt = txt .. " |cff66ccff發光|r" end
            items[#items + 1] = { text = txt, icon = icon, checked = e.on and true or false, data = e.id, spell = e.id }
        end
        ld:SetItems(items)
    end
    local function Sel()
        if not cur.list then return nil end
        for _, e in ipairs(cur.list) do if e.id == ld.selected then return e end end
    end
    local glowDD, glowCol, byIdCk
    local function DrawDetail()
        local e = Sel()
        if not e then detail:Hide() return end
        detail:Show()
        local name, _, icon = GetSpellInfo(e.id)
        dIcon:SetTexture(icon)
        dName:SetText((name or "?") .. "（" .. e.id .. "）")
        glowDD:Refresh()
        glowCol:Refresh()
        byIdCk:Refresh()
    end
    local function Move(d)
        local e = Sel()
        if not e then return end
        local ids = {}
        for _, x in ipairs(cur.list) do ids[#ids + 1] = x.id end
        for n, id in ipairs(ids) do
            if id == e.id and ids[n + d] then
                ids[n], ids[n + d] = ids[n + d], ids[n]
                break
            end
        end
        Saved().order = ids
        Apply()
        DrawDebuffs()
        ld:ScrollTo(e.id)
    end
    local up = W.Button(detail, "上移（更優先）", 100, 20, function() Move(-1) end)
    up:SetPoint("TOPLEFT", 0, -34)
    local down = W.Button(detail, "下移", 60, 20, function() Move(1) end)
    down:SetPoint("LEFT", up, "RIGHT", 4, 0)
    local del = W.Button(detail, "刪除", 60, 20, function()
        local e = Sel()
        if not e or not e.custom then P.Print("內建的不能刪除（取消勾選就不會顯示）。") return end
        local key = C.BossKey(cur.inst, cur.boss)
        for n, raw in ipairs(C.db.rdCustom[key] or {}) do if math.abs(tonumber(raw) or 0) == e.id then table.remove(C.db.rdCustom[key], n) break end end
        ld.selected = nil
        Apply()
        DrawDebuffs()
        DrawDetail()
    end)
    del:SetPoint("LEFT", down, "RIGHT", 4, 0)
    glowDD = W.Dropdown(detail, "發光", 120, { { "none", "不發光" }, { "pixel", "閃爍邊框" }, { "shine", "外發光" } },
        function() local e = Sel() return e and e.glow or "none" end,
        function(v) local e = Sel() if e then Opt(e.id).glow = v Apply() DrawDebuffs() end end)
    glowDD:SetPoint("TOPLEFT", 0, -60)
    glowCol = W.Color(detail, "發光顏色", function() local e = Sel() return (e and e.color) or { 1, 1, 0.3, 1 } end,
        function(v) local e = Sel() if e then Opt(e.id).color = v Apply() end end)
    glowCol:SetPoint("TOPLEFT", 130, -78)
    byIdCk = W.Check(detail, "用技能ID比對（同名不同技能時用）", function() local e = Sel() return e and e.byId end,
        function(v) local e = Sel() if e then Opt(e.id).byId = v Apply() end end)
    byIdCk:SetPoint("TOPLEFT", 0, -102)
    detail:Hide()
    -- 新增
    local addE = W.Edit(p, 150, 20)
    addE:SetPoint("BOTTOMLEFT", ld, "BOTTOMLEFT", 0, -168)
    local function Add()
        local id = tonumber(addE:GetText())
        if not cur.boss then return end
        if not id or not GetSpellInfo(id) then P.Print("找不到這個技能 ID。") return end
        local key = C.BossKey(cur.inst, cur.boss)
        C.db.rdCustom[key] = C.db.rdCustom[key] or {}
        table.insert(C.db.rdCustom[key], id)
        addE:SetText("")
        Apply()
        DrawDebuffs()
        ld.selected = id
        ld:ScrollTo(id)
        DrawDetail()
    end
    addE:SetScript("OnEnterPressed", function(self) self:ClearFocus() Add() end)
    local addB = W.Button(p, "新增到這個首領", 110, 20, Add)
    addB:SetPoint("LEFT", addE, "RIGHT", 4, 0)
    local addT = W.Text(p, 11, 0.8, 0.8, 0.8)
    addT:SetPoint("BOTTOMLEFT", addE, "TOPLEFT", 0, 2)
    addT:SetText("輸入技能ID：")
    -- 清單互動
    li.onSelect = function(inst)
        cur.inst, cur.boss = inst, nil
        local items = {}
        for _, b in ipairs(inst.bosses) do items[#items + 1] = { text = b.name, data = b } end
        lb.selected = nil
        lb:SetItems(items)
        if inst.bosses[1] then
            lb.selected = inst.bosses[1]
            lb:Draw()
            lb.onSelect(inst.bosses[1])
        end
    end
    lb.onSelect = function(boss)
        cur.boss = boss
        ld.selected = nil
        DrawDebuffs()
        DrawDetail()
    end
    ld.onSelect = function() DrawDetail() end
    ld.onCheck = function(id, v)
        Opt(id).on = v
        Apply()
        DrawDebuffs()
    end
    function p:Refresh()
        local items = {}
        for _, inst in ipairs(C.RD_DATA) do
            items[#items + 1] = { text = inst.name, data = inst, color = inst.kind == "raid" and { 1, 0.82, 0 } or nil }
        end
        li:SetItems(items)
        if not cur.inst then
            -- 預設打開冰冠城塞
            for _, inst in ipairs(C.RD_DATA) do if inst.id == 758 then li.selected = inst end end
            li:Draw()
            if li.selected then li.onSelect(li.selected) li:ScrollTo(li.selected) end
        else
            DrawDebuffs()
        end
    end
end

------------------------------------------------------------
-- 點擊施法
------------------------------------------------------------
local function SpellbookItems()
    local t, seen = {}, {}
    for tab = 1, GetNumSpellTabs() do
        local _, _, offset, num = GetSpellTabInfo(tab)
        for s = offset + 1, offset + num do
            local name = GetSpellName(s, BOOKTYPE_SPELL)
            if name and not seen[name] and not IsPassiveSpell(s, BOOKTYPE_SPELL) then
                seen[name] = true
                t[#t + 1] = { name, name, GetSpellTexture(s, BOOKTYPE_SPELL) }
            end
        end
    end
    table.sort(t, function(a, b) return a[1] < b[1] end)
    return t
end
local ACTION_NAME = {}
for _, a in ipairs(C.ACTIONS) do ACTION_NAME[a[1]] = a[2] end

C.pageBuilders.clicks = function(p)
    local list = W.List(p, 330, 400, 22)
    list:SetPoint("TOPLEFT", 0, 0)
    local area = CreateFrame("Frame", nil, p)
    area:SetPoint("TOPLEFT", 345, 0)
    area:SetPoint("BOTTOMRIGHT", 0, 0)
    local cur
    local function Apply()
        if InCombatLockdown() then P.Print("戰鬥中：點擊施法會在脫離戰鬥後套用。") end
        C.ApplyClicksAll()
    end
    local function Desc(b)
        local a = ACTION_NAME[b.action] or b.action
        if b.action == "spell" then a = a .. "：" .. (b.spell or "") end
        if b.action == "macro" then a = a .. "：" .. ((b.macro or ""):gsub("\n", " ")):sub(1, 24) end
        return C.BindText(b) .. "  →  " .. a
    end
    local function Fill()
        local items = {}
        local seen = {}
        for _, b in ipairs(C.db.clicks) do
            local k = (b.mod or "") .. "|" .. b.key
            local dup = seen[k]
            seen[k] = true
            items[#items + 1] = { text = Desc(b) .. (dup and " |cffff4040（重複）|r" or ""), data = b }
        end
        list.selected = cur
        list:SetItems(items)
    end
    local fm = Form(area, 0, 0)
    fm:Add(W.Title(area, "按鍵", 320), 26)
    local cap
    cap = W.Button(area, "", 320, 24, function(self)
        if self.justRecorded then self.justRecorded = nil return end
        if not cur then return end
        self.capturing = true
        self.text:SetText("|cffffff00請按下按鍵／滑鼠鍵／滾輪（可加 Shift／Ctrl／Alt；Esc 取消）|r")
        self:EnableKeyboard(true)
    end)
    fm:Add(cap, 32)
    local function Mods()
        local t = {}
        if IsAltKeyDown() then t[#t + 1] = "alt" end
        if IsControlKeyDown() then t[#t + 1] = "ctrl" end
        if IsShiftKeyDown() then t[#t + 1] = "shift" end
        return table.concat(t, "-")
    end
    local function Stop()
        cap.capturing = nil
        cap:EnableKeyboard(false)
        cap.text:SetText(cur and C.BindText(cur) or "")
    end
    local function Record(key)
        if not cap.capturing or not cur or not key then return end
        cur.mod, cur.key = Mods(), key
        Stop()
        Fill()
        Apply()
    end
    cap:EnableMouseWheel(true)
    cap:EnableKeyboard(false)
    cap:SetScript("OnKeyDown", function(self, key)
        if not self.capturing then return end
        if key == "ESCAPE" then Stop() return end
        if key:find("SHIFT") or key:find("CTRL") or key:find("ALT") then return end
        Record(key)
    end)
    local MB = { LeftButton = "Left", RightButton = "Right", MiddleButton = "Middle", Button4 = "Button4", Button5 = "Button5" }
    cap:SetScript("OnMouseDown", function(self, btn)
        if not self.capturing then return end
        self.justRecorded = true
        Record(MB[btn])
    end)
    cap:SetScript("OnMouseWheel", function(self, d)
        if self.capturing then Record(d > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
    end)
    fm:Add(W.Title(area, "動作", 320), 26)
    local act = W.Dropdown(area, nil, 320, C.ACTIONS, function() return cur and cur.action end, function(v)
        if cur then cur.action = v Fill() Apply() p:Refresh() end
    end)
    fm:Add(act, 28)
    local spLab = W.Text(area, 11, 0.9, 0.9, 0.9)
    spLab:SetText("法術名稱（按 Enter 存；可加等級，例如：快速治療）")
    fm:Add(spLab, 16)
    local spE = W.Edit(area, 200, 20, function(t) if cur then cur.spell = strtrim(t or "") Fill() Apply() end end)
    fm:Add(spE, 26)
    local spDD = W.Dropdown(area, nil, 116, SpellbookItems, function() return cur and cur.spell end, function(v)
        if cur then cur.spell = v spE:SetText(v) Fill() Apply() end
    end)
    spDD:SetPoint("LEFT", spE, "RIGHT", 4, 0)
    spDD.button.text:SetText("從法術書選")
    spDD.Refresh = function(self) self.button.text:SetText("從法術書選") end
    local maLab = W.Text(area, 11, 0.9, 0.9, 0.9)
    maLab:SetText("巨集內容（Ctrl＋Enter 或點別處存；可用 [@mouseover]）")
    fm:Add(maLab, 16)
    local maE = W.Edit(area, 320, 80, function(t) if cur then cur.macro = t Fill() Apply() end end, true)
    fm:Add(maE, 88)
    local bDel = W.Button(area, "刪除這個按鍵", 120, 20, function()
        if not cur then return end
        for n, b in ipairs(C.db.clicks) do if b == cur then table.remove(C.db.clicks, n) break end end
        cur = nil
        Fill()
        Apply()
        p:Refresh()
    end)
    fm:Add(bDel, 30)
    local note = W.Text(area, 11, 0.7, 0.7, 0.7)
    note:SetWidth(320)
    note:SetText("滑鼠指著團隊框架按下設定的鍵，就會對那個人施放。滾輪和鍵盤按鍵只有指著框的時候有效，離開就恢復原本的功能。\n" ..
        "「主要／第二種驅散」會自動用你學會的驅散（例如聖騎士淨化術、牧師驅散魔法）。\n戰鬥中改的會在脫離戰鬥後套用。")
    fm:Add(note, 80)
    list.onSelect = function(b)
        cur = b
        Stop()
        p:Refresh()
    end
    local bAdd = W.Button(p, "新增按鍵", 100, 20, function()
        local b = { mod = "", key = "Middle", action = "spell", spell = "" }
        table.insert(C.db.clicks, b)
        cur = b
        Fill()
        list:ScrollTo(b)
        p:Refresh()
        cap:Click()
    end)
    bAdd:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -6)
    local bReset = W.Button(p, "恢復預設", 100, 20, function()
        C.Confirm("點擊施法恢復預設（左鍵選取、右鍵驅散、Shift＋右鍵第二種驅散、Ctrl＋右鍵選單）？", function()
            C.db.clicks = C.Copy(C.CLICKS)
            cur = nil
            Fill()
            Apply()
            p:Refresh()
        end)
    end)
    bReset:SetPoint("LEFT", bAdd, "RIGHT", 4, 0)
    function p:Refresh()
        Fill()
        if not cur then cur = C.db.clicks[1] list.selected = cur list:Draw() end
        if cur then
            area:Show()
            if not cap.capturing then cap.text:SetText(C.BindText(cur)) end
            act:Refresh()
            spE:SetText(cur.spell or "")
            maE:SetText(cur.macro or "")
            local isSpell, isMacro = cur.action == "spell", cur.action == "macro"
            if isSpell then spLab:Show() spE:Show() spDD:Show() else spLab:Hide() spE:Hide() spDD:Hide() end
            if isMacro then maLab:Show() maE:Show() else maLab:Hide() maE:Hide() end
        else
            area:Hide()
        end
    end
end
end

