------------------------------------------------------------
-- 施法延遲（讀條紅區）：自己施法條的尾端畫出「網路延遲」那一段紅色
--   走進紅區就可以按下一個技能（技能會先排隊，不會打斷這一個）；引導法術（心靈鞭笞…）每一跳都畫，方便斷法
--   不綁任何施法條：開始讀條時找畫面上「進度跟自己施法時間一樣」的進度條，就畫在它上面
--     （遊戲原本的施法條、DragonUI、ElvUI、Quartz…都可以；找到的會記住，下次直接用）
--   走進紅區可以播音效；引導法術另外畫出每一跳的分隔線
--   從 DragonUI 的施法條拆出來；DragonUI 施法條自己的紅區開著時，那條就不重複畫
------------------------------------------------------------
local P = DUIPlus
local T = P.T

local M = P.RegisterModule("castlat", "施法延遲",
    "自己施法條尾端顯示網路延遲的紅區（走進紅區就能按下一個技能）、引導法術每一跳的位置；任何施法條都能用。/clat", {
        defaults = { color = "red", alpha = 0.6, ticks = true, sound = false, soundKey = "tick", maxRatio = 40 },
    })

-- 引導法術一次幾跳（照 DragonUI）
local CHANNEL_TICKS_DATA = {
    -- DEATHKNIGHT
    { id = 42650, ticks = 8 }, -- Army of the Dead
    -- DRUID
    { id = 16914, ticks = 10 }, -- Hurricane Rank 1
    { id = 17401, ticks = 10 }, -- Hurricane Rank 2
    { id = 17402, ticks = 10 }, -- Hurricane Rank 3
    { id = 27012, ticks = 10 }, -- Hurricane Rank 4
    { id = 48467, ticks = 10 }, -- Hurricane Rank 5
    { id = 740, ticks = 4 }, -- Tranquility Rank 1
    { id = 8918, ticks = 4 }, -- Tranquility Rank 2
    { id = 9862, ticks = 4 }, -- Tranquility Rank 3
    { id = 9863, ticks = 4 }, -- Tranquility Rank 4
    { id = 26983, ticks = 4 }, -- Tranquility Rank 5
    { id = 48446, ticks = 4 }, -- Tranquility Rank 6
    { id = 48447, ticks = 4 }, -- Tranquility Rank 7
    -- HUNTER
    { id = 53426, ticks = 5 }, -- Lick Your Wounds
    { id = 50245, ticks = 4 }, -- Pin Rank 1
    { id = 53544, ticks = 4 }, -- Pin Rank 2
    { id = 53545, ticks = 4 }, -- Pin Rank 3
    { id = 53546, ticks = 4 }, -- Pin Rank 4
    { id = 53547, ticks = 4 }, -- Pin Rank 5
    { id = 53548, ticks = 4 }, -- Pin Rank 6
    { id = 1510, ticks = 6 }, -- Volley Rank 1
    { id = 14294, ticks = 6 }, -- Volley Rank 2
    { id = 14295, ticks = 6 }, -- Volley Rank 3
    { id = 27022, ticks = 6 }, -- Volley Rank 4
    { id = 58431, ticks = 6 }, -- Volley Rank 5
    { id = 58434, ticks = 6 }, -- Volley Rank 6
    -- MAGE
    { id = 5143, ticks = 3 }, -- Arcane Missiles Rank 1
    { id = 5144, ticks = 4 }, -- Arcane Missiles Rank 2
    { id = 5145, ticks = 5 }, -- Arcane Missiles Rank 3
    { id = 8416, ticks = 5 }, -- Arcane Missiles Rank 4
    { id = 8417, ticks = 5 }, -- Arcane Missiles Rank 5
    { id = 10211, ticks = 5 }, -- Arcane Missiles Rank 6
    { id = 10212, ticks = 5 }, -- Arcane Missiles Rank 7
    { id = 25345, ticks = 5 }, -- Arcane Missiles Rank 8
    { id = 27075, ticks = 5 }, -- Arcane Missiles Rank 9
    { id = 38699, ticks = 5 }, -- Arcane Missiles Rank 10
    { id = 38704, ticks = 5 }, -- Arcane Missiles Rank 11
    { id = 42843, ticks = 5 }, -- Arcane Missiles Rank 12
    { id = 42846, ticks = 5 }, -- Arcane Missiles Rank 13
    { id = 10, ticks = 8 }, -- Blizzard Rank 1
    { id = 6141, ticks = 8 }, -- Blizzard Rank 2
    { id = 8427, ticks = 8 }, -- Blizzard Rank 3
    { id = 10185, ticks = 8 }, -- Blizzard Rank 4
    { id = 10186, ticks = 8 }, -- Blizzard Rank 5
    { id = 10187, ticks = 8 }, -- Blizzard Rank 6
    { id = 27085, ticks = 8 }, -- Blizzard Rank 7
    { id = 42939, ticks = 8 }, -- Blizzard Rank 8
    { id = 42940, ticks = 8 }, -- Blizzard Rank 9
    { id = 12051, ticks = 4 }, -- Evocation
    -- PRIEST
    { id = 64843, ticks = 4 }, -- Divine Hymn Rank 1
    { id = 64901, ticks = 4 }, -- Hymn of Hope
    { id = 15407, ticks = 3 }, -- Mind Flay Rank 1
    { id = 17311, ticks = 3 }, -- Mind Flay Rank 2
    { id = 17312, ticks = 3 }, -- Mind Flay Rank 3
    { id = 17313, ticks = 3 }, -- Mind Flay Rank 4
    { id = 17314, ticks = 3 }, -- Mind Flay Rank 5
    { id = 18807, ticks = 3 }, -- Mind Flay Rank 6
    { id = 25387, ticks = 3 }, -- Mind Flay Rank 7
    { id = 48155, ticks = 3 }, -- Mind Flay Rank 8
    { id = 48156, ticks = 3 }, -- Mind Flay Rank 9
    { id = 48045, ticks = 5 }, -- Mind Sear Rank 1
    { id = 53023, ticks = 5 }, -- Mind Sear Rank 2
    { id = 47757, ticks = 2 }, -- Penance Rank 1
    { id = 47758, ticks = 2 }, -- Penance Rank 1
    { id = 52986, ticks = 2 }, -- Penance Rank 2
    { id = 52987, ticks = 2 }, -- Penance Rank 3
    { id = 52988, ticks = 2 }, -- Penance Rank 4
    { id = 53001, ticks = 2 }, -- Penance Rank 2
    { id = 53002, ticks = 2 }, -- Penance Rank 3
    { id = 53003, ticks = 2 }, -- Penance Rank 4
    -- WARLOCK
    { id = 17767, ticks = 3 }, -- Consume Shadows Rank 1
    { id = 17850, ticks = 3 }, -- Consume Shadows Rank 2
    { id = 17851, ticks = 3 }, -- Consume Shadows Rank 3
    { id = 17852, ticks = 3 }, -- Consume Shadows Rank 4
    { id = 17853, ticks = 3 }, -- Consume Shadows Rank 5
    { id = 17854, ticks = 3 }, -- Consume Shadows Rank 6
    { id = 27272, ticks = 3 }, -- Consume Shadows Rank 7
    { id = 47987, ticks = 3 }, -- Consume Shadows Rank 8
    { id = 47988, ticks = 3 }, -- Consume Shadows Rank 9
    { id = 689, ticks = 5 }, -- Drain Life Rank 1
    { id = 699, ticks = 5 }, -- Drain Life Rank 2
    { id = 709, ticks = 5 }, -- Drain Life Rank 3
    { id = 7651, ticks = 5 }, -- Drain Life Rank 4
    { id = 11699, ticks = 5 }, -- Drain Life Rank 5
    { id = 11700, ticks = 5 }, -- Drain Life Rank 6
    { id = 27219, ticks = 5 }, -- Drain Life Rank 7
    { id = 27220, ticks = 5 }, -- Drain Life Rank 8
    { id = 47857, ticks = 5 }, -- Drain Life Rank 9
    { id = 5138, ticks = 5 }, -- Drain Mana
    { id = 1120, ticks = 5 }, -- Drain Soul Rank 1
    { id = 8288, ticks = 5 }, -- Drain Soul Rank 2
    { id = 8289, ticks = 5 }, -- Drain Soul Rank 3
    { id = 11675, ticks = 5 }, -- Drain Soul Rank 4
    { id = 27217, ticks = 5 }, -- Drain Soul Rank 5
    { id = 47855, ticks = 5 }, -- Drain Soul Rank 6
    { id = 755, ticks = 10 }, -- Health Funnel Rank 1
    { id = 3698, ticks = 10 }, -- Health Funnel Rank 2
    { id = 3699, ticks = 10 }, -- Health Funnel Rank 3
    { id = 3700, ticks = 10 }, -- Health Funnel Rank 4
    { id = 11693, ticks = 10 }, -- Health Funnel Rank 5
    { id = 11694, ticks = 10 }, -- Health Funnel Rank 6
    { id = 11695, ticks = 10 }, -- Health Funnel Rank 7
    { id = 27259, ticks = 10 }, -- Health Funnel Rank 8
    { id = 47856, ticks = 10 }, -- Health Funnel Rank 9
    { id = 1949, ticks = 15 }, -- Hellfire Rank 1
    { id = 11683, ticks = 15 }, -- Hellfire Rank 2
    { id = 11684, ticks = 15 }, -- Hellfire Rank 3
    { id = 27213, ticks = 15 }, -- Hellfire Rank 4
    { id = 47823, ticks = 15 }, -- Hellfire Rank 5
    { id = 5740, ticks = 4 }, -- Rain of Fire Rank 1
    { id = 6219, ticks = 4 }, -- Rain of Fire Rank 2
    { id = 11677, ticks = 4 }, -- Rain of Fire Rank 3
    { id = 11678, ticks = 4 }, -- Rain of Fire Rank 4
    { id = 27212, ticks = 4 }, -- Rain of Fire Rank 5
    { id = 47819, ticks = 4 }, -- Rain of Fire Rank 6
    { id = 47820, ticks = 4 }, -- Rain of Fire Rank 7
}
-- 名稱 → 跳數（沒有等級資訊時取這個名稱裡最大的）、「名稱|等級」→ 跳數
local CHANNEL_TICKS, CHANNEL_TICKS_RANK = {}, {}
for _, data in ipairs(CHANNEL_TICKS_DATA) do
    local name, rank = GetSpellInfo(data.id)
    if name then
        if not CHANNEL_TICKS[name] or data.ticks > CHANNEL_TICKS[name] then CHANNEL_TICKS[name] = data.ticks end
        if rank and rank ~= "" then CHANNEL_TICKS_RANK[name .. "|" .. rank] = data.ticks end
    end
