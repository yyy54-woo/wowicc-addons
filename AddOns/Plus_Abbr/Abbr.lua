------------------------------------------------------------
-- 縮寫翻譯：聊天頻道裡的英文縮寫和常見用語（副本、首領、職業天賦、組隊、徵人、交易）換成中文
--   後面加 [原]：滑鼠指著顯示原文，點一下把原文印在聊天框
--   只翻「整個字」（俄文、捷克文…字裡的字母不會被拆開亂翻）；物品／技能連結、顏色碼不動
--   種族語言（[通用語] 後面那串亂碼）是遊戲本身打亂的，沒辦法翻，直接略過
--   /dabbr 開關、/dabbr mode 切換「取代／保留英文加註」、/dabbr test 文字 試翻
------------------------------------------------------------
local P = DUIPlus
local T = P.T

do
local AB = P.RegisterModule("abbr", "縮寫翻譯",
    "把聊天裡的英文縮寫和常見用語（ICC25HC、WTS、LFM、SFS、HPAL、MS/OS…）換成中文，[原] 可以看原文。/dabbr", {
        -- replace＝取代；annotate＝保留英文、後面加（中文）（擋對方陣營語言：拆到 Plus_HideForeign）
        defaults = { mode = "replace" },
    })

-- 副本（可以接 10／25 和難度：ICC25HC、TOC10、RS 25 H）
local RAIDS = {
    icc = "冰冠城塞", toc = "十字軍試煉", togc = "大十字軍試煉", tohc = "大十字軍試煉", rs = "晶紅聖所",
    ony = "奧妮克希亞", onyxia = "奧妮克希亞", uld = "奧杜亞", uldu = "奧杜亞", ulduar = "奧杜亞", naxx = "納克薩瑪斯",
    nax = "納克薩瑪斯", naxxramas = "納克薩瑪斯", eoe = "永恆之眼", voa = "亞夏梵穹殿", os = "黑曜聖所", za = "祖阿曼",
}
local DUNGEONS = {
    fos = "眾魂熔爐", pos = "薩倫之淵", hor = "倒影大廳", toc5 = "勇士試煉", hol = "雷光大廳", hos = "石之大廳",
    uk = "俄特加德要塞", up = "俄特加德之巔", cos = "斯坦索姆的抉擇", vh = "紫羅蘭堡", nexus = "奧核之心",
}
local DIFF = { n = "普通", nm = "普通", normal = "普通", h = "英雄", hc = "英雄", heroic = "英雄", xm = "英雄" }

