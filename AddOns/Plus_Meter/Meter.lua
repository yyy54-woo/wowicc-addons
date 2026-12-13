------------------------------------------------------------
-- 戰鬥紀錄（參考 Details!）
--   每場戰鬥一段：首領戰會用 DBM 的首領名稱（擊殺／滅團），小怪戰用打最多的怪物命名
--   即時：每個玩家的傷害、DPS、治療、承受傷害、施法次數
--   點玩家：技能佔比（傷害、次數、施放、暴擊、最高）＋輪循（每一個施放的時間、技能、目標）
--   左邊勾怪物（可複選）：只看打這些怪物的傷害、技能與輪循
--   輸出：文字（可複製）、存進 SavedVariables（DUIPlusMeterLog），也能直接送到 /sc 變成序列
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("meter", "戰鬥紀錄",
    "像 Details!：即時傷害／DPS／治療，技能佔比、輪循紀錄，可依怪物篩選，可輸出給 /sc。", {
        defaults = { maxBoss = 50, maxTrash = 5, maxRot = 600, follow = true, bossOnly = false },
    })

local band = bit.band
local GROUP = 0x00000007         -- 自己／小隊／團隊
local T_PLAYER = 0x00000400
local MELEE = "近戰攻擊"
local MELEE_ID = 6603

local segs = {}                  -- 段落（1＝最新）
local cur                        -- 進行中的段落
local petOwner, classOf, specOf = {}, {}, {}

-- 每個職業三系天賦的圖示（依天賦頁順序）
local SPEC_ICONS = {
    WARRIOR = { "Ability_Rogue_Eviscerate", "Ability_Warrior_InnerRage", "INV_Shield_06" },
    PALADIN = { "Spell_Holy_HolyBolt", "Spell_Holy_DevotionAura", "Spell_Holy_AuraOfLight" },
    HUNTER = { "Ability_Hunter_BeastTaming", "Ability_Marksmanship", "Ability_Hunter_SwiftStrike" },
    ROGUE = { "Ability_Rogue_Eviscerate", "Ability_BackStab", "Ability_Stealth" },
    PRIEST = { "Spell_Holy_WordFortitude", "Spell_Holy_GuardianSpirit", "Spell_Shadow_ShadowWordPain" },
    DEATHKNIGHT = { "Spell_Deathknight_BloodPresence", "Spell_Deathknight_FrostPresence", "Spell_Deathknight_UnholyPresence" },
    SHAMAN = { "Spell_Nature_Lightning", "Spell_Nature_LightningShield", "Spell_Nature_MagicImmunity" },
    MAGE = { "Spell_Holy_MagicalSentry", "Spell_Fire_FireBolt02", "Spell_Frost_FrostBolt02" },
    WARLOCK = { "Spell_Shadow_DeathCoil", "Spell_Shadow_Metamorphosis", "Spell_Shadow_RainOfFire" },
    DRUID = { "Spell_Nature_StarFall", "Ability_Racial_BearForm", "Spell_Nature_HealingTouch" },
}
local LGT = LibStub and LibStub("LibGroupTalents-1.0", true)
local function MaxTab(a, b, c)
    if (a or 0) + (b or 0) + (c or 0) == 0 then return nil end
    if b > a and b >= c then return 2 end
    if c > a and c > b then return 3 end
    return 1