end
local function ChannelTicks(name, rank)
    if not name then return nil end
    if rank and rank ~= "" and CHANNEL_TICKS_RANK[name .. "|" .. rank] then return CHANNEL_TICKS_RANK[name .. "|" .. rank] end
    return CHANNEL_TICKS[name]
end

local COLORS = {
    { "red", "紅", 1, 0.1, 0.1 }, { "orange", "橘", 1, 0.5, 0 }, { "yellow", "黃", 1, 0.9, 0.1 },
    { "green", "綠", 0.2, 1, 0.2 }, { "blue", "藍", 0.2, 0.6, 1 }, { "white", "白", 1, 1, 1 },
}
local function Color()
    for _, c in ipairs(COLORS) do
        if c[1] == M.db.color then return c[3], c[4], c[5] end
    end
    return 1, 0.1, 0.1
end
-- 走進紅區的音效（遊戲內建的聲音）
local SOUNDS = {
    { "tick", "滴答（短）", "Sound\\Interface\\iUiInterfaceButtonA.wav" },
    { "click", "按鍵聲", "Sound\\Interface\\uChatScrollButton.wav" },
    { "bell", "鈴聲", "Sound\\Interface\\AlarmClockWarning3.wav" },
    { "ding", "叮（任務完成）", "Sound\\Interface\\iQuestComplete.wav" },
    { "raid", "團隊警告", "Sound\\Interface\\RaidWarning.wav" },
}
local function PlaySound()
    for _, s in ipairs(SOUNDS) do
        if s[1] == M.db.soundKey then PlaySoundFile(s[3]) return end
    end
    PlaySoundFile(SOUNDS[1][3])