local DICT = {
    -- 組隊、交易
    wts = "出售", wtb = "收購", wtt = "交換", lfg = "找團", lfm = "徵人", flm = "徵人", lf = "找", pst = "密我",
    pm = "私訊", dm = "私訊", msg = "訊息", inv = "邀請", invite = "邀請", need = "需要", needs = "需要", needed = "需要",
    want = "想要", looking = "找", req = "要求", required = "要求", requirement = "要求", must = "必須",
    tank = "坦克", tanks = "坦克", tankes = "坦克", heal = "補師", heals = "補師", healer = "補師", healers = "補師",
    healr = "補師", helers = "補師", healing = "治療", dps = "輸出", mdps = "近戰輸出", rdps = "遠程輸出",
    melee = "近戰", ranged = "遠程", range = "遠程", mt = "主坦", gs = "裝分", ilvl = "裝等", min = "最低",
    minimum = "最低", ach = "成就", achi = "成就", achiv = "成就", achive = "成就", achv = "成就", achiev = "成就",
    achievement = "成就", achievements = "成就", achivment = "成就", exp = "經驗", experience = "經驗",
    experienced = "有經驗", run = "團", runs = "團", raid = "團隊", raids = "團隊", raiding = "開團", pug = "野團",
    gdkp = "金團", grun = "公會團", guildrun = "公會團", fresh = "新團", boe = "裝綁", boes = "裝綁",
    boep = "裝綁＋原始薩鋼", bop = "拾綁", res = "預定", ress = "預定", reserved = "預定", reserve = "預定",
    hr = "硬預定", sr = "軟預定", ms = "主天賦", mainspec = "主天賦", offspec = "副天賦", spec = "天賦", specs = "天賦",
    roll = "擲骰", rolls = "擲骰", loot = "戰利品", gear = "裝備", geared = "裝備好的", gems = "寶石", gem = "寶石",
    enchant = "附魔", enchants = "附魔", ench = "附魔", mount = "坐騎", mounts = "坐騎", title = "稱號",
    carry = "帶打", boost = "代打", boosts = "代打", booster = "代打", service = "服務", services = "服務",
    weekly = "每週", daily = "每日", summon = "召喚", sum = "召喚", buff = "增益", buffs = "增益", debuff = "減益",
    guild = "公會", recruit = "招募", recruits = "招募", recruiting = "招募", members = "成員", member = "成員",
    players = "玩家", player = "玩家", full = "全程", clear = "全通", cleared = "已通", fast = "快速", quick = "快速",
    cheap = "便宜", free = "免費", only = "只要", spot = "名額", spots = "名額", last = "最後", replace = "替補",
    inside = "在本內", outside = "在本外", selling = "出售", sell = "出售", buying = "收購", buy = "收購",
    gold = "金幣", each = "每個", stack = "一組", stacks = "組", bis = "畢業", tmog = "塑形", transmog = "塑形",
    alt = "小號", alts = "小號", main = "主角色", toon = "角色", char = "角色", class = "職業", rl = "團長",
    lead = "團長", ml = "分裝", info = "資訊", more = "更多", link = "連結", lvl = "等級", level = "等級",
    group = "隊伍", grp = "隊伍", party = "隊伍", core = "主力", roster = "名單", apply = "申請", active = "活躍",
    skilled = "熟練", mature = "成熟", everyday = "每天", today = "今天", tonight = "今晚", now = "現在",
    tomorrow = "明天", time = "時間", soon = "快了", ready = "準備好", progress = "進度", cd = "進度", kill = "擊殺",
    kills = "擊殺", boss = "首領", bosses = "首領", trash = "小怪", wipe = "滅團", server = "伺服器",
    rt = "開團時間", st = "伺服器時間", svt = "伺服器時間", msk = "莫斯科時間", rating = "分數", arena = "競技場",
    bg = "戰場", endgame = "頂級進度", knowledge = "知識", mechanics = "機制", good = "好", dual = "雙",
    later = "稍後", tier = "套裝", schedule = "時間表", vibes = "氣氛", serious = "認真",
    -- 代幣、材料、物品
    sfs = "暗影冰晶裂片", ps = "原始薩鋼", primo = "原始薩鋼", eof = "寒冰徽章", eot = "凱旋徽章",
    mark = "標記", marks = "標記", dbw = "死亡使者的意志", orb = "寶珠", orbs = "寶珠", coins = "代幣",
    -- 首領
    lk = "巫妖王", lod = "黎明之光（巫妖王25英雄）", bane = "殞落之王剋星（巫妖王10英雄）", db = "死亡使者",
    dbs = "死亡使者薩魯法爾", saurfang = "薩魯法爾", bql = "血腥女王菈娜薩爾", ldw = "死亡低語女士",
    rf = "腐臉", rotface = "腐臉", ff = "腐腸", festergut = "腐腸", pp = "普崔希德教授", putri = "普崔希德教授",
    putricide = "普崔希德教授", bpc = "血親王議會", vdw = "瓦莉絲瑞雅", valithria = "瓦莉絲瑞雅",
    sindy = "辛德拉苟莎", sindra = "辛德拉苟莎", sindragosa = "辛德拉苟莎", halion = "海萊恩", gunship = "砲艇戰",
    marrowgar = "瑪洛嘉領主", lm = "瑪洛嘉領主",
    vh = "紫羅蘭堡", dala = "達拉然", dalaran = "達拉然", memo = "紀念碑",
    -- 聊天用語
    sry = "抱歉", sorry = "抱歉", ty = "謝謝", thx = "謝謝", tyvm = "非常感謝", yw = "不客氣", np = "沒問題",
    grats = "恭喜", gratz = "恭喜", gz = "恭喜", brb = "馬上回來", afk = "暫離", dc = "斷線", lol = "哈哈",
    lmao = "笑死", cya = "再見", noob = "菜鳥", n00b = "菜鳥", wtf = "搞什麼", omw = "在路上了", asap = "盡快",
    rdy = "準備好", rc = "確認準備",
    -- 團隊裡常喊的
    adds = "小怪", add = "小怪", spread = "散開", rebuff = "補增益", kings = "王者祝福", king = "王者祝福",
    summ = "召喚", port = "傳送", army = "亡靈大軍", grip = "死亡之握", typhoon = "颱風", traps = "陷阱",
    cannon = "砲台", rocket = "火箭背包", disench = "分解", dsac = "神聖犧牲", gp = "小隊",
    dw = "瓦莉絲瑞雅", fg = "腐腸", spore = "孢子", dispell = "驅散", dispel = "驅散",
    -- 職業、天賦（組團常見寫法）
    dk = "死亡騎士", bdk = "血魄DK", fdk = "冰霜DK", udk = "穢邪DK", unh = "穢邪DK", uh = "穢邪DK", unholy = "穢邪",
    pala = "聖騎士", pally = "聖騎士", paladin = "聖騎士", hpal = "神聖騎", hpala = "神聖騎", hpally = "神聖騎",
    ppal = "防騎", ppala = "防騎", ret = "懲戒騎", retri = "懲戒騎", retry = "懲戒騎", retpala = "懲戒騎",
    priest = "牧師", disc = "戒律牧", disco = "戒律牧", hpriest = "神聖牧", sp = "暗影牧", spriest = "暗影牧",
    shadow = "暗影", lock = "術士", warlock = "術士", dlock = "惡魔術", demo = "惡魔術", alock = "痛苦術",
    affli = "痛苦術", aff = "痛苦術", destro = "毀滅術", war = "戰士", warr = "戰士", warrior = "戰士", warior = "戰士",
    fwar = "狂怒戰", fwarr = "狂怒戰", fury = "狂怒戰", awar = "武器戰", arms = "武器戰", pwar = "防戰",
    hunter = "獵人", hunt = "獵人", mm = "射擊獵", bm = "野獸獵", surv = "生存獵", druid = "德魯伊", dudu = "德魯伊",
    rdudu = "恢復德", rdruid = "恢復德", tree = "恢復德", boomie = "平衡德", boomy = "平衡德", bomie = "平衡德",
    bomy = "平衡德", boomkin = "平衡德", moonkin = "平衡德", balance = "平衡", fcat = "貓德", cat = "貓德",
    feral = "野性", bear = "熊坦", rogue = "盜賊", rog = "盜賊", rouge = "盜賊", crogue = "戰鬥賊", combat = "戰鬥",
    mut = "刺殺賊", assa = "刺殺賊", mage = "法師", ttw = "火法", ffb = "霜火法", arcane = "秘法", frost = "冰霜",
    fire = "火焰", shaman = "薩滿", shammy = "薩滿", sham = "薩滿", rsham = "恢復薩", rshaman = "恢復薩",
    rshami = "恢復薩", rshamm = "恢復薩", rshammy = "恢復薩", esham = "元素薩", ele = "元素薩", enh = "增強薩",
    enha = "增強薩", prot = "防護", holy = "神聖", resto = "恢復", blood = "血魄",
    -- 技能、團隊任務
    bl = "嗜血", lust = "嗜血", br = "戰復", brez = "戰復", cr = "戰復", ss = "靈魂石", md = "誤導", tot = "偷天換日",
    sap = "悶棍", cc = "控場", kick = "打斷", aoe = "範圍傷害", aggro = "仇恨", taunt = "嘲諷", rez = "復活",
    gbok = "王者祝福", gbom = "力量祝福", gbow = "智慧祝福", gbos = "庇護祝福", ankh = "復生",
    cts = "法系", sts = "物理", gts = "治療",
    -- 其他語言常見的徵人用字（俄文、保加利亞文拼音、西班牙文…）
    nabor = "招募", igrokov = "玩家", igroki = "玩家", gildiya = "公會", gildiyu = "公會", gildii = "公會", gildija = "公會", opytnih = "有經驗的",
    tursi = "徵求", aktivni = "活躍", igrachi = "玩家", recluta = "招募", reclutando = "招募", jugadores = "玩家",
    buscamos = "徵求", horario = "時間", hledame = "徵求",
}
-- 一般英文單字：只在徵人／交易的訊息裡翻（團隊、說話裡翻了會變成「我們 are almost 全程」這種中英夾雜）
--   徵人／交易＝訊息裡有 LFM、WTS、GDKP、ICC25 這類字；其他時候只翻縮寫、副本、首領、職業、技能
local RECRUIT_ONLY = {}
for w in ([[need needs needed want looking req required requirement must min minimum exp experience experienced
    run runs raid raids raiding fresh reserved reserve spec specs roll rolls loot gear geared gems gem enchant enchants
    mount mounts title carry boost boosts booster service services weekly daily guild recruit recruits recruiting
    members member players player full clear cleared fast quick cheap free only spot spots last replace inside outside
    selling sell buying buy gold each stack stacks alt alts main toon char class lead info more link lvl level group grp
    party core roster apply active skilled mature everyday today tonight now tomorrow time soon ready progress kill kills
    server rating arena knowledge mechanics good dual later tier schedule vibes serious mark marks orb orbs coins combat
    shadow frost fire holy blood balance arcane unholy cat bear tree retry demo hunt sum range healing normal heroic
    up uk cos hor pos nexus memo]]):gmatch("%S+") do RECRUIT_ONLY[w] = true end
