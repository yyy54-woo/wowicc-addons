------------------------------------------------------------
-- 團本 CD：每個角色登入時記下自己的副本進度（團隊副本、英雄地城），所有角色一起看
--   同一個帳號的角色：存在 DUIPlusDB.lockouts（Plus_Core 的存檔；不跟 DragonUI 配置檔同步）
--   其他帳號的角色：SeqCastSync 在開／關遊戲時收集到 DUIPlusLockShared（在這個插件的 Shared.lua）
--   /dcd 或小地圖按鈕打開
------------------------------------------------------------
local P = DUIPlus
local T = P.T

do
local CD = P.RegisterModule("lockout", "團本 CD",
    "所有角色（含其他帳號）的團隊副本／英雄地城進度和重置時間。/dcd", {
        defaults = { raidsOnly = false, collapsed = {} },   -- collapsed[帳號] = true：那個帳號收起來
    })

local function MyKey() return (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?") end
local RAID_DIFF = { "普通", "普通", "英雄", "英雄" }

-- 讀自己的進度存起來（已經過期的不算）
local function Record()
    DUIPlusDB.lockouts = DUIPlusDB.lockouts or {}
    local _, cls = UnitClass("player")
    local list = {}
    local now = time()
    for i = 1, GetNumSavedInstances() do
        local name, id, reset, diff, locked, extended, _, isRaid, maxPlayers, diffName = GetSavedInstanceInfo(i)
        if name and reset and reset > 0 and (locked or extended) then
            local size = maxPlayers or 0
            local d = diffName
            if not d or d == "" then
                if isRaid then d = (size > 0 and size or (diff % 2 == 1 and 10 or 25)) .. "人 " .. (RAID_DIFF[diff] or "")
                else d = (diff == 2) and "英雄" or "普通" end
            end
            list[#list + 1] = { name = name, id = id, diff = d, raid = isRaid and true or false,
                expires = now + reset, extended = extended and true or false }
        end
    end
    DUIPlusDB.lockouts[MyKey()] = { class = cls, level = UnitLevel("player"), updated = now, list = list }
    if CD.win and CD.win:IsShown() then CD:Refresh() end
end

-- 全部角色：自己帳號的 ＋ 其他帳號的（同一個角色取比較新的那份）
local function AllChars()
    local all = {}
    local myAcc = (GetCVar("accountName") or ""):upper():gsub("[^A-Z0-9_]", "")
    if myAcc == "" then myAcc = nil end
    local function add(key, data, acc)
        if type(data) ~= "table" then return end
        local cur = all[key]
        if not cur or (data.updated or 0) > (cur.data.updated or 0) then
            -- 換成比較新的資料時，沒有職業／帳號就沿用舊的
            all[key] = { key = key, data = data, acc = acc or (cur and cur.acc), cls = data.class or (cur and cur.cls) }
        else
            cur.acc = cur.acc or acc
            cur.cls = cur.cls or data.class
        end
    end
    -- 其他帳號（SeqCastSync 收集：記錄過的＋這台電腦登入過、還沒記錄的角色）
    if type(DUIPlusLockShared) == "table" then
        for acc, chars in pairs(DUIPlusLockShared) do
            if type(chars) == "table" then for key, data in pairs(chars) do add(key, data, acc) end end
        end
    end
    -- 這個帳號登入過的角色（SeqCast 有記職業）：還沒記錄過副本進度的也列出來
    if type(SeqCastDB) == "table" and type(SeqCastDB.chars) == "table" then
        for key, c in pairs(SeqCastDB.chars) do
            if type(c) == "table" then add(key, { class = c.class, roster = true }, myAcc) end
        end
    end
    for key, data in pairs(DUIPlusDB.lockouts or {}) do add(key, data, myAcc) end
    local out = {}
    for _, v in pairs(all) do out[#out + 1] = v end
    local me = MyKey()
    table.sort(out, function(a, b)
        if (a.key == me) ~= (b.key == me) then return a.key == me end
        if (a.acc or "") ~= (b.acc or "") then return (a.acc or "") < (b.acc or "") end
        return a.key < b.key
    end)
    return out
end

local function Left(sec)
    if sec <= 0 then return "已重置" end
    local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
    if d > 0 then return format("%d天%d小時", d, h) end
    if h > 0 then return format("%d小時%d分", h, m) end
    return format("%d分", m)
end
local function Ago(t)
    local s = time() - (t or 0)
    if s < 120 then return "剛剛" end
    if s < 3600 then return format("%d 分鐘前", s / 60) end
    if s < 86400 then return format("%d 小時前", s / 3600) end
    return format("%d 天前", s / 86400)
end

-- 視窗：每個角色一段（名字、更新時間），下面列出還沒重置的副本
local LINES, LH = 26, 18
local offset, lines = 0, {}
function CD:Refresh()
    if not self.win then return end
    wipe(lines)
    local now = time()
    local total = 0
    local collapsed = self.db.collapsed
    -- 照帳號分組：目前登入的帳號在最前面（AllChars 已經把自己排第一）
    local groups, order = {}, {}
    for _, c in ipairs(AllChars()) do
        local acc = c.acc or "（這個帳號）"
        if not groups[acc] then groups[acc] = {} order[#order + 1] = acc end
        table.insert(groups[acc], c)
    end
    for _, acc in ipairs(order) do
      local list = groups[acc]
      -- 帳號標題（點一下收起／展開）：角色數、還沒重置的進度數
      local n = 0
      for _, c in ipairs(list) do
          for _, e in ipairs(c.data.list or {}) do
              if (e.expires or 0) > now and (e.raid or not self.db.raidsOnly) then n = n + 1 end
          end
      end
      local closed = collapsed[acc]
      lines[#lines + 1] = { group = acc, text = format("|cff1784d1%s 帳號 %s|r  |cff888888%d 個角色、%d 個進度%s|r",
          closed and "＋" or "－", acc, #list, n, closed and "（點一下展開）" or "") }
      for _, c in ipairs(closed and {} or list) do
        local d = c.data
        local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.cls or ""]
        local hex = col and format("|cff%02x%02x%02x", col.r * 255, col.g * 255, col.b * 255) or "|cffffffff"
        local rows = {}
        for _, e in ipairs(d.list or {}) do
            if (e.expires or 0) > now and (e.raid or not self.db.raidsOnly) then rows[#rows + 1] = e end
        end
        table.sort(rows, function(a, b)
            if a.raid ~= b.raid then return a.raid end
            return a.name < b.name
        end)
        -- 角色名字（職業顏色）＋職業＋帳號＋等級＋更新時間
        local cname = c.key:gsub(" %- .*$", "")
        local cls = c.cls and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c.cls] or ""
        lines[#lines + 1] = { text = format("  %s%s|r  %s%s|r  |cff888888%s%s|r", hex, cname, hex, cls,
            d.level and ("等級 " .. d.level .. "　") or "", d.updated and ("更新：" .. Ago(d.updated)) or ""), head = true }
        if not d.updated then
            lines[#lines + 1] = { text = "      |cff888888還沒記錄（這隻角色上線一次就會記下）|r" }
        elseif #rows == 0 then
            lines[#lines + 1] = { text = "      |cff66ff66沒有副本進度（都可以打）|r" }
        end
        for _, e in ipairs(rows) do
            lines[#lines + 1] = { text = format("      %s%s|r  %s  |cffffd100剩 %s|r  |cff888888ID %s%s|r",
                e.raid and "|cffffffff" or "|cffaaaaaa", e.name, e.diff or "", Left(e.expires - now), tostring(e.id or "?"),
                e.extended and "　已延長" or "") }
        end
      end
      total = total + n
    end
    self.groups = order
    local maxOff = math.max(0, #lines - LINES)
    if offset > maxOff then offset = maxOff end
    for i = 1, LINES do
        local r, l = self.rows[i], lines[i + offset]
        r.line = l
        r.text:SetText(l and l.text or "")
        r:EnableMouse(l and l.group and true or false)
    end
    self.info:SetText(format("共 %d 個進度（滾輪捲動）。其他帳號的角色在用 SeqCastSync 開關遊戲時更新。", total))
end

function CD:Toggle()
    if not self.win then
        local w = P.Window("DUIPlusLockoutWin", "團本 CD（所有角色）", 560, 40 + 34 + LINES * LH + 40)
        local c = w.content
        self.win = w
        local only = P.Check(c, "只顯示團隊副本", function() return CD.db.raidsOnly end,
            function(v) CD.db.raidsOnly = v CD:Refresh() end)
        only:SetPoint("TOPLEFT", 0, 0)
        local upd = P.Button(c, "重新讀取", 90, 20, function() RequestRaidInfo() end)
        upd:SetPoint("TOPRIGHT", 0, 0)
        -- 全部收起／全部展開
        local function SetAll(v)
            for _, acc in ipairs(CD.groups or {}) do CD.db.collapsed[acc] = v or nil end
            offset = 0
            CD:Refresh()
        end
        local fold = P.Button(c, "全部收起", 80, 20, function() SetAll(true) end)
        fold:SetPoint("RIGHT", upd, "LEFT", -6, 0)
        local unfold = P.Button(c, "全部展開", 80, 20, function() SetAll(false) end)
        unfold:SetPoint("RIGHT", fold, "LEFT", -6, 0)
        -- 每一行：帳號標題那一行可以點（收起／展開）
        self.rows = {}
        for i = 1, LINES do
            local r = CreateFrame("Button", nil, c)
            r:SetPoint("TOPLEFT", 0, -30 - (i - 1) * LH)
            r:SetWidth(540)
            r:SetHeight(LH)
            r.text = P.Text(r, 12)
            r.text:SetPoint("LEFT", 0, 0)
            r.text:SetWidth(540)
            r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            r:SetScript("OnClick", function(self)
                local l = self.line
                if not (l and l.group) then return end
                CD.db.collapsed[l.group] = not CD.db.collapsed[l.group] or nil
                CD:Refresh()
            end)
            r:EnableMouse(false)
            self.rows[i] = r
        end
        self.info = P.Text(c, 11, 0.6, 0.6, 0.6)
        self.info:SetPoint("BOTTOMLEFT", 0, 0)
        self.info:SetWidth(540)
        c:EnableMouseWheel(true)
        c:SetScript("OnMouseWheel", function(_, d)
            offset = math.max(0, offset - d * 3)
            CD:Refresh()
        end)
        w.OnShowHook = function() RequestRaidInfo() CD:Refresh() end
    end
    if self.win:IsShown() then self.win:Hide() else self.win:Show() end
end
function CD:OpenButton() self:Toggle() end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(self, event)
    if event == "UPDATE_INSTANCE_INFO" then Record() else RequestRaidInfo() end
end)
function CD:Enable()
    ev:RegisterEvent("UPDATE_INSTANCE_INFO")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("RAID_INSTANCE_WELCOME")
    RequestRaidInfo()
    if not self.mm then
        self.mm = P.MinimapButton("lockout", "Interface\\Icons\\INV_Misc_Key_14", "團本 CD",
            { "左鍵：所有角色的團本／英雄地城進度", "指令：/dcd" }, function() CD:Toggle() end, 135)
    end
end
function CD:Disable()
    ev:UnregisterAllEvents()
    if self.win then self.win:Hide() end
end

SLASH_DUIPLUSCD1 = "/dcd"
SlashCmdList.DUIPLUSCD = function() if P.IsEnabled("lockout") then CD:Toggle() else P.Print("先在 /plus 啟用「團本 CD」。") end end
end -- 團本 CD 結束