end

------------------------------------------------------------
-- 延遲：最後一次送出施法（UNIT_SPELLCAST_SENT，每按一次就更新）到開始讀條的時間（照 Gnosis）
--   沒有送出紀錄或不合理（超過 10 秒，例如召喚石）就用網路延遲
------------------------------------------------------------
local sentTime
local function MeasureLatency()
    if sentTime then
        local meas = GetTime() - sentTime
        if meas >= 0 and meas < 10 then return meas end
    end
    local _, _, ms = GetNetStats()
    return (ms or 0) / 1000
end

-- 這一次讀條：start／finish（秒）、channel、name、rank、ticks、lag（紅區秒數）
local cast

------------------------------------------------------------
-- 施法條：自動找
--   bars[框] = { dir = { cast = 1／-1, channel = 1／-1 }, zones = {材質…}, lines = {材質…} }
--     dir＝ 1：條往右長（結束在右邊）；-1：條往左縮（結束在左邊）
--   M.db.known[框名稱] = true：找到過的，下次直接用
------------------------------------------------------------
local bars = {}

local function Frac(f)
    local lo, hi = f:GetMinMaxValues()
    if not hi or not lo or hi <= lo then return nil end
    return (f:GetValue() - lo) / (hi - lo)
end
-- DragonUI 施法條自己的延遲紅區開著：那條不重複畫
local function Skip(f)
    local n = f:GetName()
    if n and n:find("^DragonUI") then
        local d = DragonUI and DragonUI.db and DragonUI.db.profile and DragonUI.db.profile.castbar
        if d and d.latency and d.latency.enabled then return true end
    end
    return false