-- 在團隊、說話裡意思不一樣的字
local CHATTY = { res = "復活", ress = "復活", cd = "冷卻", stack = "集合", bop = "保護祝福" }
-- 看到這些字就當成徵人／交易訊息
local MARKERS = {}
for w in ([[lfm lfg lf flm wts wtb wtt gdkp pst recruit recruiting recruits boost boosts carry selling buying sell buy
    pug grun guildrun gs boe boep sfs hr sr nabor recluta reclutando buscamos hledame tursi]]):gmatch("%S+") do MARKERS[w] = true end
-- 多個字的說法（不分大小寫）：先換，避免拆成單字翻得很怪
local PHRASES = {
    { "looking for more", "徵人" }, { "looking for", "找" }, { "alt run", "小號團" }, { "full run", "全程" },
    { "soft res", "軟預定" }, { "hard res", "硬預定" }, { "grand crusader", "大十字軍" }, { "light of dawn", "黎明之光" },
    { "send tell", "密我" }, { "w me", "密我" }, { "wis me", "密我" }, { "whis me", "密我" }, { "whisper me", "密我" },
    { "pst for info", "密我詢問" }, { "must have discord", "要有 Discord" }, { "with gems and enchants", "寶石附魔齊全" },
    { "all in", "全員進本" }, { "fly to the raid", "飛到團本" }, { "off tank", "副坦" }, { "last spot", "最後名額" },
    { "high end", "頂級" }, { "end game", "頂級進度" }, { "semi guild run", "半公會團" }, { "semi grun", "半公會團" },
    { "guild run", "公會團" }, { "free roll", "免費擲骰" }, { "vanq mark", "征服者印記" }, { "at least", "至少" },
    { "raid time", "開團時間" }, { "for more info", "詳情" }, { "for info", "詳情" }, { "right now", "現在" },
    { "fish feast", "魚宴" }, { "refreshment table", "法師餐桌" }, { "mage table", "法師餐桌" },
}
-- 這些說法只在徵人／交易訊息裡換
local RECRUIT_PHRASES = { ["looking for more"] = true, ["looking for"] = true, ["all in"] = true, ["fly to the raid"] = true,
    ["last spot"] = true, ["high end"] = true, ["at least"] = true, ["for more info"] = true, ["for info"] = true,
    ["right now"] = true, ["full run"] = true, ["end game"] = true }