end
-- 詳細天賦：三系名稱與點數、每個點了的天賦（名稱 點數/最高）、天賦字串（每格點數，三系用 - 分開）
--   自己直接讀；隊友要等 LibGroupTalents 查到（DBM 內附，會自動跟隊友的 DBM 交換或觀察）
local talentsOf = {}
local function ScanTalents(unit)
    local name = UnitName(unit)
    if not name then return end
    local isMe = UnitIsUnit(unit, "player")
    if not isMe and not LGT then return end
    local tabs, list, parts, total = {}, {}, {}, 0
    for tab = 1, 3 do
        local tname, pts, _
        if isMe then tname, _, pts = GetTalentTabInfo(tab) else tname, _, pts = LGT:GetTalentTabInfo(unit, tab) end
        if not tname then return end
        tabs[tab] = { tname, pts or 0 }
        total = total + (pts or 0)
        local n
        if isMe then n = GetNumTalents(tab) or 0 else n = LGT:GetNumTalents(unit, tab) or 0 end
        local digits = {}
        for i = 1, n do
            local tn, tier, col, rank, maxRank
            if isMe then
                tn, _, tier, col, rank, maxRank = GetTalentInfo(tab, i)
            else
                tn, _, tier, col, rank, maxRank = LGT:GetTalentInfo(unit, tab, i)
            end
            digits[i] = rank or 0
            if tn and (rank or 0) > 0 then list[#list + 1] = { tab, tier or 0, col or 0, tn, rank, maxRank or rank } end
        end
        parts[tab] = table.concat(digits)
    end
    if total == 0 then return end
    table.sort(list, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    local main = 1
    if tabs[2][2] > tabs[main][2] then main = 2 end
    if tabs[3][2] > tabs[main][2] then main = 3 end
    local t = { tabs = tabs, main = main, spec = tabs[main][1], str = table.concat(parts, "-"),
        points = format("%d/%d/%d", tabs[1][2], tabs[2][2], tabs[3][2]), list = {} }
    for _, e in ipairs(list) do t.list[#t.list + 1] = { e[1], e[4], e[5], e[6] } end
    talentsOf[name] = t
    specOf[name] = main
    if cur and cur.players[name] then
        cur.players[name].talents = t
        cur.players[name].spec = main
    end
end

-- 玩家的主天賦（1～3），自己直接讀，隊友用 LibGroupTalents（DBM 內附）
local function ScanSpec(unit)
    local name = UnitName(unit)
    if not name then return end
    local tab
    if UnitIsUnit(unit, "player") then
        local p = {}
        for t = 1, 3 do p[t] = select(3, GetTalentTabInfo(t)) or 0 end
        tab = MaxTab(p[1], p[2], p[3])
    elseif LGT then
        local _, c1, c2, c3 = LGT:GetUnitTalentSpec(unit)
        tab = MaxTab(c1, c2, c3)
    end
    if tab then specOf[name] = tab end
    if not talentsOf[name] then ScanTalents(unit) end
end
local view = { seg = 1, mode = "dmg", player = nil, tab = "spells", sel = {}, offBars = 0, offMobs = 0, offDetail = 0 }

------------------------------------------------------------
-- 小工具
------------------------------------------------------------
local function Num(v)
    v = v or 0
    if v >= 1000000 then return format("%.2fM", v / 1000000) end
    if v >= 1000 then return format("%.1fk", v / 1000) end
    return format("%d", v)
end
local function Clock(s)
    s = s or 0
    return format("%d:%02d", math.floor(s / 60), math.floor(s % 60))
end
local function ClassColor(cls)
    local c = cls and RAID_CLASS_COLORS[cls]
    if c then return c.r, c.g, c.b end
    return 0.6, 0.6, 0.6
end
local function ClassName(cls)
    return cls and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls] or cls or "?"
end
local function SpellIcon(id)
    if id == MELEE_ID then return "Interface\\Icons\\INV_Sword_04" end
    local _, _, icon = GetSpellInfo(id or 0)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

------------------------------------------------------------
-- 隊伍成員與寵物
------------------------------------------------------------
local unitOf = {}   -- 名字 → 單位（死亡回溯讀血量用）
local function ScanRoster()
    wipe(unitOf)
    local function add(u, pu)
        if not UnitExists(u) then return end
        local n = UnitName(u)
        unitOf[n] = u
        local _, c = UnitClass(u)
        classOf[n] = c
        ScanSpec(u)
        if pu and UnitExists(pu) then petOwner[UnitGUID(pu)] = n end
    end
    add("player", "pet")
    for i = 1, GetNumPartyMembers() do add("party" .. i, "partypet" .. i) end
    for i = 1, GetNumRaidMembers() do add("raid" .. i, "raidpet" .. i) end
end

-- 回傳：玩家名字、是不是寵物
local function Actor(guid, name, flags)
    if not flags or band(flags, GROUP) == 0 then return nil end
    if band(flags, T_PLAYER) ~= 0 then return name, false end
    local o = petOwner[guid]
    if o then return o, true end
end

local function AnyoneInCombat()
    if UnitAffectingCombat("player") then return true end
    for i = 1, GetNumRaidMembers() do if UnitAffectingCombat("raid" .. i) then return true end end
    for i = 1, GetNumPartyMembers() do if UnitAffectingCombat("party" .. i) then return true end end
    return false
end

------------------------------------------------------------
-- 段落
------------------------------------------------------------
-- 整場副本：在副本裡的每一場戰鬥同時記一份到「整場」（離開副本或換副本就換新的一份）
local overall
-- 太多就刪最舊的：首領戰、小怪戰、整場副本各算各的（首領 50 份、小怪 5 份、整場 5 份）
local function Kind(s) return s.overall and "overall" or (s.boss and "boss" or "trash") end
local function TrimSegs()
    local max = { boss = M.db.maxBoss or 50, trash = M.db.maxTrash or 5, overall = 5 }
    local n = { boss = 0, trash = 0, overall = 0 }
    for _, s in ipairs(segs) do local k = Kind(s) n[k] = n[k] + 1 end
    local removed
    for i = #segs, 1, -1 do
        local s = segs[i]
        local k = Kind(s)
        if n[k] > max[k] and s ~= overall and s ~= cur then
            table.remove(segs, i)
            n[k] = n[k] - 1
            removed = true
            if view.seg and view.seg > i then view.seg = view.seg - 1 elseif view.seg == i then view.seg = 1 wipe(view.sel) end
        end
    end
    return removed
end

local function NewSeg(bossName)
    local inInst, itype = IsInInstance()
    if inInst and (itype == "party" or itype == "raid") then
        local zone = GetRealZoneText()
        if not overall or overall.zone ~= zone then
            overall = { name = "整場：" .. (zone or "副本"), overall = true, date = date("%m/%d %H:%M"), ts = time(), zone = zone,
                me = UnitName("player"), realm = GetRealmName(), dur = 0, fights = 0, players = {}, mobs = {}, live = true }
            overall.t0 = GetTime()
            table.insert(segs, 1, overall)
        end
        overall.fights = (overall.fights or 0) + 1
    else
        if overall then overall.live = false end
        overall = nil
    end
    cur = {
        name = bossName or "戰鬥中…", boss = bossName, date = date("%m/%d %H:%M"), ts = time(), zone = GetRealZoneText(),
        me = UnitName("player"), realm = GetRealmName(),
        dur = 0, players = {}, mobs = {}, live = true,
    }
    cur.t0 = GetTime()
    table.insert(segs, 1, cur)
    if M.db.follow or view.seg == 1 then
        view.seg = 1
        view.archived = nil   -- 正在看封存的話，開打時切回目前的戰鬥
        wipe(view.sel)
    elseif view.seg then
        view.seg = view.seg + 1
    end
    TrimSegs()
    ScanRoster()
end

-- 沒有 DBM（或 DBM 沒有這隻首領的模組）時：看到首領單位（boss1～4）或骷髏等級的怪就算首領戰
local BOSS_UNITS = { "target", "focus", "targettarget" }
local function BossNow()
    for i = 1, 4 do
        local u = "boss" .. i
        if UnitExists(u) and not UnitIsDead(u) then
            local n = UnitName(u)
            if n then return n end
        end
    end
    for _, u in ipairs(BOSS_UNITS) do
        if UnitExists(u) and UnitClassification(u) == "worldboss" and UnitCanAttack("player", u) and UnitAffectingCombat(u) then
            local n = UnitName(u)
            if n then return n end
        end
    end
end
local function DetectBoss()
    if not cur or cur.boss or cur.overall then return end
    local n = BossNow()
    if n then cur.name, cur.boss = n, n end
end
-- 「只記首領戰」：小怪戰不開新的一段，看到首領才開始記
local function StartSeg()
    if not M.db.bossOnly then NewSeg() return end
    local n = BossNow()
    if n then NewSeg(n) end
end

local function EndSeg(result)
    if not cur then return end
    cur.live = false
    cur.dur = GetTime() - cur.t0
    if result then cur.result = result end
    if not cur.boss and M.db.bossOnly then
        -- 只記首領戰：這段最後沒認出首領，整段丟掉（整場副本也不算這一場）
        for i, s in ipairs(segs) do if s == cur then table.remove(segs, i) break end end
        if overall and cur ~= overall then overall.fights = math.max(0, (overall.fights or 1) - 1) end
        cur = nil
        M:Refresh()
        return
    end
    if overall and cur ~= overall then overall.dur = (overall.dur or 0) + cur.dur end
    if not cur.boss then
        local best, bv = nil, 0
        for mob, v in pairs(cur.mobs) do if v > bv then best, bv = mob, v end end
        cur.name = best or "戰鬥"
        -- 太短又沒什麼傷害的就丟掉
        if cur.dur < 3 and bv < 1000 then
            for i, s in ipairs(segs) do if s == cur then table.remove(segs, i) break end end
        end
    end
    cur = nil
    TrimSegs() -- 開打後才知道是首領戰的，結束時再依種類整理一次
    M:Refresh()
end

local function GetP(name)
    local p = cur.players[name]
    if not p then
        p = { class = classOf[name], dmg = 0, heal = 0, over = 0, taken = 0, casts = 0,
            interrupts = 0, dispels = 0, deaths = 0,
            spells = {}, heals = {}, takenS = {}, targets = {}, rot = {}, intS = {}, dispS = {}, deathList = {} }
        cur.players[name] = p
    end
    if not p.class then p.class = classOf[name] end
    if not p.spec then p.spec = specOf[name] end
    if not p.talents then p.talents = talentsOf[name] end
    return p
end

-- 天賦摘要：「冰霜 0/53/18」
local function TalentText(p)
    local t = p and p.talents
    if not t then return nil end
    return t.spec .. " " .. t.points
end

-- 玩家的天賦圖示（還不知道天賦時用職業圖示）
local function PlayerIcon(name, p)
    local tab = p.spec or specOf[name]
    local list = p.class and SPEC_ICONS[p.class]
    if tab and list then return "Interface\\Icons\\" .. list[tab], 0.07, 0.93, 0.07, 0.93 end
    local co = p.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[p.class]
    if co then return "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes", unpack(co) end
    return "Interface\\Icons\\INV_Misc_QuestionMark", 0.07, 0.93, 0.07, 0.93
end

local function Stat(tbl, key, id)
    local s = tbl[key]
    if not s then
        s = { id = id, dmg = 0, hits = 0, crit = 0, max = 0, casts = 0 }
        tbl[key] = s
    end
    return s
end

------------------------------------------------------------
-- 戰鬥紀錄解析
------------------------------------------------------------
local function Damage(src, isPet, dst, id, spell, amount, crit)
    local p = GetP(src)
    local key = isPet and (spell .. "（寵物）") or spell
    p.dmg = p.dmg + amount
    local s = Stat(p.spells, key, id)
    s.dmg = s.dmg + amount
    s.hits = s.hits + 1
    if crit then s.crit = s.crit + 1 end
    if amount > s.max then s.max = amount end
    if dst then
        local t = p.targets[dst]
        if not t then
            t = { dmg = 0, spells = {} }
            p.targets[dst] = t
        end
        t.dmg = t.dmg + amount
        local ts = Stat(t.spells, key, id)
        ts.dmg = ts.dmg + amount
        ts.hits = ts.hits + 1
        if crit then ts.crit = ts.crit + 1 end
        if amount > ts.max then ts.max = amount end
        cur.mobs[dst] = (cur.mobs[dst] or 0) + amount
    end
end

local function Taken(dst, spell, amount, src)
    local p = GetP(dst)
    p.taken = p.taken + amount
    p.takenS[spell] = (p.takenS[spell] or 0) + amount
    p.lastHit = p.lastHit or {}
    p.lastHit[1], p.lastHit[2], p.lastHit[3] = spell, src or "?", amount
end

local function Count(src, field, listField, spell)
    local p = GetP(src)
    p[field] = (p[field] or 0) + 1
    p[listField] = p[listField] or {}
    p[listField][spell] = (p[listField][spell] or 0) + 1
end

local function Heal(src, isPet, id, spell, amount, over, crit)
    local p = GetP(src)
    local key = isPet and (spell .. "（寵物）") or spell
    local eff = amount - (over or 0)
    p.heal = p.heal + eff
    p.over = p.over + (over or 0)
    local h = p.heals[key]
    if not h then
        h = { id = id, dmg = 0, over = 0, hits = 0, crit = 0, max = 0, casts = 0 }
        p.heals[key] = h
    end
    h.dmg = h.dmg + eff
    h.over = h.over + (over or 0)
    h.hits = h.hits + 1
    if crit then h.crit = h.crit + 1 end
    if eff > h.max then h.max = eff end
end

local function Cast(src, isPet, id, spell, dst, dstHostile)
    local p = GetP(src)
    local key = isPet and (spell .. "（寵物）") or spell
    p.casts = p.casts + 1
    local s = Stat(p.spells, key, id)
    s.casts = s.casts + 1
    if p.heals[key] then p.heals[key].casts = p.heals[key].casts + 1 end
    if dst and dstHostile then
        local t = p.targets[dst]
        if not t then
            t = { dmg = 0, spells = {} }
            p.targets[dst] = t
        end
        local ts = Stat(t.spells, key, id)
        ts.casts = ts.casts + 1
    end
    if not isPet and #p.rot < (M.db.maxRot or 1000) then
        p.rot[#p.rot + 1] = { math.floor((GetTime() - cur.t0) * 10 + 0.5) / 10, id, dst or "", dstHostile and 1 or 0, spell }
    end
end

local ev = CreateFrame("Frame")
local function OnCLEU_Seg(timestamp, sub, sGUID, sName, sFlags, dGUID, dName, dFlags, ...)
    if sub == "SPELL_SUMMON" then
        local owner = Actor(sGUID, sName, sFlags)
        if owner and dGUID then petOwner[dGUID] = owner end
        return
    end
    local src, srcPet = Actor(sGUID, sName, sFlags)
    local dstIsGroup = dFlags and band(dFlags, GROUP) ~= 0
    local dstPlayer = dstIsGroup and band(dFlags, T_PLAYER) ~= 0
    local isDmg = sub == "SWING_DAMAGE" or sub == "SPELL_DAMAGE" or sub == "SPELL_PERIODIC_DAMAGE"
        or sub == "RANGE_DAMAGE" or sub == "DAMAGE_SHIELD" or sub == "DAMAGE_SPLIT"
    if isDmg then
        -- 隊伍打敵人、或敵人打隊伍時開始一段戰鬥
        if (src and not dstIsGroup) or (dstPlayer and not (sFlags and band(sFlags, GROUP) ~= 0)) then
            if not cur then StartSeg() end
        end
        if not cur then return end
        local id, spell, amount, crit
        if sub == "SWING_DAMAGE" then
            local a, _, _, _, _, _, c = ...
            id, spell, amount, crit = MELEE_ID, MELEE, a, c
        else
            local sid, sname, _, a, _, _, _, _, _, c = ...
            id, spell, amount, crit = sid, sname, a, c
        end
        amount = amount or 0
        if src and not dstIsGroup then Damage(src, srcPet, dName or "?", id, spell or "?", amount, crit) end
        if dstPlayer then Taken(dName, spell or "?", amount, sName) end
    elseif not cur then
        return
    elseif sub == "SPELL_HEAL" or sub == "SPELL_PERIODIC_HEAL" then
        if src then
            local id, spell, _, amount, over, _, crit = ...
            Heal(src, srcPet, id, spell or "?", amount or 0, over, crit)
        end
    elseif sub == "SPELL_CAST_SUCCESS" then
        -- 玩家的施法改由 UNIT_SPELLCAST_SUCCEEDED 記（讀條法術 3.3.5 常常不會有這個事件）；這裡只記寵物的
        if src and srcPet then
            local id, spell = ...
            local hostile = dName and dFlags and band(dFlags, GROUP) == 0 and band(dFlags, 0x00000060) ~= 0
            Cast(src, srcPet, id, spell or "?", dName, hostile)
        end
    elseif sub == "SPELL_INTERRUPT" then
        -- 打斷：記被打斷的法術
        if src then
            local _, _, _, _, extraName = ...
            Count(src, "interrupts", "intS", extraName or "?")
        end
    elseif sub == "SPELL_DISPEL" or sub == "SPELL_STOLEN" then
        -- 驅散／竊取：記被驅散的光環
        if src then
            local _, _, _, _, extraName = ...
            Count(src, "dispels", "dispS", extraName or "?")
        end
    elseif sub == "UNIT_DIED" then
        if dName and dFlags and band(dFlags, GROUP) ~= 0 and band(dFlags, T_PLAYER) ~= 0 then
            local p = GetP(dName)
            p.deaths = (p.deaths or 0) + 1
            p.deathList = p.deathList or {}
            local h = p.lastHit
            p.deathList[#p.deathList + 1] = { math.floor((GetTime() - cur.t0) * 10 + 0.5) / 10,
                h and h[1] or "?", h and h[2] or "?", h and h[3] or 0, recap = M.lastRecap and M.lastRecap[dName] }
            p.lastHit = nil
        end
    end
end

------------------------------------------------------------
-- 死亡回溯：每個隊友最近的「受到傷害／治療／未命中／保命技能」，死掉時從「上一次滿血」那一刻擷取到死亡
------------------------------------------------------------
local DEF_IDS = { 871, 12975, 55694, 23920, 2565, 45438, 66, 642, 498, 1022, 6940, 64205, 31821, 22812, 61336, 22842,
    33206, 47788, 47585, 17, 48792, 48707, 51052, 55233, 51271, 49222, 48982, 5277, 31224, 1856, 19263, 5384, 30823,
    20594, 58984, 19236, 6229, 543, 6143, 11426, 1463, 66233, 70940, 50461, 63560, 29842 }
local DEF = {}
for _, id in ipairs(DEF_IDS) do local n = GetSpellInfo(id) if n then DEF[n] = true end end
local buf = {}
M.lastRecap = {}
local function HP(name)
    local u = unitOf[name]
    if u and UnitExists(u) and UnitName(u) == name then
        local m = UnitHealthMax(u)
        if m and m > 0 then return UnitHealth(u) / m end
    end
end
local function Rec(name, e)
    local b = buf[name]
    if not b then b = {} buf[name] = b end
    e.t = GetTime()
    e.hp = HP(name)
    b[#b + 1] = e
    while #b > 120 or (b[1] and e.t - b[1].t > 90) do table.remove(b, 1) end
end
local function Recap(sub, sName, sFlags, dName, dFlags, ...)
    if not (dName and dFlags and band(dFlags, GROUP) ~= 0 and band(dFlags, T_PLAYER) ~= 0) then return end
    if sub == "SWING_DAMAGE" then
        local a, ok = ...
        Rec(dName, { k = "dmg", spell = MELEE, id = MELEE_ID, src = sName, amt = a or 0, ok = ok })
    elseif sub == "SPELL_DAMAGE" or sub == "SPELL_PERIODIC_DAMAGE" or sub == "RANGE_DAMAGE" or sub == "DAMAGE_SHIELD" or sub == "DAMAGE_SPLIT" then
        local id, spell, _, a, ok = ...
        Rec(dName, { k = "dmg", spell = spell, id = id, src = sName, amt = a or 0, ok = ok })
    elseif sub == "ENVIRONMENTAL_DAMAGE" then
        local etype, a = ...
        Rec(dName, { k = "dmg", spell = tostring(etype), src = "環境", amt = a or 0 })
    elseif sub == "SWING_MISSED" then
        local mtype, a = ...
        Rec(dName, { k = "miss", spell = MELEE, id = MELEE_ID, src = sName, miss = mtype, amt = a })
    elseif sub == "SPELL_MISSED" or sub == "SPELL_PERIODIC_MISSED" or sub == "RANGE_MISSED" then
        local id, spell, _, mtype, a = ...
        Rec(dName, { k = "miss", spell = spell, id = id, src = sName, miss = mtype, amt = a })
    elseif sub == "SPELL_HEAL" or sub == "SPELL_PERIODIC_HEAL" then
        local id, spell, _, a, over = ...
        Rec(dName, { k = "heal", spell = spell, id = id, src = sName, amt = a or 0, ok = over })
    elseif sub == "SPELL_AURA_APPLIED" then
        local id, spell = ...
        if spell and DEF[spell] then Rec(dName, { k = "def", spell = spell, id = id, src = sName }) end
    elseif sub == "UNIT_DIED" then
        local b = buf[dName] or {}
        local now = GetTime()
        -- 往回找「上一次滿血」：從那一刻開始到死亡
        local start = math.max(1, #b - 40)
        for i = #b, 1, -1 do
            if b[i].hp and b[i].hp >= 0.995 then start = i break end
        end
        local out = {}
        for i = start, #b do
            local e = b[i]
            out[#out + 1] = { dt = math.floor((e.t - now) * 10 + 0.5) / 10, k = e.k, spell = e.spell, id = e.id, src = e.src,
                amt = e.amt, ok = e.ok, miss = e.miss, hp = e.hp }
        end
        M.lastRecap[dName] = out
        buf[dName] = nil
    end
end

-- 技能名稱 → 編號（UNIT_SPELLCAST_SUCCEEDED 只給名稱；圖示、說明要用編號）
local nameId = {}
local function OnCLEU(timestamp, sub, sGUID, sName, sFlags, dGUID, dName, dFlags, ...)
    if sub ~= "SWING_DAMAGE" and sub ~= "SWING_MISSED" and sub ~= "UNIT_DIED" then
        local id, name = ...
        if type(id) == "number" and type(name) == "string" and sFlags and band(sFlags, GROUP) ~= 0 then nameId[name] = id end
    end
    Recap(sub, sName, sFlags, dName, dFlags, ...)
    OnCLEU_Seg(timestamp, sub, sGUID, sName, sFlags, dGUID, dName, dFlags, ...)
    -- 整場副本：同一筆再記一次到整場
    if overall and cur and cur ~= overall and sub ~= "SPELL_SUMMON" then
        local saved = cur
        cur = overall
        OnCLEU_Seg(timestamp, sub, sGUID, sName, sFlags, dGUID, dName, dFlags, ...)
        cur = saved
    end
end

-- 隊伍成員的施法成功（含讀條法術、引導、瞬發）→ 施法次數＋輪循
--   團隊裡只用 raidN（同一個人也會從 player／partyN 各來一次）
local function GroupUnitOK(u)
    if GetNumRaidMembers() > 0 then return u:match("^raid%d+$") ~= nil end
    return u == "player" or u:match("^party%d$") ~= nil
end
local function OnUnitCast(unit, spell)
    if not cur or not unit or not spell or not GroupUnitOK(unit) then return end
    local name = UnitName(unit)
    if not name then return end
    local id = nameId[spell]
    if not id then
        local link = GetSpellLink(spell)
        id = link and tonumber(link:match("spell:(%d+)"))
    end
    local tu = unit .. "target"
    local dst = UnitExists(tu) and UnitName(tu) or nil
    local hostile = dst and UnitCanAttack(unit, tu) and true or false
    Cast(name, false, id or 0, spell, dst, hostile)
    if overall and cur ~= overall then
        local saved = cur
        cur = overall
        Cast(name, false, id or 0, spell, dst, hostile)
        cur = saved
    end
end

ev:SetScript("OnEvent", function(self, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        OnUnitCast(...)
        return
    end
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        OnCLEU(...)
    elseif event == "PLAYER_TALENT_UPDATE" then
        ScanTalents("player")
        ScanSpec("player")
    elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" or event == "UNIT_PET" then
        ScanRoster()
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- 離開副本或換到別的副本：整場副本那一份結束
        if overall and (not IsInInstance() or overall.zone ~= GetRealZoneText()) then
            overall.live = false
            overall = nil
        end
        -- 重新載入／斷線重上：3 小時內同一個副本的「整場」接著記
        if not overall and IsInInstance() then
            local zone = GetRealZoneText()
            for _, s in ipairs(segs) do
                if s.overall and s.zone == zone and time() - (s.ts or 0) < 3 * 3600 then
                    overall = s
                    s.live = true
                    break
                end
            end
        end
    end
end)

-- 每秒：更新時間、判斷戰鬥結束、畫面即時更新
local tick, idle = 0, 0
ev:SetScript("OnUpdate", function(self, el)
    tick = tick + el
    if tick < 0.5 then return end
    tick = 0
    if not cur and M.db.bossOnly and AnyoneInCombat() then StartSeg() end
    if cur then
        cur.dur = GetTime() - cur.t0
        DetectBoss()
        if AnyoneInCombat() then idle = 0 else idle = idle + 1 end
        if idle >= 4 and not cur.dbmLive then EndSeg() end
    end
    if M.win and M.win:IsShown() then M:Refresh() end
    if M.RefreshBars then M:RefreshBars() end
end)

-- DBM：首領開打／擊殺／滅團
local function HookDBM()
    if not DBM or not DBM.RegisterCallback or M.dbmHooked then return end
    M.dbmHooked = true
    local function ModName(mod)
        return mod and (mod.localization and mod.localization.general and mod.localization.general.name or mod.id) or "首領"
    end
    DBM:RegisterCallback("DBM_Pull", function(event, mod)
        local name = ModName(mod)
        if cur and GetTime() - cur.t0 < 10 then
            cur.name, cur.boss = name, name
        else
            if cur then EndSeg() end
            NewSeg(name)
        end
        cur.dbmLive = true
    end)
    DBM:RegisterCallback("DBM_Kill", function(event, mod)
        if cur then
            cur.dbmLive = nil
            EndSeg("擊殺")
        end
    end)
    DBM:RegisterCallback("DBM_Wipe", function(event, mod)
        if cur then
            cur.dbmLive = nil
            EndSeg("滅團")
        end
    end)
end

------------------------------------------------------------
-- 依怪物篩選後的數值
------------------------------------------------------------
local function Filtered() return next(view.sel) ~= nil end

local function PlayerValue(p, mode)
    if mode == "heal" then return p.heal end
    if mode == "taken" then return p.taken end
    if mode == "interrupts" or mode == "dispels" or mode == "deaths" then return p[mode] or 0 end
    if mode == "casts" then
        if not Filtered() then return p.casts end
        local n = 0
        for _, r in ipairs(p.rot) do if view.sel[r[3]] or r[4] == 0 then n = n + 1 end end
        return n
    end
    if not Filtered() then return p.dmg end
    local s = 0
    for mob in pairs(view.sel) do
        local t = p.targets[mob]
        if t then s = s + t.dmg end
    end
    return s
end

local function PlayerSpells(p, mode)
    if mode == "heal" then return p.heals end
    local countList = (mode == "taken" and p.takenS) or (mode == "interrupts" and p.intS) or (mode == "dispels" and p.dispS)
    if countList or mode == "taken" or mode == "interrupts" or mode == "dispels" then
        local out = {}
        for k, v in pairs(countList or {}) do out[k] = { dmg = v, hits = 0, crit = 0, max = 0, casts = 0 } end
        return out
    end
    if mode == "deaths" then
        -- 死亡：每次死亡一列（「時間 被誰的什麼技能打死」）
        local out = {}
        for i, d in ipairs(p.deathList or {}) do
            -- dmg 用遞減的數字，排序後維持死亡先後順序
            out[format("%d. %d:%04.1f 被 %s 的 %s 打死（%s）%s", i, math.floor(d[1] / 60), d[1] % 60, d[3], d[2], Num(d[4]),
                d.recap and "  |cff66ccff點一下看死亡回溯|r" or "")] =
                { dmg = 1000 - i, hits = 0, crit = 0, max = 0, casts = 0, death = d }
        end
        return out
    end
    if not Filtered() then return p.spells end
    local out = {}
    for mob in pairs(view.sel) do
        local t = p.targets[mob]
        if t then
            for k, v in pairs(t.spells) do
                local o = out[k]
                if not o then
                    o = { id = v.id, dmg = 0, hits = 0, crit = 0, max = 0, casts = 0 }
                    out[k] = o
                end
                o.dmg = o.dmg + v.dmg
                o.hits = o.hits + v.hits
                o.crit = o.crit + v.crit
                o.casts = o.casts + (v.casts or 0)
                if v.max > o.max then o.max = v.max end
            end
        end
    end
    return out
end

local function PlayerRotation(p)
    if not Filtered() then return p.rot end
    local out = {}
    for _, r in ipairs(p.rot) do
        if view.sel[r[3]] or r[4] == 0 then out[#out + 1] = r end
    end
    return out
end

local function SortedPlayers(seg, mode)
    local list = {}
    for name, p in pairs(seg.players) do
        local v = PlayerValue(p, mode)
        if v > 0 then list[#list + 1] = { name = name, p = p, v = v } end
    end
    table.sort(list, function(a, b) return a.v > b.v end)
    return list
end

local function SortedSpells(spells, mode)
    local list = {}
    for k, s in pairs(spells) do
        local v = (mode == "casts") and s.casts or s.dmg
        if v > 0 then list[#list + 1] = { name = k, s = s, v = v } end
    end
    table.sort(list, function(a, b) return a.v > b.v end)
    return list
end

------------------------------------------------------------
-- 輸出
------------------------------------------------------------
local MODE_NAME = { dmg = "傷害", heal = "治療", taken = "承受傷害", casts = "施法次數",
    interrupts = "打斷次數", dispels = "驅散次數", deaths = "死亡次數" }
local MODES = { "dmg", "heal", "taken", "casts", "interrupts", "dispels", "deaths" }
local COUNT_MODE = { casts = true, interrupts = true, dispels = true, deaths = true }

local function SegTitle(seg)
    if not seg then return "沒有紀錄" end
    if seg.overall then
        return "|cff66ccff[整場副本]|r " .. (seg.name or "?") .. "（" .. (seg.fights or 0) .. " 場戰鬥）  " .. Clock(seg.dur)
    end
    local tag = seg.live and "|cff33ff33[進行中]|r " or (seg.result == "擊殺" and "|cffffd100[擊殺]|r ")
        or (seg.result == "滅團" and "|cffff4444[滅團]|r ") or (seg.boss and "" or "|cff888888[小怪]|r ")
    return tag .. (seg.name or "?") .. "  " .. Clock(seg.dur)
end

-- 目前畫面上的戰鬥：正在看封存的那一場就是它，不然是一般紀錄的第 view.seg 場
local function CurSeg() return view.archived or segs[view.seg] end

local function MobFilterText(seg)
    if not Filtered() then return "全部" end
    local t = {}
    for mob in pairs(view.sel) do t[#t + 1] = mob end
    table.sort(t)
    return table.concat(t, "、")
end

function M:ExportPlayer(seg, name, lines)
    local p = seg.players[name]
    if not p then return end
    local dur = math.max(seg.dur or 1, 1)
    local dmg, heal = PlayerValue(p, "dmg"), p.heal
    lines[#lines + 1] = format("==== %s（%s%s）  傷害 %s  DPS %s  治療 %s  HPS %s  施放 %d ====", name, ClassName(p.class),
        TalentText(p) and ("-" .. TalentText(p)) or "", Num(dmg), Num(dmg / dur), Num(heal), Num(heal / dur), PlayerValue(p, "casts"))
    if p.talents then
        local t = p.talents
        lines[#lines + 1] = format("-- 天賦：%s %s　天賦字串：%s --", t.spec, t.points, t.str)
        for tab = 1, 3 do
            local names = {}
            for _, e in ipairs(t.list) do if e[1] == tab then names[#names + 1] = format("%s %d/%d", e[2], e[3], e[4]) end end
            lines[#lines + 1] = format("%s（%d）：%s", t.tabs[tab][1], t.tabs[tab][2], table.concat(names, "、"))
        end
    end
    local sp = SortedSpells(PlayerSpells(p, "dmg"), "dmg")
    if #sp > 0 then
        lines[#lines + 1] = "-- 傷害技能 --"
        lines[#lines + 1] = "技能\t傷害\t佔比\t命中\t施放\t暴擊率\t最高\t每秒"
        for _, e in ipairs(sp) do
            local s = e.s
            lines[#lines + 1] = format("%s\t%d\t%.1f%%\t%d\t%d\t%.0f%%\t%d\t%.0f", e.name, s.dmg, dmg > 0 and s.dmg / dmg * 100 or 0,
                s.hits, s.casts, s.hits > 0 and s.crit / s.hits * 100 or 0, s.max, s.dmg / dur)
        end
    end
    local hp = SortedSpells(p.heals, "dmg")
    if #hp > 0 then
        lines[#lines + 1] = "-- 治療技能 --"
        lines[#lines + 1] = "技能\t有效治療\t佔比\t次數\t過量\t暴擊率\t最高"
        for _, e in ipairs(hp) do
            local s = e.s
            lines[#lines + 1] = format("%s\t%d\t%.1f%%\t%d\t%.0f%%\t%.0f%%\t%d", e.name, s.dmg, heal > 0 and s.dmg / heal * 100 or 0,
                s.hits, (s.dmg + s.over) > 0 and s.over / (s.dmg + s.over) * 100 or 0, s.hits > 0 and s.crit / s.hits * 100 or 0, s.max)
        end
    end
    local rot = PlayerRotation(p)
    if #rot > 0 then
        lines[#lines + 1] = "-- 輪循（施放順序） --"
        for _, r in ipairs(rot) do
            local sn = GetSpellInfo(r[2]) or r[5] or ("#" .. r[2])
            lines[#lines + 1] = format("%5.1f\t%s\t%s", r[1], sn, r[3] ~= "" and ("→ " .. r[3]) or "")
        end
        lines[#lines + 1] = "-- SeqCast 序列（前 40 個施放） --"
        for i = 1, math.min(40, #rot) do
            lines[#lines + 1] = "/cast " .. (GetSpellInfo(rot[i][2]) or rot[i][5] or "")
        end
    end
    lines[#lines + 1] = ""
end

function M:ExportText(seg, onlyName)
    local lines = {}
    lines[#lines + 1] = "Plus 戰鬥紀錄"
    lines[#lines + 1] = format("戰鬥：%s%s　區域：%s　時間：%s　長度：%s", seg.name or "?", seg.result and ("（" .. seg.result .. "）") or "",
        seg.zone or "?", seg.date or "?", Clock(seg.dur))
    lines[#lines + 1] = "怪物篩選：" .. MobFilterText(seg)
    lines[#lines + 1] = ""
    if onlyName then
        self:ExportPlayer(seg, onlyName, lines)
    else
        for _, e in ipairs(SortedPlayers(seg, "dmg")) do self:ExportPlayer(seg, e.name, lines) end
        for _, e in ipairs(SortedPlayers(seg, "heal")) do
            if PlayerValue(e.p, "dmg") == 0 then self:ExportPlayer(seg, e.name, lines) end
        end
    end
    return table.concat(lines, "\n")
end

-- 送到 /sc：用輪循前 40 個施放建立一個序列
function M:SendToSeqCast(seg, name)
    local p = seg.players[name]
    if not p then return end
    if not (SeqCastAPI and SeqCastAPI.SaveSequence) then
        P.Print("找不到 SeqCast（/sc），請確認已啟用並重新載入。")
        return
    end
    local rot = PlayerRotation(p)
    if #rot == 0 then P.Print("這個玩家沒有施放紀錄。") return end
    local steps, last = {}, nil
    for i = 1, #rot do
        local sn = GetSpellInfo(rot[i][2]) or rot[i][5]
        if sn and sn ~= last then steps[#steps + 1] = "/cast " .. sn end
        last = sn
        if #steps >= 40 then break end
    end
    local seqName = ("紀錄_" .. name .. "_" .. (seg.name or "")):gsub("[%s%p]", "")
    seqName = seqName:sub(1, 48)
    SeqCastAPI.SaveSequence(seqName, table.concat(steps, "\n"), p.class, false)
    P.Print(format("已把 %s 在「%s」的輪循存成 /sc 序列：%s（%d 步）", name, seg.name or "?", seqName, #steps))
end

------------------------------------------------------------
-- 視窗
------------------------------------------------------------
local W, H = 920, 520
local COL_MOB, COL_BAR = 180, 310
local ROW = 18

local function NewRow(parent, width, height)
    local r = CreateFrame("Button", nil, parent)
    r:SetWidth(width)
    r:SetHeight(height or ROW)
    r.bar = CreateFrame("StatusBar", nil, r)
    r.bar:SetAllPoints()
    r.bar:SetStatusBarTexture(P.FLAT)
    r.bar:SetMinMaxValues(0, 1)
    r.bar:SetFrameLevel(r:GetFrameLevel())
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetTexture(P.FLAT)
    r.bg:SetVertexColor(0.12, 0.12, 0.14, 1)
    r.icon = r.bar:CreateTexture(nil, "OVERLAY")
    r.icon:SetWidth((height or ROW) - 2)
    r.icon:SetHeight((height or ROW) - 2)
    r.icon:SetPoint("LEFT", 1, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.left = P.Text(r.bar, 11)
    r.left:SetPoint("LEFT", 4, 0)
    r.right = P.Text(r.bar, 11)
    r.right:SetPoint("RIGHT", -4, 0)
    r.right:SetJustifyH("RIGHT")
    r.cols = {}
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetHighlightTexture(P.FLAT)
    r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    return r
end

local function Wheel(frame, key, fn)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(self, d)
        view[key] = math.max(0, view[key] - d * 3)
        fn()
    end)
end

function M:BuildWindow()
    local f = P.Window("DUIPlusMeter", "戰鬥紀錄", W, H)
    self.win = f
    -- 放大縮小：拖右下角、或在標題列滾滑鼠滾輪；右鍵右下角還原 100%（左上角固定不動）
    f:SetScale(M.db.winScale or 1)
    local function SetWinScale(ns)
        ns = math.max(0.5, math.min(1.5, ns))
        local s0, l, t = f:GetScale(), f:GetLeft(), f:GetTop()
        if l and t then
            local x, y = l * s0 / ns, t * s0 / ns
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
            if P.db and P.db.windows then P.db.windows["DUIPlusMeter"] = { "TOPLEFT", "BOTTOMLEFT", x, y } end
        end
        f:SetScale(ns)
        M.db.winScale = ns
    end
    local grip = CreateFrame("Button", nil, f)
    grip:SetWidth(16)
    grip:SetHeight(16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:RegisterForClicks("RightButtonUp")
    grip:SetScript("OnClick", function() SetWinScale(1) end)
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local s0, cx0 = f:GetScale(), GetCursorPosition() / UIParent:GetEffectiveScale()
        self:SetScript("OnUpdate", function()
            local cx = GetCursorPosition() / UIParent:GetEffectiveScale()
            SetWinScale((W * s0 + cx - cx0) / W)
        end)
    end)
    grip:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    grip:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("放大縮小")
        GameTooltip:AddLine("左鍵拖曳：放大縮小　右鍵：還原 100%", 1, 1, 1)
        GameTooltip:AddLine("也可以在標題列滾滑鼠滾輪", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.bar:EnableMouseWheel(true)
    f.bar:SetScript("OnMouseWheel", function(_, d) SetWinScale(f:GetScale() + d * 0.05) end)
    local c = f.content
    -- 頂列：段落切換、模式
    local prev = P.Button(c, "<", 24, 22, function()
        if view.archived then view.archived = nil else view.seg = math.min(#segs, view.seg + 1) end
        wipe(view.sel)
        view.player = nil
        M:Refresh()
    end)
    prev:SetPoint("TOPLEFT", 0, 0)
    prev.tip = "較舊的戰鬥"
    local nextB = P.Button(c, ">", 24, 22, function()
        if view.archived then view.archived = nil else view.seg = math.max(1, view.seg - 1) end
        wipe(view.sel)
        view.player = nil
        M:Refresh()
    end)
    nextB:SetPoint("LEFT", prev, "RIGHT", 2, 0)
    nextB.tip = "較新的戰鬥"
    -- 戰鬥名稱＝下拉選單：點一下列出所有戰鬥，選一場
    local segBtn = CreateFrame("Button", nil, c)
    segBtn:SetPoint("LEFT", nextB, "RIGHT", 4, 0)
    segBtn:SetWidth(246)
    -- 「封存」：打開封存的戰鬥（這時才讀取封存檔，含其他帳號封存的）
    local arch = P.Button(c, "封存", 46, 22, function() M:ToggleArchive() end)
    arch:SetPoint("LEFT", segBtn, "RIGHT", 4, 0)
    arch.tip = "封存的戰鬥（自己和其他帳號封存的）。要封存一場：點戰鬥名稱 →「封存目前這一場」"
    segBtn:SetHeight(22)
    P.Skin(segBtn, T.tab, T.border)
    f.segText = P.Text(segBtn, 13, 1, 0.82, 0)
    f.segText:SetPoint("LEFT", 6, 0)
    f.segText:SetPoint("RIGHT", -20, 0)
    local arrow = P.Text(segBtn, 11, 0.7, 0.7, 0.7)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetText("v")
    local segMenu = CreateFrame("Frame", "DUIPlusMeterSegMenu", UIParent, "UIDropDownMenuTemplate")
    segBtn:SetScript("OnClick", function(self)
        local menu = { { text = "記錄哪些戰鬥", isTitle = true, notCheckable = true },
            { text = "全部記錄（首領戰＋小怪戰）", checked = not M.db.bossOnly,
                func = function() M.db.bossOnly = false end },
            { text = "只記首領戰", checked = M.db.bossOnly and true or false,
                func = function() M.db.bossOnly = true end },
            { text = "選擇戰鬥紀錄", isTitle = true, notCheckable = true } }
        if #segs == 0 then
            menu[#menu + 1] = { text = "（還沒有紀錄）", notCheckable = true, disabled = true }
        end
        for i, s in ipairs(segs) do
            menu[#menu + 1] = {
                text = format("%d. %s  |cff888888%s|r", i, SegTitle(s), s.date or ""),
                checked = (not view.archived and i == view.seg),
                func = function()
                    view.archived = nil
                    view.seg, view.player, view.offBars, view.offDetail = i, nil, 0, 0
                    wipe(view.sel)
                    M:Refresh()
                end,
            }
        end
        local s = CurSeg()
        if s and not view.archived and not s.live then
            menu[#menu + 1] = { text = "|cffcc99ff封存目前這一場|r（移到封存，不佔紀錄筆數）", notCheckable = true,
                func = function() M:ArchiveSeg(s) end }
        end
        EasyMenu(menu, segMenu, self, 0, 0, "MENU")
    end)
    segBtn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(unpack(T.accent))
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("點一下選擇要看哪一場戰鬥")
        GameTooltip:Show()
    end)
    segBtn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(unpack(T.border))
        GameTooltip:Hide()
    end)
    f.modeBtns = {}
    local x = 156 + 6 * 57
    for _, m in ipairs(MODES) do
        local b = P.Button(c, MODE_NAME[m]:sub(1, 6), 54, 22, function()
            view.mode = m
            view.offBars, view.offDetail = 0, 0
            M:Refresh()
        end)
        b.tip = MODE_NAME[m]
        b:SetPoint("TOPRIGHT", -x, 0)
        x = x - 57
        f.modeBtns[m] = b
    end
    local exp = P.Button(c, "輸出全部", 56, 22, function() M:ShowExport(M:ExportText(CurSeg())) end)
    exp:SetPoint("TOPRIGHT", -48, 0)
    local rep = P.Button(c, "廣播", 44, 22, function() M:ShowReport(CurSeg(), view.mode) end)
    rep:SetPoint("TOPRIGHT", -108, 0)
    rep.tip = "把目前顯示的排行（傷害、治療…）廣播到聊天頻道，可以選第幾名"
    exp.tip = "把這場戰鬥所有玩家的技能和輪循輸出成文字（可複製）"
    local clr = P.Button(c, "清除", 44, 22, function()
        StaticPopup_Show("DUIPLUS_METER_CLEAR")
    end)
    clr:SetPoint("TOPRIGHT", 0, 0)
    clr.tip = "清除所有戰鬥紀錄"

    -- 左：怪物篩選
    local mobs = CreateFrame("Frame", nil, c)
    mobs:SetPoint("TOPLEFT", 0, -30)
    mobs:SetPoint("BOTTOMLEFT", 0, 0)
    mobs:SetWidth(COL_MOB)
    P.Skin(mobs, T.content, T.border)
    local mh = P.Text(mobs, 12, 0.6, 0.8, 1)
    mh:SetPoint("TOPLEFT", 6, -6)
    mh:SetText("怪物（可複選）")
    f.mobRows = {}
    for i = 1, 22 do
        local r = NewRow(mobs, COL_MOB - 8, ROW)
        r:SetPoint("TOPLEFT", 4, -24 - (i - 1) * (ROW + 1))
        r.icon:Hide()
        r:SetScript("OnClick", function(self)
            if self.all then
                wipe(view.sel)
            elseif self.mob then
                if view.sel[self.mob] then view.sel[self.mob] = nil else view.sel[self.mob] = true end
            end
            view.offDetail = 0
            M:Refresh()
        end)
        f.mobRows[i] = r
    end
    Wheel(mobs, "offMobs", function() M:Refresh() end)

    -- 中：玩家
    local bars = CreateFrame("Frame", nil, c)
    bars:SetPoint("TOPLEFT", mobs, "TOPRIGHT", 6, 0)
    bars:SetPoint("BOTTOMLEFT", mobs, "BOTTOMRIGHT", 6, 0)
    bars:SetWidth(COL_BAR)
    P.Skin(bars, T.content, T.border)
    f.barHead = P.Text(bars, 12, 0.6, 0.8, 1)
    f.barHead:SetPoint("TOPLEFT", 6, -6)
    f.barRows = {}
    for i = 1, 22 do
        local r = NewRow(bars, COL_BAR - 8, ROW)
        r:SetPoint("TOPLEFT", 4, -24 - (i - 1) * (ROW + 1))
        r.left:SetPoint("LEFT", r.icon, "RIGHT", 3, 0)
        r.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        r:SetScript("OnClick", function(self)
            view.player = self.player
            view.offDetail = 0
            M:Refresh()
        end)
        f.barRows[i] = r
    end
    Wheel(bars, "offBars", function() M:Refresh() end)

    -- 右：玩家詳細
    local det = CreateFrame("Frame", nil, c)
    det:SetPoint("TOPLEFT", bars, "TOPRIGHT", 6, 0)
    det:SetPoint("BOTTOMRIGHT", 0, 0)
    P.Skin(det, T.content, T.border)
    f.det = det
    f.detHead = P.Text(det, 12, 1, 1, 1)
    f.detHead:SetPoint("TOPLEFT", 6, -6)
    f.detHead:SetWidth(380)
    local tabS = P.Button(det, "技能", 50, 20, function() view.tab = "spells" view.offDetail = 0 M:Refresh() end)
    tabS:SetPoint("TOPLEFT", 4, -24)
    local tabR = P.Button(det, "輪循", 50, 20, function() view.tab = "rot" view.offDetail = 0 M:Refresh() end)
    tabR:SetPoint("LEFT", tabS, "RIGHT", 4, 0)
    local tabT = P.Button(det, "天賦", 50, 20, function() view.tab = "tal" view.offDetail = 0 M:Refresh() end)
    tabT:SetPoint("LEFT", tabR, "RIGHT", 4, 0)
    tabT.tip = "這個玩家的天賦配點（隊友要等 DBM 的天賦查詢完成）"
    f.tabS, f.tabR, f.tabT = tabS, tabR, tabT
    local ex1 = P.Button(det, "輸出此玩家", 80, 20, function()
        if view.player then M:ShowExport(M:ExportText(CurSeg(), view.player)) end
    end)
    ex1:SetPoint("TOPRIGHT", -88, -24)
    local bc1 = P.Button(det, "廣播", 50, 20, function()
        if view.player then M:ShowReportPlayer(CurSeg(), view.mode, view.player) end
    end)
    bc1:SetPoint("TOPRIGHT", -172, -24)
    bc1.tip = "把這個玩家的技能明細（目前的顯示內容）廣播到聊天"
    ex1.tip = "把這個玩家的技能和輪循輸出成文字（依目前的怪物篩選）"
    local sc = P.Button(det, "送到 /sc", 80, 20, function()
        if view.player then M:SendToSeqCast(CurSeg(), view.player) end
    end)
    sc:SetPoint("TOPRIGHT", -4, -24)
    sc.tip = "把這個玩家的輪循（前 40 個施放，依目前的怪物篩選）存成 /sc 序列"
    f.colHead = P.Text(det, 11, 0.6, 0.6, 0.6)
    f.colHead:SetPoint("TOPLEFT", 6, -50)
    f.colHeads = {}
    for k = 1, 6 do
        local fs = P.Text(det, 11, 0.6, 0.6, 0.6)
        fs:SetJustifyH("RIGHT")
        fs:SetWidth(40)
        fs:SetPoint("TOPRIGHT", det, "TOPLEFT", 4 + 158 + k * 38, -50)
        f.colHeads[k] = fs
    end
    f.detRows = {}
    local dw = W - 16 - COL_MOB - COL_BAR - 12 - 8
    for i = 1, 20 do
        local r = NewRow(det, dw, ROW)
        r:SetPoint("TOPLEFT", 4, -66 - (i - 1) * (ROW + 1))
        r.left:SetPoint("LEFT", r.icon, "RIGHT", 3, 0)
        r.left:SetWidth(140)
        for k = 1, 6 do
            local fs = P.Text(r.bar, 11)
            fs:SetJustifyH("RIGHT")
            fs:SetWidth(40)
            fs:SetPoint("RIGHT", r, "LEFT", 158 + k * 38, 0)
            r.cols[k] = fs
        end
        r:SetScript("OnEnter", function(self)
            if not self.spellId then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetHyperlink("spell:" .. self.spellId)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if view.mode == "deaths" and self.death then M:ShowRecap(self.death, view.player) end
        end)
        f.detRows[i] = r
    end
    Wheel(det, "offDetail", function() M:Refresh() end)

    StaticPopupDialogs["DUIPLUS_METER_CLEAR"] = {
        text = "清除所有戰鬥紀錄？", button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnAccept = function()
            wipe(segs)
            cur = nil
            overall = nil   -- 整場副本也一起清掉（下一場戰鬥重新開始累計）
            view.seg, view.player = 1, nil
            wipe(view.sel)
            M:Refresh()
        end,
    }
end

function M:Refresh()
    local f = self.win
    if not f or not f:IsShown() then return end
    if view.seg > #segs then view.seg = math.max(1, #segs) end
    local seg = CurSeg()
    if view.archived then
        f.segText:SetText("|cffcc99ff[封存]|r " .. SegTitle(seg) .. "  |cff888888" .. (seg.date or "") .. "|r")
    else
        f.segText:SetText(format("%s  |cff888888(%d/%d)|r", SegTitle(seg), #segs > 0 and view.seg or 0, #segs))
    end
    for m, b in pairs(f.modeBtns) do b:SetActive(m == view.mode) end
    f.tabS:SetActive(view.tab == "spells")
    f.tabR:SetActive(view.tab == "rot")
    f.tabT:SetActive(view.tab == "tal")
    local dur = seg and math.max(seg.dur or 1, 1) or 1

    -- 怪物
    local mobList = {}
    if seg then
        for mob, v in pairs(seg.mobs) do mobList[#mobList + 1] = { mob = mob, v = v } end
        table.sort(mobList, function(a, b) return a.v > b.v end)
    end
    view.offMobs = math.min(view.offMobs, math.max(0, #mobList + 1 - #f.mobRows))
    local top = mobList[1] and mobList[1].v or 1
    for i, r in ipairs(f.mobRows) do
        local idx = i + view.offMobs - 1
        r.all, r.mob = nil, nil
        if idx == 0 then
            r.all = true
            r.left:SetText((Filtered() and "[  ] " or "|cff33ff33[v]|r ") .. "全部怪物")
            r.right:SetText("")
            r.bar:SetValue(0)
            r:Show()
        elseif mobList[idx] then
            local e = mobList[idx]
            r.mob = e.mob
            local on = view.sel[e.mob]
            r.left:SetText((on and "|cff33ff33[v]|r " or "[  ] ") .. e.mob)
            r.left:SetWidth(COL_MOB - 60)
            r.right:SetText(Num(e.v))
            r.bar:SetStatusBarColor(on and 0.09 or 0.3, on and 0.52 or 0.3, on and 0.82 or 0.3, 0.6)
            r.bar:SetValue(e.v / top)
            r:Show()
        else
            r:Hide()
        end
    end

    -- 玩家
    local list = seg and SortedPlayers(seg, view.mode) or {}
    local total = 0
    for _, e in ipairs(list) do total = total + e.v end
    f.barHead:SetText(format("%s　合計 %s　%s", MODE_NAME[view.mode], Num(total),
        COUNT_MODE[view.mode] and "" or ("每秒 " .. Num(total / dur))))
    view.offBars = math.min(view.offBars, math.max(0, #list - #f.barRows))
    local best = list[1] and list[1].v or 1
    for i, r in ipairs(f.barRows) do
        local e = list[i + view.offBars]
        if e then
            local cr, cg, cb = ClassColor(e.p.class)
            r.player = e.name
            r.bar:SetStatusBarColor(cr, cg, cb, (view.player == e.name) and 0.95 or 0.7)
            r.bar:SetValue(e.v / best)
            local tex, l, rr, t, b = PlayerIcon(e.name, e.p)
            r.icon:SetTexture(tex)
            r.icon:SetTexCoord(l, rr, t, b)
            r.icon:Show()
            r.left:SetText(format("%d. %s", i + view.offBars, e.name))
            if COUNT_MODE[view.mode] then
                r.right:SetText(format("%d", e.v))
            else
                r.right:SetText(format("%s (%s, %.1f%%)", Num(e.v), Num(e.v / dur), total > 0 and e.v / total * 100 or 0))
            end
            r:Show()
        else
            r:Hide()
        end
    end

    -- 詳細
    local p = seg and view.player and seg.players[view.player]
    for _, r in ipairs(f.detRows) do r:Hide() end
    if not p then
        f.detHead:SetText("|cff888888點左邊的玩家查看技能與輪循|r")
        f.colHead:SetText("")
        for _, fs in ipairs(f.colHeads) do fs:SetText("") end
        return
    end
    local val = PlayerValue(p, view.mode)
    local cr0, cg0, cb0 = ClassColor(p.class)
    f.detHead:SetText(format("|cff%02x%02x%02x%s|r（%s）　%s %s　每秒 %s　怪物：%s", math.floor(cr0 * 255), math.floor(cg0 * 255),
        math.floor(cb0 * 255), view.player, ClassName(p.class) .. (TalentText(p) and ("-" .. TalentText(p)) or ""),
        MODE_NAME[view.mode], Num(val), Num(val / dur), MobFilterText(seg)))
    if view.tab == "tal" then
        -- 天賦：三系點數＋每個點了的天賦
        local t = p.talents
        for _, fs in ipairs(f.colHeads) do fs:SetText("") end
        if not t then
            f.colHead:SetText("|cff888888還沒取得這個玩家的天賦（隊友要有 DBM 或在觀察距離內）|r")
            return
        end
        f.colHead:SetText(format("%s　%s　天賦字串：%s", t.spec, t.points, t.str))
        local rows = {}
        for tab = 1, 3 do
            rows[#rows + 1] = { head = true, text = format("|cffffd100%s（%d 點）|r", t.tabs[tab][1], t.tabs[tab][2]) }
            for _, e in ipairs(t.list) do
                if e[1] == tab then rows[#rows + 1] = { text = format("%s  |cff88ff88%d/%d|r", e[2], e[3], e[4]) } end
            end
        end
        view.offDetail = math.min(view.offDetail, math.max(0, #rows - #f.detRows))
        local icons = p.class and SPEC_ICONS[p.class]
        for i, r in ipairs(f.detRows) do
            local e = rows[i + view.offDetail]
            if e then
                r.spellId = nil
                if e.head and icons then
                    local tabIdx = 1
                    for k = 1, 3 do if e.text:find(t.tabs[k][1], 1, true) then tabIdx = k end end
                    r.icon:SetTexture("Interface\\Icons\\" .. icons[tabIdx])
                else
                    r.icon:SetTexture(nil)
                end
                r.left:SetText(e.head and e.text or ("    " .. e.text))
                r.left:SetWidth(360)
                for _, fs in ipairs(r.cols) do fs:SetText("") end
                r.right:SetText("")
                r.bar:SetValue(0)
                r:Show()
            end
        end
        return
    end
    if view.tab == "rot" then
        local rot = PlayerRotation(p)
        f.colHead:SetText(format("時間　技能　→ 目標（共 %d 次施放）", #rot))
        for _, fs in ipairs(f.colHeads) do fs:SetText("") end
        view.offDetail = math.min(view.offDetail, math.max(0, #rot - #f.detRows))
        for i, r in ipairs(f.detRows) do
            local e = rot[i + view.offDetail]
            if e then
                r.spellId = e[2]
                r.icon:SetTexture(SpellIcon(e[2]))
                r.left:SetText(format("|cff888888%d:%04.1f|r %s", math.floor(e[1] / 60), e[1] % 60, GetSpellInfo(e[2]) or e[5] or "?"))
                r.left:SetWidth(200)
                for k, fs in ipairs(r.cols) do fs:SetText("") end
                r.right:SetText(e[3] ~= "" and ("→ " .. e[3]) or "")
                r.bar:SetValue(0)
                r:Show()
            end
        end
        return
    end
    local spells = PlayerSpells(p, view.mode)
    local sl = SortedSpells(spells, view.mode)
    local heads
    if view.mode == "heal" then
        heads = { "治療", "佔比", "次數", "過量", "暴擊", "最高" }
    elseif view.mode == "taken" then
        heads = { "承受", "佔比" }
    elseif view.mode == "interrupts" or view.mode == "dispels" then
        heads = { "次數", "佔比" }
    elseif view.mode == "deaths" then
        heads = {}
    else
        heads = { "傷害", "佔比", "命中", "施放", "暴擊", "最高" }
    end
    f.colHead:SetText("技能")
    for k, fs in ipairs(f.colHeads) do fs:SetText(heads[k] or "") end
    view.offDetail = math.min(view.offDetail, math.max(0, #sl - #f.detRows))
    local sTop = sl[1] and sl[1].v or 1
    local sum = 0
    for _, e in ipairs(sl) do sum = sum + e.v end
    for i, r in ipairs(f.detRows) do
        local e = sl[i + view.offDetail]
        if e then
            local s = e.s
            r.spellId = (s.id and s.id ~= MELEE_ID) and s.id or nil
            r.icon:SetTexture(SpellIcon(s.id))
            r.death = s.death
            r.left:SetText(e.name)
            r.left:SetWidth(140)
            r.right:SetText("")
            local cr, cg, cb = ClassColor(p.class)
            r.bar:SetStatusBarColor(cr, cg, cb, 0.35)
            r.bar:SetValue(e.v / sTop)
            local pct = sum > 0 and format("%.1f%%", e.v / sum * 100) or ""
            local crit = (s.hits or 0) > 0 and format("%.0f%%", s.crit / s.hits * 100) or "-"
            local cols
            if view.mode == "heal" then
                cols = { Num(s.dmg), pct, s.hits, (s.dmg + s.over) > 0 and format("%.0f%%", s.over / (s.dmg + s.over) * 100) or "-", crit, Num(s.max) }
            elseif view.mode == "taken" then
                cols = { Num(s.dmg), pct, "", "", "", "" }
            elseif view.mode == "interrupts" or view.mode == "dispels" then
                cols = { s.dmg, pct }
            elseif view.mode == "deaths" then
                cols = {}
                r.left:SetWidth(360)
            elseif view.mode == "casts" then
                cols = { Num(s.dmg), pct, s.hits, s.casts, crit, Num(s.max) }
            else
                cols = { Num(s.dmg), pct, s.hits, s.casts, crit, Num(s.max) }
            end
            for k, fs in ipairs(r.cols) do fs:SetText(cols[k] or "") end
            r:Show()
        end
    end
end

------------------------------------------------------------
-- 死亡回溯視窗：上一次滿血 → 死亡，每一筆受到的傷害／治療／未命中／保命技能，左邊是當時的血量
------------------------------------------------------------
function M:ShowRecap(d, name)
    local list = d and d.recap
    if not list or #list == 0 then
        P.Print("這次死亡沒有回溯資料（要是隊伍成員、而且這一版之後的死亡才有）。")
        return
    end
    local w = self.recapWin
    if not w then
        w = P.Window("DUIPlusMeterRecap", "死亡回溯", 600, 470)
        w.rows = {}
        for i = 1, 22 do
            local r = CreateFrame("Button", nil, w.content)
            r:SetHeight(18)
            r:SetPoint("TOPLEFT", 4, -24 - (i - 1) * 19)
            r:SetPoint("RIGHT", -4, 0)
            r.time = P.Text(r, 11, 0.6, 0.6, 0.6)
            r.time:SetPoint("LEFT", 2, 0)
            r.time:SetWidth(44)
            r.time:SetJustifyH("RIGHT")
            r.hp = CreateFrame("StatusBar", nil, r)
            r.hp:SetWidth(60)
            r.hp:SetHeight(12)
            r.hp:SetPoint("LEFT", r.time, "RIGHT", 6, 0)
            r.hp:SetStatusBarTexture(P.FLAT)
            r.hp:SetMinMaxValues(0, 1)
            r.hpbg = r.hp:CreateTexture(nil, "BACKGROUND")
            r.hpbg:SetAllPoints()
            r.hpbg:SetTexture(0.15, 0.15, 0.15, 1)
            r.hpText = P.Text(r.hp, 9, 1, 1, 1, "OUTLINE")
            r.hpText:SetPoint("CENTER")
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetWidth(16)
            r.icon:SetHeight(16)
            r.icon:SetPoint("LEFT", r.hp, "RIGHT", 6, 0)
            r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            r.text = P.Text(r, 11, 1, 1, 1)
            r.text:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
            r.text:SetPoint("RIGHT", -2, 0)
            r.text:SetJustifyH("LEFT")
            r:SetScript("OnEnter", function(self)
                if not self.id or self.id == MELEE_ID then return end
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetHyperlink("spell:" .. self.id)
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            w.rows[i] = r
        end
        w.head = P.Text(w.content, 11, 0.8, 0.8, 0.8)
        w.head:SetPoint("TOPLEFT", 6, -4)
        w.head:SetPoint("RIGHT", -60, 0)
        w.head:SetJustifyH("LEFT")
        local bc = P.Button(w.content, "廣播", 50, 20, function() M:ShowReportRecap(w.list, w.who) end)
        bc:SetPoint("TOPRIGHT", -4, -2)
        bc.tip = "把死亡回溯廣播到聊天（可以選最後幾筆）"
        w.off = 0
        w.content:EnableMouseWheel(true)
        w.content:SetScript("OnMouseWheel", function(self, dlt)
            w.off = math.max(0, math.min(w.off - dlt * 3, math.max(0, #(w.list or {}) - #w.rows)))
            w.Fill()
        end)
        function w.Fill()
            for i, r in ipairs(w.rows) do
                local e = w.list[i + w.off]
                if e then
                    r.id = e.id
                    r.time:SetText(format("%.1f", e.dt))
                    if e.hp then
                        r.hp:SetValue(e.hp)
                        r.hp:SetStatusBarColor(1 - e.hp, e.hp, 0.1)
                        r.hpText:SetText(format("%d%%", e.hp * 100 + 0.5))
                    else
                        r.hp:SetValue(0)
                        r.hpText:SetText("?")
                    end
                    r.icon:SetTexture(SpellIcon(e.id))
                    local src = e.src or "?"
                    local sp = e.spell or "?"
                    if e.k == "dmg" then
                        r.text:SetText(format("|cffff5555-%s|r  %s 的 %s%s", Num(e.amt or 0), src, sp,
                            (e.ok and e.ok > 0) and format("  |cffff2020（過量 %s）|r", Num(e.ok)) or ""))
                    elseif e.k == "heal" then
                        r.text:SetText(format("|cff55ff55+%s|r  %s 的 %s%s", Num((e.amt or 0) - (e.ok or 0)), src, sp,
                            (e.ok and e.ok > 0) and format("  |cff888888（過量 %s）|r", Num(e.ok)) or ""))
                    elseif e.k == "miss" then
                        local MISS = { ABSORB = "吸收", BLOCK = "格擋", DODGE = "閃躲", PARRY = "招架", MISS = "未命中",
                            RESIST = "抵抗", IMMUNE = "免疫", DEFLECT = "偏斜", EVADE = "閃避", REFLECT = "反射" }
                        r.text:SetText(format("|cffaaaaaa%s%s|r  %s 的 %s", MISS[e.miss] or tostring(e.miss),
                            e.amt and (" " .. Num(e.amt)) or "", src, sp))
                    elseif e.k == "def" then
                        r.text:SetText(format("|cffffd100保命：%s|r  （%s）", sp, src))
                    end
                    r:Show()
                else
                    r:Hide()
                end
            end
        end
        self.recapWin = w
    end
    w.list = list
    w.who = name
    w.off = math.max(0, #list - #w.rows)   -- 先看最後（死亡前）那一段
    local dmg, heal = 0, 0
    for _, e in ipairs(list) do
        if e.k == "dmg" then dmg = dmg + (e.amt or 0) elseif e.k == "heal" then heal = heal + (e.amt or 0) - (e.ok or 0) end
    end
    w.title:SetText("死亡回溯：" .. (name or "?"))
    w.head:SetText(format("從上一次滿血到死亡：%.1f 秒，受到傷害 |cffff5555%s|r、受到治療 |cff55ff55%s|r（秒數＝死亡前幾秒；滾輪捲動）",
        -(list[1].dt or 0), Num(dmg), Num(heal)))
    w:Show()
    w.Fill()
end
------------------------------------------------------------
-- 廣播到聊天（排行、個人技能明細、死亡回溯…所有數據都可以）
--   選頻道（說、隊伍、團隊、公會、密語、數字頻道…）、選第幾名／幾筆，一行一行送出（間隔一下避免被當洗頻）
------------------------------------------------------------
local REPORT_CH = {
    { "SAY", "說" }, { "PARTY", "隊伍" }, { "RAID", "團隊" }, { "RAID_WARNING", "團隊警告" }, { "GUILD", "公會" },
    { "OFFICER", "幹部" }, { "BATTLEGROUND", "戰場" }, { "YELL", "大喊" }, { "WHISPER", "密語" }, { "CHANNEL", "頻道" },
}
-- 「5」＝前 5 個；「1-3」；「2,4,6」；「1-3,7」
local function ParseRanks(s, max)
    s = strtrim((s or ""):gsub("，", ","):gsub("、", ","):gsub("～", "-"):gsub("~", "-"))
    local out, seen = {}, {}
    local n = tonumber(s)
    if n then
        for i = 1, math.min(n, max) do out[#out + 1] = i end
        return out
    end
    for part in (s .. ","):gmatch("([^,]*),") do
        part = strtrim(part)
        local a, b = part:match("^(%d+)%s*%-%s*(%d+)$")
        a, b = tonumber(a), tonumber(b)
        if not a then a = tonumber(part) b = a end
        if a and b then
            for i = math.min(a, b), math.max(a, b) do
                if i >= 1 and i <= max and not seen[i] then seen[i] = true out[#out + 1] = i end
            end
        end
    end
    table.sort(out)
    return out
end
M.ParseRanks = ParseRanks
-- 聊天訊息不能有顏色碼
local function Plain(s)
    return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

local sendQueue, sendT = {}, 0
local sender = CreateFrame("Frame")
sender:Hide()
sender:SetScript("OnUpdate", function(self, el)
    sendT = sendT - el
    if sendT > 0 then return end
    local m = table.remove(sendQueue, 1)
    if not m then self:Hide() return end
    SendChatMessage(m[1], m[2], nil, m[3])
    sendT = 0.3
end)

-- lines：要送出的每一行（第一行是標題）
function M:SendLines(lines, chan, target)
    local dest
    if chan == "WHISPER" then
        dest = strtrim(target or "")
        if dest == "" then P.Print("密語要填對象的名字。") return end
    elseif chan == "CHANNEL" then
        local t = strtrim(target or "")
        dest = tonumber(t) or (t ~= "" and GetChannelName(t)) or nil
        if not dest or dest == 0 then P.Print("頻道要填頻道編號（例如 1）或頻道名稱。") return end
    end
    for _, line in ipairs(lines) do
        line = Plain(line)
        if #line > 250 then line = line:sub(1, 250) end
        sendQueue[#sendQueue + 1] = { line, chan, dest }
    end
    sendT = 0
    sender:Show()
end

-- 通用的廣播視窗
--   info：視窗上顯示要廣播什麼；countLabel／hint／defCount：「名次」或「筆數」的說明；
--   build(countText)：回傳要送出的每一行（沒有東西回傳 nil）
function M:OpenReport(info, countLabel, hint, defCount, build)
    M.db.report = M.db.report or { chan = "PARTY", target = "" }
    local cfg = M.db.report
    local w = self.repWin
    if not w then
        w = P.Window("DUIPlusMeterReport", "廣播到聊天", 340, 250)
        local c = w.content
        w.info = P.Text(c, 11, 0.8, 0.8, 0.8)
        w.info:SetPoint("TOPLEFT", 4, -4)
        w.info:SetWidth(320)
        w.info:SetJustifyH("LEFT")
        w.chBtns = {}
        for i, ch in ipairs(REPORT_CH) do
            local b = P.Button(c, ch[2], 62, 22, function()
                cfg.chan = ch[1]
                w.Update()
            end)
            b:SetPoint("TOPLEFT", 4 + ((i - 1) % 5) * 64, -24 - math.floor((i - 1) / 5) * 24)
            w.chBtns[ch[1]] = b
        end
        local function Box(y, width, onChange)
            local l = P.Text(c, 12, 1, 1, 1)
            l:SetPoint("TOPLEFT", 6, y)
            local e = CreateFrame("EditBox", nil, c)
            e:SetHeight(22)
            e:SetWidth(width)
            e:SetPoint("TOPLEFT", 70, y + 5)
            e:SetAutoFocus(false)
            e:SetFont(STANDARD_TEXT_FONT, 12, "")
            e:SetTextInsets(6, 6, 0, 0)
            P.Skin(e, T.bg, T.border)
            e:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
            e:SetScript("OnTextChanged", function(s) onChange(s:GetText()) end)
            return e, l
        end
        w.count, w.countLabel = Box(-84, 120, function(v) if w.countKey then cfg[w.countKey] = v end end)
        w.hint = P.Text(c, 10, 0.6, 0.6, 0.6)
        w.hint:SetPoint("TOPLEFT", 6, -108)
        w.target, w.targetLabel = Box(-130, 160, function(v) cfg.target = v end)
        local send = P.Button(c, "廣播", 100, 24, function()
            w.count:ClearFocus()
            w.target:ClearFocus()
            local lines = w.build(w.count:GetText())
            if lines and #lines > 0 then M:SendLines(lines, cfg.chan, cfg.target) end
        end)
        send:SetPoint("BOTTOM", 0, 6)
        send:SetActive(true)
        function w.Update()
            for k, b in pairs(w.chBtns) do b:SetActive(k == cfg.chan) end
            local need = cfg.chan == "WHISPER" or cfg.chan == "CHANNEL"
            if need then w.target:Show() w.targetLabel:Show() else w.target:Hide() w.targetLabel:Hide() end
            w.targetLabel:SetText(cfg.chan == "WHISPER" and "密語給：" or "頻道：")
        end
        self.repWin = w
    end
    w.build = build
    w.countKey = "count_" .. (countLabel or "")
    w.info:SetText(info)
    w.countLabel:SetText(countLabel or "名次：")
    w.hint:SetText(hint or "")
    w.count:SetText(cfg[w.countKey] or defCount or "5")
    w.target:SetText(cfg.target or "")
    w.Update()
    w:Show()
end

-- 排行（傷害、治療、承受、施法、打斷、驅散、死亡）
function M:ShowReport(seg, mode)
    mode = mode or "dmg"
    self:OpenReport(format("廣播排行：|cffffd200%s|r　%s", MODE_NAME[mode] or mode, seg and SegTitle(seg) or "沒有紀錄"),
        "名次：", "例：5＝前 5 名　1-3＝第 1～3 名　2,4,6＝第 2、4、6 名", "5", function(txt)
            if not seg then P.Print("沒有戰鬥紀錄可以廣播。") return end
            local list = SortedPlayers(seg, mode)
            local ranks = ParseRanks(txt, #list)
            if #ranks == 0 then P.Print("沒有符合的名次。") return end
            local dur = math.max(seg.dur or 1, 1)
            local total = 0
            for _, e in ipairs(list) do total = total + e.v end
            local q = { format("[戰鬥紀錄] %s排行：%s（%s）", MODE_NAME[mode] or mode, seg.name or "?", Clock(seg.dur)) }
            for _, i in ipairs(ranks) do
                local e = list[i]
                if COUNT_MODE[mode] then
                    q[#q + 1] = format("%d. %s  %d 次", i, e.name, e.v)
                else
                    q[#q + 1] = format("%d. %s  %s（每秒 %s，%.1f%%）", i, e.name, Num(e.v), Num(e.v / dur),
                        total > 0 and e.v / total * 100 or 0)
                end
            end
            return q
        end)
end

-- 某個玩家的技能明細（目前的顯示內容、目前的怪物篩選）
function M:ShowReportPlayer(seg, mode, name)
    local p = seg and seg.players[name]
    if not p then P.Print("先在左邊選一個玩家。") return end
    mode = mode or "dmg"
    self:OpenReport(format("廣播 |cffffd200%s|r 的%s明細　%s", name, MODE_NAME[mode] or mode, SegTitle(seg)),
        "技能數：", "例：5＝前 5 個技能　1-3　2,4", "5", function(txt)
            local sl = SortedSpells(PlayerSpells(p, mode), mode)
            local ranks = ParseRanks(txt, #sl)
            if #ranks == 0 then P.Print("沒有符合的技能。") return end
            local sum = 0
            for _, e in ipairs(sl) do sum = sum + e.v end
            local q = { format("[戰鬥紀錄] %s 的%s：%s（%s）", name, MODE_NAME[mode] or mode, seg.name or "?", Clock(seg.dur)) }
            for _, i in ipairs(ranks) do
                local e = sl[i]
                if COUNT_MODE[mode] then
                    q[#q + 1] = format("%d. %s  %d", i, Plain(e.name), e.v)
                else
                    q[#q + 1] = format("%d. %s  %s（%.1f%%）", i, Plain(e.name), Num(e.v), sum > 0 and e.v / sum * 100 or 0)
                end
            end
            return q
        end)
end

-- 死亡回溯（從最後往前算幾筆）
function M:ShowReportRecap(list, name)
    if not list or #list == 0 then return end
    self:OpenReport(format("廣播 |cffffd200%s|r 的死亡回溯（共 %d 筆）", name or "?", #list),
        "最後幾筆：", "例：10＝死亡前最後 10 筆　1-5＝最早的 5 筆", "10", function(txt)
            local idx
            local n = tonumber(strtrim(txt or ""))
            if n then
                idx = {}
                for i = math.max(1, #list - n + 1), #list do idx[#idx + 1] = i end
            else
                idx = ParseRanks(txt, #list)
            end
            if #idx == 0 then return end
            local q = { format("[死亡回溯] %s（上一次滿血到死亡，%.1f 秒）", name or "?", -(list[1].dt or 0)) }
            local MISS = { ABSORB = "吸收", BLOCK = "格擋", DODGE = "閃躲", PARRY = "招架", MISS = "未命中",
                RESIST = "抵抗", IMMUNE = "免疫", DEFLECT = "偏斜", EVADE = "閃避", REFLECT = "反射" }
            for _, i in ipairs(idx) do
                local e = list[i]
                local hp = e.hp and format("[%d%%] ", e.hp * 100 + 0.5) or ""
                local s
                if e.k == "dmg" then
                    s = format("-%s %s 的 %s%s", Num(e.amt or 0), e.src or "?", e.spell or "?", (e.ok and e.ok > 0) and ("（過量 " .. Num(e.ok) .. "）") or "")
                elseif e.k == "heal" then
                    s = format("+%s %s 的 %s", Num((e.amt or 0) - (e.ok or 0)), e.src or "?", e.spell or "?")
                elseif e.k == "miss" then
                    s = format("%s %s 的 %s", MISS[e.miss] or tostring(e.miss), e.src or "?", e.spell or "?")
                else
                    s = format("保命：%s", e.spell or "?")
                end
                q[#q + 1] = format("%.1f秒 %s%s", e.dt or 0, hp, s)
            end
            return q
        end)
end
-- 輸出視窗（可全選複製）
function M:ShowExport(text)
    if not self.expWin then
        local f = P.Window("DUIPlusMeterExport", "戰鬥紀錄輸出（Ctrl+A 全選、Ctrl+C 複製）", 640, 480)
        local sf = CreateFrame("ScrollFrame", "DUIPlusMeterExportScroll", f.content, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 0, 0)
        sf:SetPoint("BOTTOMRIGHT", -24, 0)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(600)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        sf:SetScrollChild(eb)
        f.eb = eb
        self.expWin = f
    end
    self.expWin.eb:SetText(text or "")
    self.expWin:Show()
    self.expWin.eb:SetFocus()
    self.expWin.eb:HighlightText()
end

function M:Toggle()
    if not self.win then self:BuildWindow() end
    if self.win:IsShown() then self.win:Hide() else self.win:Show() self:Refresh() end
end

------------------------------------------------------------
-- 封存：想留下來的戰鬥移到封存（不佔一般紀錄的筆數）
--   遊戲裡：先放在 DUIPlusMeterLog.archiveOut（還沒存成檔案的）
--   關遊戲後 SeqCastSync 把它們搬到「遊戲資料夾\戰鬥紀錄封存\帳號\」（一場一個檔），並從存檔拿掉（存檔變小）
--   按「封存」按鈕時才載入封存檔（Plus_Meter_Archive 插件，平常不載入），所有帳號封存的都看得到
------------------------------------------------------------
local function MyAccount()
    local a = (GetCVar("accountName") or ""):upper():gsub("[^A-Z0-9_]", "")
    return a ~= "" and a or nil
end

function M:ArchiveSeg(s)
    if not s or s.live then return end
    local log = DUIPlusMeterLog
    log.archiveOut = log.archiveOut or {}
    log.archiveMeta = log.archiveMeta or {}
    local aid = format("%d_%04d", time(), math.random(0, 9999))
    log.archiveOut[aid] = s
    log.archiveMeta[aid] = { name = s.name, date = s.date, ts = s.ts, dur = s.dur, boss = s.boss, result = s.result,
        zone = s.zone, overall = s.overall, fights = s.fights, by = UnitName("player"), acc = MyAccount() }
    for i, x in ipairs(segs) do
        if x == s then
            table.remove(segs, i)
            if view.seg > i then view.seg = view.seg - 1 end
            break
        end
    end
    if s == overall then overall = nil end
    if view.seg > #segs then view.seg = math.max(1, #segs) end
    P.Print("已封存：" .. SegTitle(s) .. "（關遊戲後存到「戰鬥紀錄封存」資料夾；按戰鬥紀錄的「封存」看）")
    self:Refresh()
    if self.archWin and self.archWin:IsShown() then self:RefreshArchive() end
end

-- 全部封存：這次還沒存成檔案的 ＋ 封存檔裡的（已經按刪除的不算）
local function ArchiveList()
    local log = DUIPlusMeterLog
    local del = log.archiveDel or {}
    local list = {}
    for aid, s in pairs(log.archiveOut or {}) do
        local m = (log.archiveMeta or {})[aid] or {}
        list[#list + 1] = { aid = aid, meta = m, seg = s, pending = true }
    end
    if type(DUIPlusArchive) == "table" then
        for _, e in ipairs(DUIPlusArchive.list or {}) do
            if not del[e.aid] and not (log.archiveOut or {})[e.aid] then list[#list + 1] = e end
        end
    end
    table.sort(list, function(a, b) return (a.meta.ts or 0) > (b.meta.ts or 0) end)
    return list
end

local ARCH_ROWS = 18
function M:RefreshArchive()
    local w = self.archWin
    if not w then return end
    local list = ArchiveList()
    w.list = list
    w.off = math.max(0, math.min(w.off or 0, #list - ARCH_ROWS))
    for i = 1, ARCH_ROWS do
        local r, e = w.rows[i], list[i + w.off]
        r.e = e
        if e then
            local m = e.meta
            r.left:SetText(SegTitle(m) .. "  |cff888888" .. (m.date or "") .. "|r")
            r.right:SetText("|cff888888" .. (m.by or "?") .. (m.acc and ("-" .. m.acc) or "") ..
                (e.pending and "　|cffffd100（待存檔）|r" or "") .. "|r")
            r.sel:SetShown(view.archived ~= nil and (view.archived == e.seg))
            r:Show()
        else
            r:Hide()
        end
    end
    w.info:SetText(#list == 0 and "還沒有封存的戰鬥。點戰鬥紀錄上方的戰鬥名稱 →「封存目前這一場」。"
        or format("共 %d 場（滾輪捲動）。點一場就在戰鬥紀錄視窗打開；待存檔的關遊戲後會存成檔案。", #list))
end

function M:ToggleArchive()
    if not self.archWin then
        local w = P.Window("DUIPlusMeterArchive", "封存的戰鬥", 560, 40 + ARCH_ROWS * 22 + 50)
        self.archWin = w
        local c = w.content
        w.rows = {}
        for i = 1, ARCH_ROWS do
            local r = CreateFrame("Button", nil, c)
            r:SetHeight(20)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
            r:SetPoint("RIGHT", c, "RIGHT", -60, 0)
            P.Skin(r, T.tab, T.border)
            r.sel = r:CreateTexture(nil, "BACKGROUND")
            r.sel:SetAllPoints()
            r.sel:SetTexture(0.8, 0.6, 1, 0.25)
            r.sel.SetShown = function(t, v) if v then t:Show() else t:Hide() end end
            r.left = P.Text(r, 12, 1, 0.82, 0)
            r.left:SetPoint("LEFT", 6, 0)
            r.left:SetWidth(320)
            r.right = P.Text(r, 11)
            r.right:SetPoint("RIGHT", -6, 0)
            r.right:SetJustifyH("RIGHT")
            r:SetScript("OnClick", function(self)
                local e = self.e
                if not e then return end
                local s = e.seg
                if not s and e.load then
                    local ok, v = pcall(e.load)
                    if ok and type(v) == "table" then s = v e.seg = v end
                end
                if not s then P.Print("這場封存讀取失敗。") return end
                view.archived = s
                view.player, view.offBars, view.offDetail, view.offMobs = nil, 0, 0, 0
                wipe(view.sel)
                if not M.win then M:BuildWindow() end
                if not M.win:IsShown() then M.win:Show() end
                M:Refresh()
                M:RefreshArchive()
            end)
            r.del = P.Button(c, "刪除", 52, 20, function(self)
                local e = r.e
                if not e then return end
                StaticPopupDialogs["DUIPLUS_METER_ARCH_DEL"] = {
                    text = "刪除這場封存？\n" .. SegTitle(e.meta), button1 = YES, button2 = NO,
                    timeout = 0, whileDead = 1, hideOnEscape = 1,
                    OnAccept = function()
                        local log = DUIPlusMeterLog
                        if e.pending then
                            log.archiveOut[e.aid], (log.archiveMeta or {})[e.aid] = nil, nil
                        else
                            -- 封存檔關遊戲後由 SeqCastSync 刪掉（每個帳號都會跟著不見）
                            log.archiveDel = log.archiveDel or {}
                            log.archiveDel[e.aid] = true
                        end
                        if view.archived and view.archived == e.seg then view.archived = nil M:Refresh() end
                        M:RefreshArchive()
                    end,
                }
                StaticPopup_Show("DUIPLUS_METER_ARCH_DEL")
            end)
            r.del:SetPoint("LEFT", r, "RIGHT", 6, 0)
            r:HookScript("OnShow", function() r.del:Show() end)
            r:HookScript("OnHide", function() r.del:Hide() end)
            w.rows[i] = r
        end
        w.info = P.Text(c, 11, 0.7, 0.7, 0.7)
        w.info:SetPoint("BOTTOMLEFT", 0, 0)
        w.info:SetWidth(540)
        c:EnableMouseWheel(true)
        c:SetScript("OnMouseWheel", function(_, d)
            w.off = math.max(0, (w.off or 0) - d * 3)
            M:RefreshArchive()
        end)
        w.OnShowHook = function()
            -- 這時才讀封存檔（平常不載入，不佔記憶體）
            if not (IsAddOnLoaded and IsAddOnLoaded("Plus_Meter_Archive")) and LoadAddOn then
                local ok, why = LoadAddOn("Plus_Meter_Archive")
                if not ok and why then P.Print("封存檔沒有載入（" .. tostring(why) .. "）：要先關掉遊戲再開一次，或在插件清單勾選「Plus 戰鬥紀錄封存」。") end
            end
            M:RefreshArchive()
        end
    end
    if self.archWin:IsShown() then self.archWin:Hide() else self.archWin:Show() end
end

------------------------------------------------------------
-- 浮動視窗（像 Details!）：天賦圖示＋名字＋秒傷（總量），背景是職業色進度條，每 0.5 秒更新
--   拖曳標題移動、右下角拖曳改大小、Ctrl＋滾輪放大縮小、滾輪捲動
--   右鍵：換顯示內容（DPS／治療／承受傷害／施法／打斷／驅散／死亡）、換戰鬥、新增／關閉視窗、鎖定
--   左鍵點玩家：打開詳細紀錄（技能、輪循）
------------------------------------------------------------
local barWins = {}
local BAR_H = 16
local menuFrame

local function BarValue(p, mode)
    if mode == "dmg" then return p.dmg or 0 end
    if mode == "heal" then return p.heal or 0 end
    if mode == "taken" then return p.taken or 0 end
    if mode == "casts" then return p.casts or 0 end
    return p[mode] or 0
end

local function BarSeg(cfg)
    if cfg.segTs then
        for i, s in ipairs(segs) do if s.ts == cfg.segTs then return s, i end end
    end
    return segs[1], 1
end

local function BarRow(f, n)
    local r = f.rows[n]
    if r then return r end
    r = CreateFrame("Button", nil, f)
    r:SetHeight(BAR_H)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetWidth(BAR_H)
    r.icon:SetHeight(BAR_H)
    r.icon:SetPoint("LEFT")
    r.bar = CreateFrame("StatusBar", nil, r)
    r.bar:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 1, 0)
    r.bar:SetPoint("BOTTOMRIGHT")
    r.bar:SetStatusBarTexture(P.FLAT)
    r.bar:SetMinMaxValues(0, 1)
    r.bg = r.bar:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetTexture(P.FLAT)
    r.bg:SetVertexColor(0.1, 0.1, 0.1, 0.6)
    r.val = P.Text(r.bar, 11)
    r.val:SetPoint("RIGHT", -3, 0)
    r.val:SetJustifyH("RIGHT")
    r.name = P.Text(r.bar, 11)
    r.name:SetPoint("LEFT", 3, 0)
    r.name:SetPoint("RIGHT", r.val, "LEFT", -4, 0)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" then M:BarMenu(f) return end
        local cfg = M.db.bars[f.id]
        if cfg.mode == "threat" then return end
        local _, idx = BarSeg(cfg)
        if not M.win then M:BuildWindow() end
        view.seg, view.player, view.mode, view.offDetail = idx, self.player, cfg.mode or "dmg", 0
        wipe(view.sel)
        M.win:Show()
        M:Refresh()
    end)
    r:SetScript("OnEnter", function(self)
        local cfg = M.db.bars[f.id]
        if cfg.mode == "threat" and self.threat then
            local e = self.threat
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(e.name, ClassColor(e.class))
            GameTooltip:AddDoubleLine("仇恨值", Num(e.v), 1, 1, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine("拉怪進度", format("%.0f%%", e.pct), 1, 1, 1, 1, 1, 1)
            GameTooltip:AddLine(e.tanking and "怪正在打他" or "到 100% 就會把怪拉走（近戰 110%、遠程 130% 的仇恨）", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
            return
        end
        local seg = BarSeg(cfg)
        local p = seg and self.player and seg.players[self.player]
        if not p then return end
        local mode = cfg.mode or "dmg"
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(self.player .. "（" .. ClassName(p.class) .. (TalentText(p) and ("-" .. TalentText(p)) or "") .. "）", ClassColor(p.class))
        local saved = view.sel
        view.sel = {}
        local list = SortedSpells(PlayerSpells(p, mode), mode)
        view.sel = saved
        local sum = 0
        for _, e in ipairs(list) do sum = sum + e.v end
        for k = 1, math.min(10, #list) do
            local e = list[k]
            GameTooltip:AddDoubleLine(e.name, format("%s (%.1f%%)", COUNT_MODE[mode] and e.v or Num(e.v), sum > 0 and e.v / sum * 100 or 0),
                1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine("左鍵：詳細紀錄（技能、輪循）　右鍵：選單", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.rows[n] = r
    return r
end

-- 仇恨（目前目標）：團隊每個人（含寵物）對目前目標的仇恨，用遊戲內建的 UnitDetailedThreatSituation（Omen 也是這樣做）
local function ThreatList()
    local list = {}
    if not (UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")) then return list end
    local seen = {}
    local function add(unit)
        if not UnitExists(unit) then return end
        local guid = UnitGUID(unit)
        if not guid or seen[guid] then return end
        seen[guid] = true
        local isTanking, status, pct, _, value = UnitDetailedThreatSituation(unit, "target")
        if value and value > 0 then
            local _, class = UnitClass(unit)
            local name = UnitName(unit)
            if not UnitIsPlayer(unit) then
                local owner = unit:gsub("pet", "")
                owner = (owner == "" and "player") or owner
                name = name .. "（" .. (UnitName(owner) or "寵物") .. "）"
                class = select(2, UnitClass(owner))
            end
            list[#list + 1] = { name = name, class = class, v = value / 100, pct = pct or 0, tanking = isTanking, status = status or 0,
                me = UnitIsUnit(unit, "player") }
        end
    end
    add("player")
    add("pet")
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do add("raid" .. i) add("raidpet" .. i) end
    else
        for i = 1, GetNumPartyMembers() do add("party" .. i) add("partypet" .. i) end
    end
    table.sort(list, function(a, b) return a.v > b.v end)
    return list
end

function M:RefreshThreatBar(f, cfg)
    local tname = UnitExists("target") and UnitName("target")
    f.title.text:SetText("仇恨：" .. (tname or "沒有目標"))
    f.title.time:SetText("")
    local n = math.max(1, math.floor((f:GetHeight() - 19) / (BAR_H + 1)))
    local list = ThreatList()
    cfg.off = math.min(cfg.off or 0, math.max(0, #list - n))
    local top = list[1] and list[1].v or 1
    for i = 1, math.max(n, #f.rows) do
        local e = (i <= n) and list[i + cfg.off]
        local r = e and BarRow(f, i) or f.rows[i]
        if r then
            if e then
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -18 - (i - 1) * (BAR_H + 1))
                r:SetPoint("RIGHT", f, "RIGHT", -1, 0)
                local tex, l, rr, tt, b = PlayerIcon(e.name, { class = e.class })
                r.icon:SetTexture(tex)
                r.icon:SetTexCoord(l, rr, tt, b)
                local cr, cg, cb = ClassColor(e.class)
                r.bar:SetStatusBarColor(cr, cg, cb, e.me and 1 or 0.75)
                r.bar:SetValue(e.v / top)
                -- 坦＝怪正在打他；百分比＝離拉到怪還差多少（100% 就會拉走）
                r.name:SetText(format("%d. %s%s", i + cfg.off, e.tanking and "|cffff4040[坦]|r " or "", e.name))
                local pc = e.pct >= 100 and "|cffff4040" or (e.pct >= 80 and "|cffffd100" or "|cffffffff")
                r.val:SetText(format("%s%.0f%%|r (%s)", pc, e.pct, Num(e.v)))
                r.player = nil
                r.threat = e
                r:Show()
            else
                r:Hide()
            end
        end
    end
    if not f.emptyText then
        f.emptyText = P.Text(f, 11, 0.6, 0.6, 0.6)
        f.emptyText:SetPoint("TOPLEFT", 6, -24)
        f.emptyText:SetPoint("RIGHT", -6, 0)
        f.emptyText:SetJustifyH("LEFT")
    end
    if #list == 0 then
        f.emptyText:SetText(tname and "還沒有人對這個目標產生仇恨" or "選取一個敵人就會顯示團隊對它的仇恨")
        f.emptyText:Show()
    else
        f.emptyText:Hide()
    end
end

function M:RefreshBar(f)
    local cfg = M.db.bars[f.id]
    if not cfg or not f:IsShown() then return end
    if f.emptyText then f.emptyText:Hide() end
    if cfg.mode == "threat" then return self:RefreshThreatBar(f, cfg) end
    local seg = BarSeg(cfg)
    local mode = cfg.mode or "dmg"
    f.title.text:SetText((mode == "dmg" and "DPS" or MODE_NAME[mode]) .. (seg and ("：" .. (seg.name or "")) or ""))
    f.title.time:SetText(seg and ((seg.live and "|cff33ff33" or "|cffaaaaaa") .. Clock(seg.dur) .. "|r") or "")
    local n = math.max(1, math.floor((f:GetHeight() - 19) / (BAR_H + 1)))
    local list = {}
    if seg then
        for name, p in pairs(seg.players) do
            if not p.spec and specOf[name] then p.spec = specOf[name] end
            local v = BarValue(p, mode)
            if v > 0 then list[#list + 1] = { name = name, p = p, v = v } end
        end
        table.sort(list, function(a, b) return a.v > b.v end)
    end
    cfg.off = math.min(cfg.off or 0, math.max(0, #list - n))
    local dur = seg and math.max(seg.dur or 1, 1) or 1
    local top = list[1] and list[1].v or 1
    for i = 1, math.max(n, #f.rows) do
        local e = (i <= n) and list[i + cfg.off]
        local r = e and BarRow(f, i) or f.rows[i]
        if r then
            if e then
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -18 - (i - 1) * (BAR_H + 1))
                r:SetPoint("RIGHT", f, "RIGHT", -1, 0)
                local tex, l, rr, t, b = PlayerIcon(e.name, e.p)
                r.icon:SetTexture(tex)
                r.icon:SetTexCoord(l, rr, t, b)
                local cr, cg, cb = ClassColor(e.p.class)
                r.bar:SetStatusBarColor(cr, cg, cb, 0.85)
                r.bar:SetValue(e.v / top)
                r.name:SetText(format("%d. %s", i + cfg.off, e.name))
                if COUNT_MODE[mode] then
                    r.val:SetText(format("%d", e.v))
                else
                    r.val:SetText(format("%s (%s)", Num(e.v / dur), Num(e.v)))
                end
                r.player = e.name
                r:Show()
            else
                r:Hide()
            end
        end
    end
end

function M:RefreshBars()
    for _, f in pairs(barWins) do if f:IsShown() then self:RefreshBar(f) end end
end

local function SaveBarPos(f)
    local cfg = M.db.bars[f.id]
    local p, _, rp, x, y = f:GetPoint()
    cfg.pos = { p, rp, x, y }
    cfg.w, cfg.h = f:GetWidth(), f:GetHeight()
end

function M:BuildBarWindow(i)
    local cfg = M.db.bars[i]
    local f = barWins[i]
    if not f then
        f = CreateFrame("Frame", "DUIPlusMeterBars" .. i, UIParent)
        f.id, f.rows = i, {}
        f:SetMovable(true)
        f:SetResizable(true)
        f:SetClampedToScreen(true)
        f:SetMinResize(140, 52)
        f:SetMaxResize(700, 900)
        f:SetFrameStrata("LOW") -- 低於所有介面視窗
        f:EnableMouse(true)
        P.Skin(f, { 0, 0, 0, 0.55 }, { 0, 0, 0, 0.9 })
        local title = CreateFrame("Button", nil, f)
        title:SetPoint("TOPLEFT", 1, -1)
        title:SetPoint("TOPRIGHT", -1, -1)
        title:SetHeight(16)
        P.Skin(title, T.title, { 0, 0, 0, 0 })
        local line = title:CreateTexture(nil, "OVERLAY")
        line:SetTexture(P.FLAT)
        line:SetVertexColor(unpack(T.accent))
        line:SetPoint("TOPLEFT", title, "BOTTOMLEFT")
        line:SetPoint("TOPRIGHT", title, "BOTTOMRIGHT")
        line:SetHeight(1)
        title.time = P.Text(title, 11, 1, 1, 1)
        title.time:SetPoint("RIGHT", -4, 0)
        title.time:SetJustifyH("RIGHT")
        title.text = P.Text(title, 11, 0.6, 0.8, 1)
        title.text:SetPoint("LEFT", 4, 0)
        title.text:SetPoint("RIGHT", title.time, "LEFT", -4, 0)
        title:RegisterForDrag("LeftButton")
        title:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        title:SetScript("OnDragStart", function() if not M.db.bars[f.id].locked then f:StartMoving() end end)
        title:SetScript("OnDragStop", function() f:StopMovingOrSizing() SaveBarPos(f) end)
        title:SetScript("OnClick", function(self, button)
            if button == "RightButton" then M:BarMenu(f) else M:Toggle() end
        end)
        title:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("戰鬥紀錄")
            GameTooltip:AddLine("左鍵：打開詳細紀錄　右鍵：選單（換顯示內容、換戰鬥、新增視窗）", 1, 1, 1, true)
            GameTooltip:AddLine("拖曳標題：移動　右下角：改大小　Ctrl＋滾輪：放大縮小", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        title:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.title = title
        local grip = CreateFrame("Button", nil, f)
        grip:SetWidth(12)
        grip:SetHeight(12)
        grip:SetPoint("BOTTOMRIGHT", -1, 1)
        grip:SetFrameLevel(f:GetFrameLevel() + 10)
        grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
        grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
        grip:SetScript("OnMouseDown", function() if not M.db.bars[f.id].locked then f:StartSizing("BOTTOMRIGHT") end end)
        grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing() SaveBarPos(f) M:RefreshBar(f) end)
        f.grip = grip
        f:SetScript("OnSizeChanged", function() M:RefreshBar(f) end)
        f:EnableMouseWheel(true)
        f:SetScript("OnMouseWheel", function(self, d)
            local c = M.db.bars[f.id]
            if IsControlKeyDown() then
                c.scale = math.max(0.5, math.min(2.5, (c.scale or 1) + d * 0.05))
                f:SetScale(c.scale)
            else
                c.off = math.max(0, (c.off or 0) - d)
            end
            M:RefreshBar(f)
        end)
        f:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then M:BarMenu(f) end end)
        barWins[i] = f
    end
    f:SetWidth(cfg.w or 240)
    f:SetHeight(cfg.h or 175)
    f:SetScale(cfg.scale or 1)
    f:ClearAllPoints()
    if cfg.pos then
        f:SetPoint(cfg.pos[1], UIParent, cfg.pos[2], cfg.pos[3], cfg.pos[4])
    else
        f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -260 - (i - 1) * 250, 200)
    end
    if cfg.locked then f.grip:Hide() else f.grip:Show() end
    if cfg.hidden then f:Hide() else f:Show() self:RefreshBar(f) end
    return f
end

function M:NewBarWindow(mode)
    local bars = M.db.bars
    local idx
    for i, c in ipairs(bars) do if c.hidden then idx = i break end end
    if idx then
        bars[idx].hidden = nil
        bars[idx].mode = mode or bars[idx].mode
    else
        bars[#bars + 1] = { mode = mode or "heal" }
        idx = #bars
    end
    self:BuildBarWindow(idx)
end

function M:ToggleBars()
    local anyShown = false
    for _, c in ipairs(M.db.bars) do if not c.hidden then anyShown = true end end
    if anyShown then
        for i, c in ipairs(M.db.bars) do c.hidden = true if barWins[i] then barWins[i]:Hide() end end
        P.Print("浮動戰鬥紀錄：隱藏（Shift＋點小地圖按鈕或 /dmeter bars 再顯示）")
    else
        if #M.db.bars == 0 then M.db.bars[1] = { mode = "dmg" } end
        M.db.bars[1].hidden = nil
        self:BuildBarWindow(1)
    end
end

function M:BarMenu(f)
    local cfg = M.db.bars[f.id]
    menuFrame = menuFrame or CreateFrame("Frame", "DUIPlusMeterMenu", UIParent, "UIDropDownMenuTemplate")
    local menu = { { text = "顯示內容", isTitle = true, notCheckable = true } }
    for _, m in ipairs(MODES) do
        menu[#menu + 1] = { text = (m == "dmg") and "DPS（秒傷／總傷）" or MODE_NAME[m], checked = (cfg.mode or "dmg") == m,
            func = function() cfg.mode = m cfg.off = 0 M:RefreshBar(f) end }
    end
    menu[#menu + 1] = { text = "仇恨（目前目標，即時）", checked = cfg.mode == "threat",
        func = function() cfg.mode = "threat" cfg.off = 0 M:RefreshBar(f) end }
    menu[#menu + 1] = { text = "戰鬥", isTitle = true, notCheckable = true }
    menu[#menu + 1] = { text = "目前／最新一場（自動跟著新戰鬥）", checked = not cfg.segTs,
        func = function() cfg.segTs = nil cfg.off = 0 M:RefreshBar(f) end }
    for i = 1, math.min(#segs, 12) do
        local s = segs[i]
        menu[#menu + 1] = { text = format("%d. %s", i, SegTitle(s)), checked = cfg.segTs ~= nil and cfg.segTs == s.ts,
            func = function() cfg.segTs = s.ts cfg.off = 0 M:RefreshBar(f) end }
    end
    menu[#menu + 1] = { text = "視窗", isTitle = true, notCheckable = true }
    menu[#menu + 1] = { text = "新增一個浮動視窗", notCheckable = true, func = function() M:NewBarWindow("heal") end }
    menu[#menu + 1] = { text = "新增一個仇恨視窗（目前目標）", notCheckable = true, func = function() M:NewBarWindow("threat") end }
    menu[#menu + 1] = { text = "鎖定位置與大小", checked = cfg.locked, func = function()
        cfg.locked = not cfg.locked
        M:BuildBarWindow(f.id)
    end }
    menu[#menu + 1] = { text = "縮放還原為 100%", notCheckable = true, func = function() cfg.scale = 1 f:SetScale(1) end }
    menu[#menu + 1] = { text = "廣播排名到聊天…", notCheckable = true, func = function()
        local mode = cfg.mode or "dmg"
        if mode == "threat" then mode = "dmg" end
        M:ShowReport((BarSeg(cfg)), mode)
    end }
    menu[#menu + 1] = { text = "打開詳細紀錄", notCheckable = true, func = function() if not (M.win and M.win:IsShown()) then M:Toggle() end end }
    menu[#menu + 1] = { text = "關閉這個視窗", notCheckable = true, func = function() cfg.hidden = true f:Hide() end }
    EasyMenu(menu, menuFrame, "cursor", 0, 0, "MENU")
end

function M:BuildBars()
    M.db.bars = M.db.bars or { { mode = "dmg" } }
    for i in ipairs(M.db.bars) do self:BuildBarWindow(i) end
end

------------------------------------------------------------
-- 給其他插件用（例如 /sc）：DUIPlusMeterAPI.GetSegments()（不能叫 DUIPlusMeter，那是視窗的名字）、GetRotation(段落, 玩家, {怪物=true})
------------------------------------------------------------
DUIPlusMeterAPI = {
    GetSegments = function() return segs end,
    GetRotation = function(segIndex, name, mobs)
        local seg = segs[segIndex or 1]
        local p = seg and seg.players[name]
        if not p then return nil end
        if not mobs or not next(mobs) then return p.rot end
        local out = {}
        for _, r in ipairs(p.rot) do if mobs[r[3]] or r[4] == 0 then out[#out + 1] = r end end
        return out
    end,
    Export = function(segIndex, name) return segs[segIndex or 1] and M:ExportText(segs[segIndex or 1], name) end,
}

function M:Init()
    DUIPlusMeterLog = DUIPlusMeterLog or {}
    DUIPlusMeterLog.segments = DUIPlusMeterLog.segments or {}
    segs = DUIPlusMeterLog.segments
    -- 重新載入後，進行中的段落已經無法接續
    for _, s in ipairs(segs) do s.live = nil s.dbmLive = nil end
end

function M:Enable()
    ev:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
    ev:RegisterEvent("RAID_ROSTER_UPDATE")
    ev:RegisterEvent("UNIT_PET")
    ev:Show()
    ev:RegisterEvent("PLAYER_TALENT_UPDATE")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    ScanRoster()
    HookDBM()
    if LGT and not self.lgtHooked then
        self.lgtHooked = true
        LGT.RegisterCallback(M, "LibGroupTalents_Update", function(e, guid, unit)
            if unit then
                ScanTalents(unit)
                ScanSpec(unit)
            end
        end)
    end
    self:BuildBars()
    if not self.mm then
        self.mm = P.MinimapButton("meter", "Interface\\Icons\\Ability_Warrior_BattleShout", "戰鬥紀錄",
            { "左鍵：打開詳細戰鬥紀錄（技能、輪循、怪物篩選）", "Shift＋左鍵：顯示／隱藏浮動 DPS 視窗",
                "浮動視窗右鍵：換顯示內容、換戰鬥、新增視窗" }, function()
                if IsShiftKeyDown() then M:ToggleBars() else M:Toggle() end
            end, 165)
    end
end

function M:Disable()
    ev:UnregisterAllEvents()
    ev:Hide()
    if cur then EndSeg() end
    if self.win then self.win:Hide() end
    for _, f in pairs(barWins) do f:Hide() end
end

function M:OpenButton() self:Toggle() end

SLASH_DUIPLUSMETER1 = "/duimeter"
SLASH_DUIPLUSMETER2 = "/dmeter"
SlashCmdList.DUIPLUSMETER = function(msg)
    msg = (msg or ""):lower()
    if msg:find("bars") then M:ToggleBars()
    elseif msg:find("new") then M:NewBarWindow("heal")
    else M:Toggle() end
end