end
local function Bar(f)
    local b = bars[f]
    if not b then
        b = { dir = {}, zones = {}, lines = {} }
        bars[f] = b
    end
    return b
end
local function Tex(f, list, i)
    local t = list[i]
    if not t then
        t = f:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        list[i] = t
    end
    return t
end
local function HideBar(b)
    for _, t in pairs(b.zones) do t:Hide() end
    for _, t in pairs(b.lines) do t:Hide() end
end
local function HideAll()
    for _, b in pairs(bars) do HideBar(b) end
end

-- 在一條施法條上畫：紅區（施法＝結束那一端；引導＝每一跳結束前）、引導的分隔線
local function Draw(f)
    local b = Bar(f)
    HideBar(b)
    if not cast or not f:IsVisible() or Skip(f) then return end
    local w, h = f:GetWidth() or 0, f:GetHeight() or 0
    local dur = cast.finish - cast.start
    if w <= 0 or dur <= 0 then return end
    local kind = cast.channel and "channel" or "cast"
    local dir = b.dir[kind] or (cast.channel and -1 or 1)
    local ticks = cast.channel and cast.ticks
    -- 紅區：最多佔整條的 maxRatio%；引導每一塊最多一跳間距的一半
    local ratio = math.min(cast.lag / dur, (M.db.maxRatio or 40) / 100)
    if ticks and ticks > 1 then ratio = math.min(ratio, 0.5 / ticks) end
    local px = math.max(1, w * ratio)
    local r, g, bl = Color()
    local a = M.db.alpha or 0.6
    local n = (ticks and ticks > 1) and ticks or 1
    if cast.lag > 0 then
        for i = 1, n do
            local z = Tex(f, b.zones, i)
            z:SetVertexColor(r, g, bl, a)
            z:ClearAllPoints()
            -- 第 i 塊：從結束那一端往回 (i-1)/n（引導的每一跳；施法只有一塊）
            local off = w * (i - 1) / n
            if dir > 0 then
                z:SetPoint("RIGHT", f, "RIGHT", -off, 0)
            else
                z:SetPoint("LEFT", f, "LEFT", off, 0)
            end
            z:SetWidth(px)
            z:SetHeight(h)
            z:Show()
        end
    end
    -- 引導的分隔線（每一跳的位置）
    if ticks and ticks > 1 and M.db.ticks then
        for i = 1, ticks - 1 do
            local l = Tex(f, b.lines, i)
            l:SetVertexColor(0, 0, 0, 0.8)
            l:ClearAllPoints()
            l:SetPoint("CENTER", f, "LEFT", w * i / ticks, 0)
            l:SetWidth(2)
            l:SetHeight(math.max(h - 2, 6))
            l:Show()
        end
    end