local function CI(s)
    return (s:gsub("%a", function(c) return "[" .. c:upper() .. c:lower() .. "]" end):gsub(" ", "%%s+"))
end
for _, p in ipairs(PHRASES) do p[3] = "%f[%w]" .. CI(p[1]) .. "%f[^%w]" end
local WHISPERISH = { wis = true, whis = true, whisp = true, wisp = true, whisme = true, wisme = true }

local function Out(en, zh)
    if AB.db.mode == "annotate" then return en .. "（" .. zh .. "）" end
    return zh
end

-- 一個字（純英數）翻成中文；prev／next 是前後的字（小寫），給需要看前後文的字用
local Word
local function WordAny(low, prev, nxt, recruit)
    local base = low:gsub("'s$", "")
    local code, size, diff = base:match("^(%a+)(%d%d)(%a*)$")
    if code and (RAIDS[code] or DUNGEONS[code]) and (size == "10" or size == "25") and (diff == "" or DIFF[diff]) then
        return (RAIDS[code] or DUNGEONS[code]) .. size .. (DIFF[diff] or "")
    end
    local num, suffix = base:match("^(%d+)(%a+)$")
    if num then
        if suffix == "man" or suffix == "ppl" then return num .. "人" end
        if DIFF[suffix] and suffix ~= "xm" then return num .. DIFF[suffix] end
        return nil
    end
    local w, times = base:match("^(%a+)x(%d+)$")
    if w then
        local zh = Word(w, prev, nxt, recruit)
        return zh and (zh .. "x" .. times)
    end
    local n = base:match("^lf(%d)m$")
    if n then return "缺" .. n .. "人" end
    if base == "n" or base == "h" then
        if prev and (prev:match("^%d+$") or RAIDS[prev] or DUNGEONS[prev]) then return DIFF[base] end
        return nil
    end
    if base == "os" then
        if nxt and nxt:match("^%d") then return RAIDS.os end
        return "副天賦"
    end
    if base == "ot" then
        -- 俄文拼音的 ot（從…起）後面接數字：不是副坦
        if nxt and nxt:match("^%d") then return nil end
        return "副坦"
    end
    if base == "all" then
        if prev and (prev == "need" or prev == "needs" or prev == "lfm" or prev == "lf" or (recruit and prev == "for")) then return "全職業" end
        return recruit and "全部" or nil
    end
    if WHISPERISH[base] then return "密我" end
    if not recruit then
        if CHATTY[base] then return CHATTY[base] end
        if RECRUIT_ONLY[base] then return nil end
    end
    if DIFF[base] and #base > 1 and base ~= "xm" then return DIFF[base] end
    return RAIDS[base] or DUNGEONS[base] or DICT[base]
end
Word = WordAny

-- 徵人／交易訊息：有 LFM、WTS、GDKP、LF2M、ICC25HC 這類字
local function IsRecruit(s)
    local low = s:lower()
    if low:find("looking%s+for") then return true end
    for w in low:gmatch("[%w']+") do
        if MARKERS[w] or w:match("^lf%d+m$") then return true end
        local code, size = w:match("^(%a+)(%d%d)%a*$")
        if code and RAIDS[code] and (size == "10" or size == "25") then return true end
    end
    return false
end

-- 一段純文字：先換多字說法，再逐字翻（只翻純英數的字，含其他語言字母的字整個不動）
local function TranslatePlain(s)
    local hits = 0
    local recruit = IsRecruit(s)
    for _, p in ipairs(PHRASES) do
        if recruit or not RECRUIT_PHRASES[p[1]] then
            local n
            s, n = s:gsub(p[3], function(m) return Out(m, p[2]) end)
            hits = hits + n
        end
    end
    -- 拆成「字」和「中間的東西」：字＝連續的英數和 '
    --   緊貼著外文字母（á、č、俄文…這些是 2 位元組的 UTF-8）的字是外文單字的一部分（hráče 的 hr），不翻
    --   緊貼中文（3 位元組）的照翻：ICC25HC缺補
    local parts = {}
    local pos = 1
    while pos <= #s do
        local a, b = s:find("[%w']+", pos)
        if not a then
            parts[#parts + 1] = { s:sub(pos) }
            break
        end
        if a > pos then parts[#parts + 1] = { s:sub(pos, a - 1) } end
        local nb = s:byte(b + 1)
        local pb, ppb = s:byte(a - 1), s:byte(a - 2)
        local foreign = (nb and nb >= 0xC2 and nb <= 0xDF)
            or (pb and pb >= 0x80 and pb <= 0xBF and ppb and ppb >= 0xC2 and ppb <= 0xDF)
        parts[#parts + 1] = { s:sub(a, b), word = not foreign }
        pos = b + 1
    end
    local words = {}
    for i, p in ipairs(parts) do if p.word then words[#words + 1] = i end end
    local lows = {}
    for k, i in ipairs(words) do lows[k] = parts[i][1]:lower() end   -- 先記原文：前後文要看翻譯前的字
    for k, i in ipairs(words) do
        local p = parts[i]
        local low, prev, nxt = lows[k], lows[k - 1], lows[k + 1]
        local zh = Word(low, prev, nxt, recruit)
        if zh then
            p[1] = Out(p[1], zh)
            hits = hits + 1
        end
    end
    local out = {}
    for _, p in ipairs(parts) do out[#out + 1] = p[1] end
    return table.concat(out), hits
end

-- 整則訊息：連結、顏色碼、材質、團隊標記先換成記號保護起來，翻完再放回去
local function Translate(msg)
    local keep = {}
    local function protect(m) keep[#keep + 1] = m return "\001" .. #keep .. "\002" end
    local s = msg:gsub("|H.-|h.-|h", protect):gsub("|T.-|t", protect):gsub("|c%x%x%x%x%x%x%x%x", protect)
        :gsub("|r", protect):gsub("{.-}", protect)
    local out, hits = TranslatePlain(s)
    if hits == 0 then return nil end
    out = out:gsub("\001(%d+)\002", function(i) return keep[tonumber(i)] end)
    return out
end
AB.Translate = Translate

-- 原文：[原] 連結（最近 300 則）
local originals, nextId = {}, 0
local cache, cacheOrder = {}, {}   -- [行號] = 翻好的文字（同一則訊息每個聊天框都會跑一次，只翻一次）
local function Filter(self, event, msg, author, lang, ...)
    if not P.IsEnabled("abbr") or type(msg) ~= "string" then return false end
    -- 別的種族語言（[通用語] 後面那串）是遊戲打亂的亂碼，翻不了
    if lang and lang ~= "" and GetDefaultLanguage and lang ~= GetDefaultLanguage("player") then return false end
    local lineID = select(8, ...)
    local done = lineID and cache[lineID]
    if done == nil then
        local tr = Translate(msg)
        if tr then
            nextId = nextId + 1
            originals[nextId] = msg
            originals[nextId - 300] = nil
            done = tr .. " |cff888888|Hduipabbr:" .. nextId .. "|h[原]|h|r"
        else
            done = false
        end
        if lineID then
            cache[lineID] = done
            cacheOrder[#cacheOrder + 1] = lineID
            if #cacheOrder > 200 then cache[table.remove(cacheOrder, 1)] = nil end
        end
    end
    if done then return false, done, author, lang, ... end
    return false
end

local function Original(link)
    local id = type(link) == "string" and link:match("^duipabbr:(%d+)$")
    if not id then return nil end
    return originals[tonumber(id)] or "（太舊了，已經不在記錄裡）"
end

local hooked
local function HookLinks()
    if hooked then return end
    hooked = true
    -- 點 [原]：在那個聊天框印出原文
    local orig = SetItemRef
    SetItemRef = function(link, text, button, chatFrame)
        local o = Original(link)
        if o then
            local cf = (chatFrame and chatFrame.AddMessage) and chatFrame or DEFAULT_CHAT_FRAME
            cf:AddMessage("|cffffd100原文：|r" .. o)
            return
        end
        return orig(link, text, button, chatFrame)
    end
    -- 滑鼠指著 [原]：提示框直接顯示原文
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf and cf.HookScript then
            pcall(cf.HookScript, cf, "OnHyperlinkEnter", function(self, link)
                local o = Original(link)
                if not o then return end
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:SetText("原文", 1, 0.82, 0)
                GameTooltip:AddLine(o, 1, 1, 1, true)
                GameTooltip:AddLine("點一下把原文印在聊天框", 0.6, 0.6, 0.6)
                GameTooltip:Show()
            end)
            pcall(cf.HookScript, cf, "OnHyperlinkLeave", function() GameTooltip:Hide() end)
        end
    end
end

-- 擋掉對方陣營的語言：已經拆成獨立插件「隱藏不同陣營發言」（Plus_HideForeign）

local EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_WHISPER", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER", "CHAT_MSG_BATTLEGROUND", "CHAT_MSG_BATTLEGROUND_LEADER" }
local registered
function AB:Enable()
    HookLinks()
    if not registered then
        registered = true
        for _, e in ipairs(EVENTS) do ChatFrame_AddMessageEventFilter(e, Filter) end
    end
end
function AB:Disable() end   -- Filter 本身會檢查有沒有啟用

function AB:OpenButton()
    self.db.mode = (self.db.mode == "replace") and "annotate" or "replace"
    wipe(cache)
    P.Print("縮寫翻譯：" .. (self.db.mode == "replace" and "直接換成中文（後面 [原] 看原文）" or "保留英文，後面加（中文）"))
end

SLASH_DUIPLUSABBR1 = "/dabbr"
SlashCmdList.DUIPLUSABBR = function(msg)
    local cmd = (msg or ""):lower()
    if cmd == "mode" then
        AB:OpenButton()
   elseif cmd:match("^test") then
        local t = (msg or ""):gsub("^%s*[Tt][Ee][Ss][Tt]%s*", "")
        P.Print("翻譯：" .. (Translate(t ~= "" and t or "LFM ICC25HC need ALL, SFS free roll, HPAL RSHAM DISCO, GS 5.8k+ achiv, BOE res, pst") or "（沒有認得的縮寫）"))
    else
        P.SetEnabled("abbr", not P.IsEnabled("abbr"))
        P.Print("縮寫翻譯：" .. (P.IsEnabled("abbr") and "開" or "關") .. "（/dabbr mode 切換「取代／保留英文加註」，/dabbr test 文字 試翻）")
    end
end
end -- 縮寫翻譯結束