end
local function DrawAll()
    for f in pairs(bars) do Draw(f) end
end

-- 看一條進度條是不是自己的施法條：進度跟施法時間一樣（往右長或往左縮都可以）
--   回傳 1／-1（方向），不是就回傳 nil
local TOL = 0.08
local function Matches(f, now)
    if not cast or not f:IsVisible() then return nil end
    local fr = Frac(f)
    if not fr then return nil end
    local e = (now - cast.start) / (cast.finish - cast.start)
    if e < 0 or e > 1 then return nil end
    if math.abs(fr - e) < TOL then return 1 end
    if math.abs(fr - (1 - e)) < TOL then return -1 end
end

-- 偵測：讀條開始後 0.15 秒、0.35 秒各看一次，兩次都對得上、方向一致的才算
--   先看找到過的；都沒在顯示才掃整個畫面（EnumerateFrames）
local function Candidates()
    local out = {}
    for f in pairs(bars) do
        if f:IsVisible() then out[#out + 1] = f end
    end
    if #out > 0 then return out end
    for name in pairs(M.db.known) do
        local f = _G[name]
        if f and f.GetMinMaxValues and f:IsVisible() then out[#out + 1] = f end
    end
    if #out > 0 then return out end
    -- 掃整個畫面：找不到的話 1 分鐘內不再掃（沒有施法條的人每次讀條都掃會卡）
    if GetTime() < (M.noScanUntil or 0) then return out end
    local f = EnumerateFrames()
    while f do
        if f:GetObjectType() == "StatusBar" and f:IsVisible() then out[#out + 1] = f end
        f = EnumerateFrames(f)
    end
    return out, true
end

local probe = CreateFrame("Frame")
probe:Hide()
local step, first, scanned
probe:SetScript("OnUpdate", function(self, el)
    self.t = (self.t or 0) + el
    if not cast then self:Hide() return end
    local now = GetTime()
    if step == 1 and self.t >= 0.15 then
        step = 2
        local list
        list, scanned = Candidates()
        self.list = list
        first = {}
        for _, f in ipairs(list) do
            local d = Matches(f, now)
            if d then first[f] = { d = d, fr = Frac(f) } end
        end
    elseif step == 2 and self.t >= 0.35 then
        self:Hide()
        local kind = cast.channel and "channel" or "cast"
        local ok = {}
        for f, s in pairs(first) do
            local d = Matches(f, now)
            local fr = Frac(f)
            -- 兩次方向一致，而且真的有在動
            if d and d == s.d and fr and math.abs(fr - s.fr) > 0.001 then
                Bar(f).dir[kind] = d
                ok[f] = true
                local n = f:GetName()
                if n and not M.db.known[n] then
                    M.db.known[n] = true
                    if scanned then P.Print("施法延遲：找到施法條「" .. n .. "」，之後畫在這條上。") end
                end
            end
        end
        -- 記住的條這次對不上（例如之前碰巧對上的目標施法條）：不再用
        for _, f in ipairs(self.list or {}) do
            if not ok[f] and bars[f] then
                HideBar(bars[f])
                bars[f] = nil
                local n = f:GetName()
                if n then M.db.known[n] = nil end
            end
        end
        if scanned and not next(ok) then M.noScanUntil = GetTime() + 60 end
        DrawAll()
    end
end)

------------------------------------------------------------
-- 讀條事件（只看自己）
------------------------------------------------------------
local function Start(channel)
    local name, rank, startMs, endMs
    if channel then
        name, rank, _, _, startMs, endMs = UnitChannelInfo("player")
    else
        name, rank, _, _, startMs, endMs = UnitCastingInfo("player")
    end
    if not name or not startMs or not endMs or endMs <= startMs then cast = nil HideAll() return end
    cast = { start = startMs / 1000, finish = endMs / 1000, channel = channel, name = name, rank = rank,
        ticks = channel and ChannelTicks(name, rank) or nil, lag = MeasureLatency(), played = false, nextTick = 1 }
    sentTime = nil
    DrawAll()
    -- 太短的讀條（0.4 秒內）不用偵測
    if cast.finish - cast.start > 0.45 then
        step, probe.t = 1, 0
        probe:Show()
    end
end
-- 被推遲（受到攻擊、引導縮短）：時間改了，重畫
local function Update(channel)
    if not cast then return end
    local name, _, _, _, startMs, endMs
    if channel then name, _, _, _, startMs, endMs = UnitChannelInfo("player") else name, _, _, _, startMs, endMs = UnitCastingInfo("player") end
    if not name then return end
    cast.start, cast.finish = startMs / 1000, endMs / 1000
    DrawAll()
end
local function Stop()
    cast = nil
    probe:Hide()
    HideAll()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(self, event, unit)
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SENT" then
        sentTime = GetTime()
    elseif event == "UNIT_SPELLCAST_START" then
        Start(false)
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        Start(true)
    elseif event == "UNIT_SPELLCAST_DELAYED" then
        Update(false)
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        Update(true)
    else
        Stop()
    end
end)

-- 走進紅區的音效：施法＝結束前（扣掉延遲）響一次；引導＝每一跳落地前各響一次
local snd = CreateFrame("Frame")
local acc = 0
snd:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc < 0.02 then return end
    acc = 0
    if not cast or cast.played or not M.db.sound or not P.IsEnabled("castlat") then return end
    local now = GetTime()
    local lag = cast.lag or 0
    local ticks = cast.channel and cast.ticks
    if ticks and ticks > 0 then
        local interval = (cast.finish - cast.start) / ticks
        if interval <= 0 then return end
        local k = cast.nextTick
        if k <= ticks and now >= cast.start + k * interval - lag then
            cast.nextTick = k + 1
            while cast.nextTick <= ticks and now >= cast.start + cast.nextTick * interval - lag do
                cast.nextTick = cast.nextTick + 1
            end
            if cast.nextTick > ticks then cast.played = true end
            PlaySound()
        end
        return
    end
    if now >= cast.finish - lag then
        cast.played = true
        PlaySound()
    end
end)

local EVENTS = { "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED" }
function M:Init()
    self.db.known = self.db.known or {}
end
function M:Enable()
    for _, e in ipairs(EVENTS) do ev:RegisterEvent(e) end
end
function M:Disable()
    ev:UnregisterAllEvents()
    Stop()
end

------------------------------------------------------------
-- 設定視窗（/clat、插件總覽的「設定」）
------------------------------------------------------------
local win
local function Build()
    win = P.Window("DUIPlusCastLat", "施法延遲（讀條紅區）", 380, 380)
    local c = win.content
    local y = 0
    local function Add(w, h) w:SetPoint("TOPLEFT", 0, -y) y = y + (h or 26) end
    win.widgets = {}
    local function Keep(w) win.widgets[#win.widgets + 1] = w return w end
    Add(Keep(P.Check(c, "啟用", function() return P.IsEnabled("castlat") end, function(v) P.SetEnabled("castlat", v) end)))
    Add(Keep(P.Check(c, "引導法術畫出每一跳的分隔線", function() return M.db.ticks end, function(v) M.db.ticks = v DrawAll() end)))
    Add(Keep(P.Check(c, "走進紅區播音效（可以按下一個技能了）", function() return M.db.sound end, function(v) M.db.sound = v end)))
    local colorOpts = {}
    for _, cc in ipairs(COLORS) do colorOpts[#colorOpts + 1] = { cc[1], cc[2] } end
    local col = Keep(P.Choice(c, "紅區顏色", colorOpts, function() return M.db.color end, function(v) M.db.color = v DrawAll() end))
    col:SetWidth(300)
    Add(col, 30)
    local soundOpts = {}
    for _, s in ipairs(SOUNDS) do soundOpts[#soundOpts + 1] = { s[1], s[2] } end
    local sc = Keep(P.Choice(c, "音效", soundOpts, function() return M.db.soundKey end, function(v) M.db.soundKey = v PlaySound() end))
    sc:SetWidth(300)
    Add(sc, 34)
    local al = Keep(P.Slider(c, "紅區不透明度", 20, 100, 5, function() return math.floor((M.db.alpha or 0.6) * 100 + 0.5) end,
        function(v) M.db.alpha = v / 100 DrawAll() end, "%d%%"))
    al:SetWidth(300)
    Add(al, 44)
    local mr = Keep(P.Slider(c, "紅區最長（佔整條）", 10, 60, 5, function() return M.db.maxRatio or 40 end,
        function(v) M.db.maxRatio = v DrawAll() end, "%d%%"))
    mr:SetWidth(300)
    Add(mr, 48)
    local reset = P.Button(c, "重新找施法條", 120, 22, function()
        HideAll()
        wipe(bars)
        wipe(M.db.known)
        P.Print("施法延遲：下次讀條時重新找施法條（換了施法條插件、或畫錯條時用）。")
        win.Refresh()
    end)
    Add(reset, 30)
    win.found = P.Text(c, 11, 0.7, 0.7, 0.7)
    win.found:SetWidth(360)
    Add(win.found, 20)
    local note = P.Text(c, 10, 0.5, 0.5, 0.5)
    note:SetWidth(360)
    note:SetText("任何施法條都能用（遊戲原本的、DragonUI、ElvUI、Quartz…）：讀條時自動找進度跟施法時間一樣的那條。DragonUI 施法條自己的紅區開著時，那條就不重複畫。")
    Add(note, 40)
    function win.Refresh()
        for _, w in ipairs(win.widgets) do w:Refresh() end
        local names = {}
        for n in pairs(M.db.known) do names[#names + 1] = n end
        table.sort(names)
        win.found:SetText("目前用的施法條：" .. (#names > 0 and table.concat(names, "、") or "|cffffd100還沒找到（讀一次條就會找）|r"))
    end
    win.OnShowHook = win.Refresh
end

function M:OpenSettings()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show() end
end
function M:OpenButton() self:OpenSettings() end

SLASH_DUIPLUSCASTLAT1 = "/clat"
SLASH_DUIPLUSCASTLAT2 = "/castlat"
SlashCmdList.DUIPLUSCASTLAT = function() M:OpenSettings() end
