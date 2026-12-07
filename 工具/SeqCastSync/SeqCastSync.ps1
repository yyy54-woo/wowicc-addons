# SeqCast 同步工具
# 把這個遊戲資料夾裡「所有帳號」的 SeqCast 設定，收集到 Interface\AddOns\SeqCast\Shared.lua
# 遊戲裡 /sc →「配置檔」分頁就能看到其他帳號（和它們的角色），選一個匯入。
# 另外：把 DragonUI Plus 的戰鬥紀錄轉成文字檔，放在「遊戲資料夾\戰鬥紀錄\帳號\」。
# 請在遊戲「關閉」時執行（遊戲是在登出／關閉時才把設定寫進存檔）。
#   -NoMeter：不轉戰鬥紀錄文字檔（開遊戲前用：戰鬥紀錄存檔很大，轉檔很慢，遊戲裡又用不到；關遊戲後再轉）
param([string]$Game = $PSScriptRoot, [switch]$NoMeter)

$accRoot = Join-Path $Game "WTF\Account"
$out = Join-Path $Game "Interface\AddOns\SeqCast\Shared.lua"
if (-not (Test-Path (Split-Path $out))) {
    Write-Host "找不到 SeqCast 插件資料夾：$(Split-Path $out)" -ForegroundColor Red
    exit 1
}

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("-- 其他帳號的 SeqCast 設定（由 SeqCastSync 產生於 $(Get-Date -Format 'yyyy-MM-dd HH:mm')，不要手動修改）")
[void]$sb.AppendLine("SeqCastShared = {}")
[void]$sb.AppendLine("SeqCastSharedInfo = {}")

$n = 0
foreach ($d in Get-ChildItem $accRoot -Directory -ErrorAction SilentlyContinue) {
    $sv = Join-Path $d.FullName "SavedVariables\SeqCast.lua"
    if (-not (Test-Path $sv)) { continue }
    $text = [IO.File]::ReadAllText($sv, [Text.Encoding]::UTF8)
    if ($text -notmatch '(?m)^SeqCastDB\s*=') { continue }
    $acc = $d.Name -replace '[^A-Za-z0-9_]', ''
    $time = (Get-Item $sv).LastWriteTime.ToString('yyyy-MM-dd HH:mm')
    # 每個帳號包在自己的函式裡：存檔的 SeqCastDB 變成區域變數，不會蓋掉目前帳號的設定
    [void]$sb.AppendLine("SeqCastShared[`"$acc`"] = (function()")
    [void]$sb.AppendLine("local SeqCastDB")
    [void]$sb.AppendLine($text)
    [void]$sb.AppendLine("return SeqCastDB")
    [void]$sb.AppendLine("end)()")
    [void]$sb.AppendLine("SeqCastSharedInfo[`"$acc`"] = `"$time`"")
    $n++
    Write-Host ("  {0,-12} 存檔時間 {1}" -f $acc, $time)
}

[IO.File]::WriteAllText($out, $sb.ToString(), (New-Object Text.UTF8Encoding $false))
Write-Host "已同步 $n 個帳號的 SeqCast 設定 → $out" -ForegroundColor Green

# ------------------------------------------------------------------
# 鍵盤快捷列（KeyBoardBar）：每個帳號／角色的按鍵設定＋外觀設定
#   帳號共用按鍵：WTF\Account\帳號\bindings-cache.wtf
#   角色專用按鍵：WTF\Account\帳號\伺服器\角色\bindings-cache.wtf（有內容才算）
# ------------------------------------------------------------------
$kbDir = Join-Path $Game "Interface\AddOns\KeyBoardBar"
if (Test-Path $kbDir) {
    function Esc([string]$s) { return '"' + ($s -replace '\\', '\\' -replace '"', '\"') + '"' }
    function ReadBinds([string]$file) {
        $list = @()
        foreach ($line in [IO.File]::ReadAllLines($file, [Text.Encoding]::UTF8)) {
            if ($line -match '^bind\s+(\S+)\s+(.+?)\s*$') { $list += ,@($matches[1], $matches[2]) }
        }
        return ,$list
    }
    function BindsLua($list) {
        $parts = foreach ($b in $list) { "{" + (Esc $b[0]) + "," + (Esc $b[1]) + "}" }
        return "{" + ($parts -join ",") + "}"
    }
    $kb = New-Object System.Text.StringBuilder
    [void]$kb.AppendLine("-- 其他帳號／角色的按鍵設定（由 SeqCastSync 產生於 $(Get-Date -Format 'yyyy-MM-dd HH:mm')，不要手動修改）")
    [void]$kb.AppendLine("KeyBoardBarShared = {}")
    [void]$kb.AppendLine("local function add(t) KeyBoardBarShared[#KeyBoardBarShared + 1] = t end")
    $kn = 0
    foreach ($d in Get-ChildItem $accRoot -Directory -ErrorAction SilentlyContinue) {
        $acc = $d.Name -replace '[^A-Za-z0-9_]', ''
        $accFile = Join-Path $d.FullName "bindings-cache.wtf"
        # 外觀設定（KeyBoardBar 的存檔，帳號共用）
        $dbLua = "nil"
        $sv = Join-Path $d.FullName "SavedVariables\KeyBoardBar.lua"
        if (Test-Path $sv) {
            $t = [IO.File]::ReadAllText($sv, [Text.Encoding]::UTF8)
            if ($t -match '(?m)^KeyBoardBarDB\s*=') { $dbLua = "(function()`r`nlocal KeyBoardBarDB`r`n$t`r`nreturn KeyBoardBarDB`r`nend)()" }
        }
        # 角色：伺服器\角色 資料夾
        $shared = @();
        foreach ($realm in Get-ChildItem $d.FullName -Directory | ? { $_.Name -ne 'SavedVariables' }) {
            foreach ($ch in Get-ChildItem $realm.FullName -Directory) {
                $key = "$($ch.Name) - $($realm.Name)"
                $cf = Join-Path $ch.FullName "bindings-cache.wtf"
                if ((Test-Path $cf) -and (Get-Item $cf).Length -gt 0) {
                    $binds = ReadBinds $cf
                    $time = (Get-Item $cf).LastWriteTime.ToString('yyyy-MM-dd HH:mm')
                    [void]$kb.AppendLine("add({ acc = $(Esc $acc), chars = { $(Esc $key) }, source = ""角色專用"", synced = $(Esc $time), binds = $(BindsLua $binds), db = $dbLua })")
                    $kn++
                } else {
                    $shared += $key
                }
            }
        }
        if ((Test-Path $accFile) -and $shared.Count -gt 0) {
            $binds = ReadBinds $accFile
            $time = (Get-Item $accFile).LastWriteTime.ToString('yyyy-MM-dd HH:mm')
            $chars = ($shared | % { Esc $_ }) -join ", "
            [void]$kb.AppendLine("add({ acc = $(Esc $acc), chars = { $chars }, source = ""帳號共用"", synced = $(Esc $time), binds = $(BindsLua $binds), db = $dbLua })")
            $kn++
        }
    }
    $kbOut = Join-Path $kbDir "Shared.lua"
    [IO.File]::WriteAllText($kbOut, $kb.ToString(), (New-Object Text.UTF8Encoding $false))
    Write-Host "已同步 $kn 組按鍵設定（鍵盤快捷列） → $kbOut" -ForegroundColor Green
}

# ------------------------------------------------------------------
# DragonUI：每個帳號的配置檔（像 ElvUI 一樣，同一台電腦的其他帳號也能選）
#   帳號的存檔：WTF\Account\帳號\SavedVariables\DragonUI.lua（DragonUIDB.profiles）
#   輸出：Interface\AddOns\DragonUI\SharedProfiles.lua → 遊戲裡 /dragonui →「配置檔案」分頁
# ------------------------------------------------------------------
$duDir = Join-Path $Game "Interface\AddOns\DragonUI"
if (Test-Path $duDir) {
    $du = New-Object System.Text.StringBuilder
    [void]$du.AppendLine("-- 其他帳號的 DragonUI 配置檔（由 SeqCastSync 產生於 $(Get-Date -Format 'yyyy-MM-dd HH:mm')，不要手動修改）")
    [void]$du.AppendLine("DragonUIShared = {}")
    $dn = 0
    foreach ($d in Get-ChildItem $accRoot -Directory -ErrorAction SilentlyContinue) {
        $sv = Join-Path $d.FullName "SavedVariables\DragonUI.lua"
        if (-not (Test-Path $sv)) { continue }
        $text = [IO.File]::ReadAllText($sv, [Text.Encoding]::UTF8)
        if ($text -notmatch '(?m)^DragonUIDB\s*=') { continue }
        $acc = $d.Name -replace '[^A-Za-z0-9_]', ''
        $time = (Get-Item $sv).LastWriteTime.ToString('yyyy-MM-dd HH:mm')
        [void]$du.AppendLine("DragonUIShared[`"$acc`"] = (function()")
        [void]$du.AppendLine("local DragonUIDB")
        [void]$du.AppendLine($text)
        [void]$du.AppendLine("return { profiles = DragonUIDB and DragonUIDB.profiles or {}, keys = DragonUIDB and DragonUIDB.profileKeys or {}, mods = DragonUIDB and DragonUIDB.duiProfMod or {}, synced = `"$time`" }")
        [void]$du.AppendLine("end)()")
        $dn++
    }
    $duOut = Join-Path $duDir "SharedProfiles.lua"
    [IO.File]::WriteAllText($duOut, $du.ToString(), (New-Object Text.UTF8Encoding $false))
    Write-Host "已同步 $dn 個帳號的 DragonUI 配置檔 → $duOut" -ForegroundColor Green
}

# ------------------------------------------------------------------
# DragonUI Plus 戰鬥紀錄 → 文字檔
#   讀取：WTF\Account\帳號\SavedVariables\DragonUI_Plus.lua（DUIPlusMeterLog）
#   輸出：遊戲資料夾\戰鬥紀錄\帳號\日期 時間 戰鬥名稱（結果）.txt（每場一個檔）
#   每個檔：排行總表、每個玩家的技能表、對各怪物的技能、治療、輪循（時間／技能／目標）、可貼進 /sc 的序列
# ------------------------------------------------------------------
if (-not ('DUIPlusLuaSV' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

// 讀 WoW SavedVariables 的 Lua 表格（只支援存檔會寫出的格式：字串、數字、布林、nil、表格）
public class DUIPlusLuaSV {
    string s; int i;
    public static Hashtable Parse(string text, string varName) {
        Match m = Regex.Match(text, "(?m)^" + Regex.Escape(varName) + @"\s*=\s*");
        if (!m.Success) return null;
        DUIPlusLuaSV p = new DUIPlusLuaSV();
        p.s = text; p.i = m.Index + m.Length;
        return p.Value() as Hashtable;
    }
    void Skip() {
        while (i < s.Length) {
            char c = s[i];
            if (char.IsWhiteSpace(c) || c == ',' || c == ';') { i++; }
            else if (c == '-' && i + 1 < s.Length && s[i + 1] == '-') { while (i < s.Length && s[i] != '\n') i++; }
            else break;
        }
    }
    bool Word(string w) {
        if (string.CompareOrdinal(s, i, w, 0, w.Length) == 0) { i += w.Length; return true; }
        return false;
    }
    object Value() {
        Skip();
        char c = s[i];
        if (c == '{') return Table();
        if (c == '"') return Str();
        if (Word("true")) return true;
        if (Word("false")) return false;
        if (Word("nil")) return null;
        int st = i;
        while (i < s.Length && "0123456789+-.eExXabcdefABCDEFinfINFna".IndexOf(s[i]) >= 0) i++;
        string num = s.Substring(st, i - st);
        double d;
        if (double.TryParse(num, NumberStyles.Float, CultureInfo.InvariantCulture, out d)) return d;
        return 0.0;
    }
    static object Key(object k) {
        if (k is double) {
            double d = (double)k;
            if (d == Math.Floor(d) && Math.Abs(d) < 2147483647) return (int)d;
        }
        return k;
    }
    Hashtable Table() {
        i++;
        Hashtable t = new Hashtable();
        int n = 1;
        while (true) {
            Skip();
            if (i >= s.Length) return t;
            if (s[i] == '}') { i++; return t; }
            object key = null;
            if (s[i] == '[') {
                i++;
                key = Value();
                Skip(); i++;   // ]
                Skip(); i++;   // =
            }
            object v = Value();
            if (key == null) { key = n; n++; }
            key = Key(key);
            if (key != null) t[key] = v;
        }
    }
    string Str() {
        i++;
        StringBuilder b = new StringBuilder();
        while (i < s.Length) {
            char c = s[i++];
            if (c == '"') break;
            if (c == '\\' && i < s.Length) {
                char e = s[i++];
                if (e == 'n') b.Append('\n');
                else if (e == 't') b.Append('\t');
                else if (e == 'r') b.Append('\r');
                else if (char.IsDigit(e)) {
                    int st = i - 1;
                    while (i < s.Length && i - st < 3 && char.IsDigit(s[i])) i++;
                    b.Append((char)int.Parse(s.Substring(st, i - st)));
                }
                else b.Append(e);
            } else b.Append(c);
        }
        return b.ToString();
    }
}
'@
}

# ------------------------------------------------------------------
# 戰鬥紀錄封存
#   遊戲裡按「封存目前這一場」→ 存檔裡的 DUIPlusMeterLog.archiveOut（還沒存成檔案的）＋ archiveMeta（標題、日期…）
#   這裡：一場存成一個檔「遊戲資料夾\戰鬥紀錄封存\帳號\編號.lua」，再從存檔拿掉（存檔變小）
#        archiveDel（遊戲裡按刪除的）→ 刪掉那個檔（不管是哪個帳號封存的）
#   最後把所有封存檔合成 Interface\AddOns\DragonUI_Plus_Archive\Archive.lua（遊戲裡按「封存」時才載入）
# ------------------------------------------------------------------
if (-not ('DUIPlusLuaBlock' -as [type])) {
    Add-Type -TypeDefinition @'
public static class DUIPlusLuaBlock {
    // open 是 '{' 的位置，回傳對應的 '}' 的位置（跳過字串和註解裡的括號）；找不到回傳 -1
    public static int MatchBrace(string s, int open) {
        int depth = 0;
        for (int i = open; i < s.Length; i++) {
            char c = s[i];
            if (c == '"') {
                i++;
                while (i < s.Length && s[i] != '"') { if (s[i] == '\\') i++; i++; }
            } else if (c == '-' && i + 1 < s.Length && s[i + 1] == '-') {
                while (i < s.Length && s[i] != '\n') i++;
            } else if (c == '{') {
                depth++;
            } else if (c == '}') {
                depth--;
                if (depth == 0) return i;
            }
        }
        return -1;
    }
}
'@
}
# 存檔裡第一層的 ["key"] = { ... }：回傳 @{ start; open; close; end }（end＝連後面的逗號、換行一起算）
function SvBlock([string]$text, [string]$key) {
    $m = [regex]::Match($text, '(?m)^\t\["' + [regex]::Escape($key) + '"\] = \{')
    if (-not $m.Success) { return $null }
    $open = $m.Index + $m.Length - 1
    $close = [DUIPlusLuaBlock]::MatchBrace($text, $open)
    if ($close -lt 0) { return $null }
    $end = $close + 1
    if ($end -lt $text.Length -and $text[$end] -eq ',') { $end++ }
    while ($end -lt $text.Length -and ($text[$end] -eq "`r" -or $text[$end] -eq "`n")) { $end++ }
    return @{ start = $m.Index; open = $open; close = $close; end = $end }
}
# 區塊裡第二層的每一項 ["編號"] = { ... }：回傳 @{ 編號 = 表格文字 }
function SvEntries([string]$text, $blk) {
    $out = @{}
    if (-not $blk) { return $out }
    $inner = $text.Substring($blk.open + 1, $blk.close - $blk.open - 1)
    foreach ($em in [regex]::Matches($inner, '(?m)^\t\t\["([^"]+)"\] = \{')) {
        $eo = $em.Index + $em.Length - 1
        $ec = [DUIPlusLuaBlock]::MatchBrace($inner, $eo)
        if ($ec -gt $eo) { $out[$em.Groups[1].Value] = $inner.Substring($eo, $ec - $eo + 1) }
    }
    return $out
}
# Plus 系列（從 DragonUI_Plus 拆出來）的存檔：新的檔名優先，沒有就讀舊的 DragonUI_Plus.lua
#   戰鬥紀錄 DUIPlusMeterLog → Plus_Meter.lua；設定、團本 CD（DUIPlusDB）→ Plus_Core.lua
function PlusSV($accDir, $newName) {
    $p = Join-Path $accDir "SavedVariables\$newName"
    if (Test-Path $p) { return $p }
    return (Join-Path $accDir "SavedVariables\DragonUI_Plus.lua")
}
$archRoot = Join-Path $Game "戰鬥紀錄封存"
$archMoved = 0; $archDeleted = 0
$delIds = @{}
foreach ($d in Get-ChildItem $accRoot -Directory -ErrorAction SilentlyContinue) {
    $sv = PlusSV $d.FullName "Plus_Meter.lua"
    if (-not (Test-Path $sv)) { continue }
    $text = [IO.File]::ReadAllText($sv, [Text.Encoding]::UTF8)
    # 沒有封存資料就跳過（Ordinal：逐字元比對，大檔案才快）
    $O = [StringComparison]::Ordinal
    if ($text.IndexOf('["archiveOut"]', $O) -lt 0 -and $text.IndexOf('["archiveDel"]', $O) -lt 0 -and $text.IndexOf('["archiveMeta"]', $O) -lt 0) { continue }
    $acc = $d.Name -replace '[^A-Za-z0-9_]', ''
    $bOut = SvBlock $text 'archiveOut'
    $bMeta = SvBlock $text 'archiveMeta'
    $bDel = SvBlock $text 'archiveDel'
    $segsOut = SvEntries $text $bOut
    $metas = SvEntries $text $bMeta
    if ($bDel) {
        $dt = $text.Substring($bDel.open, $bDel.close - $bDel.open + 1)
        foreach ($dm in [regex]::Matches($dt, '\["([^"]+)"\] = true')) { $delIds[$dm.Groups[1].Value] = $true }
    }
    if ($segsOut.Count -gt 0) {
        $dir = Join-Path $archRoot $acc
        New-Item -ItemType Directory -Force $dir | Out-Null
        foreach ($aid in $segsOut.Keys) {
            $safe = $aid -replace '[^A-Za-z0-9_]', ''
            $meta = if ($metas.ContainsKey($aid)) { $metas[$aid] } else { "{}" }
            $lua = "add(`"$acc`", `"$safe`", $meta, function() return $($segsOut[$aid]) end)`r`n"
            [IO.File]::WriteAllText((Join-Path $dir "$safe.lua"), $lua, (New-Object Text.UTF8Encoding $false))
            $archMoved++
        }
    }
    # 從存檔拿掉這三塊（從後面往前切，前面的位置才不會跑掉）
    $cuts = @($bOut, $bMeta, $bDel) | ? { $_ } | Sort-Object { $_.start } -Descending
    foreach ($c in $cuts) { $text = $text.Remove($c.start, $c.end - $c.start) }
    [IO.File]::WriteAllText($sv, $text, (New-Object Text.UTF8Encoding $false))
}
# 刪除：遊戲裡按刪除的封存（不管存在哪個帳號的資料夾）
if ($delIds.Count -gt 0 -and (Test-Path $archRoot)) {
    foreach ($f in Get-ChildItem $archRoot -Recurse -Filter *.lua -File) {
        if ($delIds.ContainsKey($f.BaseName)) { Remove-Item $f.FullName -Force; $archDeleted++ }
    }
}
# 合成封存插件的資料檔
$archDir = Join-Path $Game "Interface\AddOns\Plus_Meter_Archive"
if (-not (Test-Path $archDir)) { $archDir = Join-Path $Game "Interface\AddOns\DragonUI_Plus_Archive" }   # 還沒換新版的資料夾
if (Test-Path $archDir) {
    $ab = New-Object System.Text.StringBuilder
    [void]$ab.AppendLine("-- 封存的戰鬥（由 SeqCastSync 產生於 $(Get-Date -Format 'yyyy-MM-dd HH:mm')，不要手動修改）")
    [void]$ab.AppendLine("DUIPlusArchive = { list = {} }")
    [void]$ab.AppendLine("local list = DUIPlusArchive.list")
    [void]$ab.AppendLine("local function add(acc, aid, meta, load) list[#list + 1] = { acc = acc, aid = aid, meta = meta, load = load } end")
    $an = 0
    if (Test-Path $archRoot) {
        foreach ($f in Get-ChildItem $archRoot -Recurse -Filter *.lua -File | Sort-Object Name) {
            [void]$ab.Append([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8))
            $an++
        }
    }
    [IO.File]::WriteAllText((Join-Path $archDir "Archive.lua"), $ab.ToString(), (New-Object Text.UTF8Encoding $false))
    $msg = "封存：共 $an 場"
    if ($archMoved -gt 0) { $msg += "（新存檔 $archMoved 場）" }
    if ($archDeleted -gt 0) { $msg += "（刪除 $archDeleted 場）" }
    Write-Host "$msg → $archRoot" -ForegroundColor Green
}

function MeterNum($v) {
    $v = [double]$v
    if ($v -ge 1000000) { return "{0:0.00}M" -f ($v / 1000000) }
    if ($v -ge 1000) { return "{0:0.0}k" -f ($v / 1000) }
    return "{0:0}" -f $v
}
function MeterClock($s) { $s = [double]$s; return "{0}:{1:00}" -f [math]::Floor($s / 60), [math]::Floor($s % 60) }
function MeterArr($t) {
    # Lua 陣列（1..n）→ PowerShell 陣列
    $out = @()
    if ($null -eq $t) { return ,$out }
    for ($k = 1; $t.ContainsKey($k); $k++) { $out += ,$t[$k] }
    return ,$out
}
function MeterSafe([string]$s) { return ($s -replace '[\\/:*?"<>|]', '_').Trim() }

$CLASS_ZH = @{ WARRIOR = '戰士'; PALADIN = '聖騎士'; HUNTER = '獵人'; ROGUE = '盜賊'; PRIEST = '牧師'; DEATHKNIGHT = '死亡騎士';
    SHAMAN = '薩滿'; MAGE = '法師'; WARLOCK = '術士'; DRUID = '德魯伊' }

function MeterSpellTable($lines, $spells, $total, $dur, [string]$label) {
    $list = @($spells.Keys | % { [pscustomobject]@{ name = $_; s = $spells[$_] } } | ? { [double]$_.s['dmg'] -gt 0 } |
        Sort-Object { [double]$_.s['dmg'] } -Descending)
    if ($list.Count -eq 0) { return }
    [void]$lines.Add("  技能`t$label`t佔比`t命中`t施放`t暴擊率`t最高`t每秒")
    foreach ($e in $list) {
        $s = $e.s
        $hits = [double]$s['hits']; $crit = [double]$s['crit']
        [void]$lines.Add(("  {0}`t{1:0}`t{2:0.0}%`t{3:0}`t{4:0}`t{5}`t{6:0}`t{7:0}" -f $e.name, [double]$s['dmg'],
            $(if ($total -gt 0) { [double]$s['dmg'] / $total * 100 } else { 0 }), $hits, [double]$s['casts'],
            $(if ($hits -gt 0) { "{0:0}%" -f ($crit / $hits * 100) } else { "-" }), [double]$s['max'], ([double]$s['dmg'] / $dur)))
    }
}

$meterRoot = Join-Path $Game "戰鬥紀錄"
$mFiles = 0
$meterAccs = if ($NoMeter) { @() } else { @(Get-ChildItem $accRoot -Directory -ErrorAction SilentlyContinue) }
foreach ($d in $meterAccs) {
    $sv = PlusSV $d.FullName "Plus_Meter.lua"
    if (-not (Test-Path $sv)) { continue }
    # 存檔從上次轉檔之後沒變過：跳過（記錄在 戰鬥紀錄\帳號\.synced）
    $stamp = Join-Path (Join-Path $meterRoot (MeterSafe $d.Name)) ".synced"
    $svTicks = (Get-Item $sv).LastWriteTimeUtc.Ticks
    if ((Test-Path $stamp) -and ((Get-Content $stamp -ErrorAction SilentlyContinue) -eq "$svTicks")) { continue }
    $text = [IO.File]::ReadAllText($sv, [Text.Encoding]::UTF8)
    if ($text -notmatch '(?m)^DUIPlusMeterLog\s*=') { continue }
    try { $log = [DUIPlusLuaSV]::Parse($text, 'DUIPlusMeterLog') } catch { Write-Host "  $($d.Name)：戰鬥紀錄讀取失敗：$_" -ForegroundColor Yellow; continue }
    if ($null -eq $log) { continue }
    $svTime = (Get-Item $sv).LastWriteTime
    $accDir = Join-Path $meterRoot (MeterSafe $d.Name)
    New-Item -ItemType Directory -Force $accDir | Out-Null
    # 跟遊戲裡一致：這次沒有輸出到的舊檔（遊戲裡已經清除或被擠掉的紀錄）刪掉
    $keep = @{}
    foreach ($seg in (MeterArr $log['segments'])) {
        if ($null -eq $seg -or $null -eq $seg['players']) { continue }
        $dur = [math]::Max([double]$seg['dur'], 1)
        if ($seg['ts']) { $when = ([datetime]'1970-01-01').AddSeconds([double]$seg['ts']).ToLocalTime() }
        else {
            # 舊紀錄只有「月/日 時:分」，年份用存檔的年份
            $when = $svTime
            if ($seg['date'] -match '(\d+)/(\d+) (\d+):(\d+)') { $when = Get-Date -Year $svTime.Year -Month $matches[1] -Day $matches[2] -Hour $matches[3] -Minute $matches[4] -Second 0 }
        }
        $result = if ($seg['result']) { "（$($seg['result'])）" } else { "" }
        $kind = if ($seg['boss']) { "" } else { "小怪 " }
        $fname = "{0} {1}{2}{3}.txt" -f $when.ToString('yyyy-MM-dd HH.mm.ss'), $kind, (MeterSafe ([string]$seg['name'])), $result
        $lines = New-Object System.Collections.ArrayList
        [void]$lines.Add("DragonUI Plus 戰鬥紀錄")
        [void]$lines.Add("戰鬥：$($seg['name'])$result")
        [void]$lines.Add("區域：$($seg['zone'])　時間：$($when.ToString('yyyy-MM-dd HH:mm:ss'))　長度：$(MeterClock $dur)　紀錄者：$($seg['me'])")
        [void]$lines.Add("")

        # 排行總表
        $players = @($seg['players'].Keys | % { [pscustomobject]@{ name = $_; p = $seg['players'][$_] } })
        $totalDmg = ($players | % { [double]$_.p['dmg'] } | Measure-Object -Sum).Sum
        $totalHeal = ($players | % { [double]$_.p['heal'] } | Measure-Object -Sum).Sum
        [void]$lines.Add("==================== 傷害排行（合計 $(MeterNum $totalDmg)，團隊每秒 $(MeterNum ($totalDmg / $dur))） ====================")
        $rank = 0
        foreach ($e in ($players | ? { [double]$_.p['dmg'] -gt 0 } | Sort-Object { [double]$_.p['dmg'] } -Descending)) {
            $rank++
            [void]$lines.Add(("{0,2}. {1}（{2}）`t{3}`tDPS {4}`t{5:0.0}%" -f $rank, $e.name, $CLASS_ZH[[string]$e.p['class']], (MeterNum $e.p['dmg']),
                (MeterNum ([double]$e.p['dmg'] / $dur)), $(if ($totalDmg -gt 0) { [double]$e.p['dmg'] / $totalDmg * 100 } else { 0 })))
        }
        if ($totalHeal -gt 0) {
            [void]$lines.Add("")
            [void]$lines.Add("==================== 治療排行（合計 $(MeterNum $totalHeal)） ====================")
            $rank = 0
            foreach ($e in ($players | ? { [double]$_.p['heal'] -gt 0 } | Sort-Object { [double]$_.p['heal'] } -Descending)) {
                $rank++
                $over = [double]$e.p['over']; $heal = [double]$e.p['heal']
                [void]$lines.Add(("{0,2}. {1}（{2}）`t{3}`tHPS {4}`t過量 {5:0}%" -f $rank, $e.name, $CLASS_ZH[[string]$e.p['class']], (MeterNum $heal),
                    (MeterNum ($heal / $dur)), $(if (($heal + $over) -gt 0) { $over / ($heal + $over) * 100 } else { 0 })))
            }
        }
        # 怪物
        if ($seg['mobs']) {
            [void]$lines.Add("")
            [void]$lines.Add("==================== 怪物（受到的傷害） ====================")
            foreach ($k in ($seg['mobs'].Keys | Sort-Object { [double]$seg['mobs'][$_] } -Descending)) {
                [void]$lines.Add("  $k`t$(MeterNum $seg['mobs'][$k])")
            }
        }

        # 每個玩家
        foreach ($e in ($players | Sort-Object { [double]$_.p['dmg'] + [double]$_.p['heal'] } -Descending)) {
            $p = $e.p
            $pd = [double]$p['dmg']; $ph = [double]$p['heal']
            [void]$lines.Add("")
            $specTxt = if ($p['talents']) { "・" + $p['talents']['spec'] + " " + $p['talents']['points'] } else { "" }
            [void]$lines.Add(("############ {0}（{1}$specTxt）　傷害 {2}　DPS {3}　治療 {4}　HPS {5}　承受 {6}　施放 {7:0} ############" -f $e.name,
                $CLASS_ZH[[string]$p['class']], (MeterNum $pd), (MeterNum ($pd / $dur)), (MeterNum $ph), (MeterNum ($ph / $dur)), (MeterNum $p['taken']), [double]$p['casts']))
            $tal = $p['talents']
            if ($tal) {
                [void]$lines.Add("-- 天賦：$($tal['spec']) $($tal['points'])　天賦字串：$($tal['str']) --")
                $tabs = MeterArr $tal['tabs']
                $tl = MeterArr $tal['list']
                for ($ti = 1; $ti -le $tabs.Count; $ti++) {
                    $names = @($tl | ? { [int]$_[1] -eq $ti } | % { "{0} {1:0}/{2:0}" -f $_[2], [double]$_[3], [double]$_[4] })
                    [void]$lines.Add(("  {0}（{1:0}）：{2}" -f $tabs[$ti - 1][1], [double]$tabs[$ti - 1][2], ($names -join "、")))
                }
            } else {
                [void]$lines.Add("-- 天賦：沒有取得（隊友要有 DBM 或在觀察距離內） --")
            }
            if ($p['spells'] -and $pd -gt 0) {
                [void]$lines.Add("-- 傷害技能 --")
                MeterSpellTable $lines $p['spells'] $pd $dur "傷害"
            }
            if ($p['targets']) {
                foreach ($mob in ($p['targets'].Keys | Sort-Object { [double]$p['targets'][$_]['dmg'] } -Descending)) {
                    $t = $p['targets'][$mob]
                    if ([double]$t['dmg'] -le 0) { continue }
                    [void]$lines.Add("-- 對「$mob」：$(MeterNum $t['dmg']) --")
                    MeterSpellTable $lines $t['spells'] ([double]$t['dmg']) $dur "傷害"
                }
            }
            if ($p['heals'] -and $ph -gt 0) {
                [void]$lines.Add("-- 治療技能 --")
                [void]$lines.Add("  技能`t有效治療`t佔比`t次數`t過量`t暴擊率`t最高")
                foreach ($k in ($p['heals'].Keys | Sort-Object { [double]$p['heals'][$_]['dmg'] } -Descending)) {
                    $h = $p['heals'][$k]; $hh = [double]$h['hits']; $ho = [double]$h['over']; $hd = [double]$h['dmg']
                    [void]$lines.Add(("  {0}`t{1:0}`t{2:0.0}%`t{3:0}`t{4:0}%`t{5}`t{6:0}" -f $k, $hd, ($hd / $ph * 100), $hh,
                        $(if (($hd + $ho) -gt 0) { $ho / ($hd + $ho) * 100 } else { 0 }),
                        $(if ($hh -gt 0) { "{0:0}%" -f ([double]$h['crit'] / $hh * 100) } else { "-" }), [double]$h['max']))
                }
            }
            # 輪循
            $rot = MeterArr $p['rot']
            if ($rot.Count -gt 0) {
                # 技能 ID → 名稱（新紀錄每筆都有名稱；舊紀錄從技能表找）
                $idName = @{}
                foreach ($tbl in @($p['spells'], $p['heals'])) {
                    if ($tbl) { foreach ($k in $tbl.Keys) { $id = $tbl[$k]['id']; if ($id) { $idName[[int]$id] = ($k -replace '（寵物）$', '') } } }
                }
                [void]$lines.Add("-- 輪循（共 $($rot.Count) 次施放）：時間`t技能`t目標 --")
                $seq = New-Object System.Collections.ArrayList
                $last = $null
                foreach ($r in $rot) {
                    $sn = $r[5]
                    if (-not $sn) { $sn = $idName[[int]$r[2]] }
                    if (-not $sn) { $sn = "#$([int]$r[2])" }
                    $tgt = if ($r[3]) { "→ $($r[3])" } else { "" }
                    [void]$lines.Add(("  {0}:{1:00.0}`t{2}`t{3}" -f [math]::Floor([double]$r[1] / 60), ([double]$r[1] % 60), $sn, $tgt))
                    if ($seq.Count -lt 40 -and $sn -ne $last -and $sn -notmatch '^#') { [void]$seq.Add("/cast $sn") }
                    $last = $sn
                }
                [void]$lines.Add("-- SeqCast 序列（前 40 個施放，可直接貼進 /sc） --")
                foreach ($l in $seq) { [void]$lines.Add($l) }
            }
        }
        $file = Join-Path $accDir $fname
        [IO.File]::WriteAllText($file, ($lines -join "`r`n"), (New-Object Text.UTF8Encoding $true))
        $keep[$fname] = $true
        $mFiles++
    }
    $removed = 0
    foreach ($old in Get-ChildItem $accDir -Filter *.txt -File -ErrorAction SilentlyContinue) {
        if (-not $keep[$old.Name]) { Remove-Item $old.FullName -Force; $removed++ }
    }
    if ($removed -gt 0) { Write-Host "  $($d.Name)：刪除 $removed 個遊戲裡已經清除的戰鬥紀錄檔" -ForegroundColor DarkGray }
    [IO.File]::WriteAllText($stamp, "$svTicks")
}
if ($mFiles -gt 0) { Write-Host "已輸出 $mFiles 場戰鬥紀錄 → $meterRoot" -ForegroundColor Green }

# ------------------------------------------------------------------
# Plus 團本 CD：每個帳號的角色副本進度（DUIPlusDB.lockouts）
#   輸出：Interface\AddOns\Plus_Lockout\Shared.lua（DUIPlusLockShared）→ 遊戲裡 /dcd 看得到其他帳號的角色
#   （舊版是接在 DragonUI\SharedProfiles.lua 後面；沒裝 Plus_Lockout 才照舊）
# ------------------------------------------------------------------
function LockLua($v) {
    if ($null -eq $v) { return "nil" }
    if ($v -is [bool]) { if ($v) { return "true" } else { return "false" } }
    if ($v -is [double] -or $v -is [int]) { return ([double]$v).ToString([Globalization.CultureInfo]::InvariantCulture) }
    if ($v -is [string]) { return '"' + ($v -replace '\\', '\\' -replace '"', '\"' -replace "`n", '\n' -replace "`r", '') + '"' }
    if ($v -is [hashtable]) {
        $parts = foreach ($k in $v.Keys) {
            $kk = if ($k -is [int]) { "[$k]" } else { "[" + (LockLua ([string]$k)) + "]" }
            "$kk=" + (LockLua $v[$k])
        }
        return "{" + ($parts -join ",") + "}"
    }
    return "nil"
}
$lockOwn = Test-Path (Join-Path $Game "Interface\AddOns\Plus_Lockout")
$lockOut = if ($lockOwn) { Join-Path $Game "Interface\AddOns\Plus_Lockout\Shared.lua" } else { Join-Path $Game "Interface\AddOns\DragonUI\SharedProfiles.lua" }
if (Test-Path (Split-Path $lockOut)) {
    $lk = New-Object System.Text.StringBuilder
    if ($lockOwn) { [void]$lk.AppendLine("-- 其他帳號的團本 CD（由 SeqCastSync 產生，不要手動修改）") } else { [void]$lk.AppendLine("") }
    [void]$lk.AppendLine("-- 其他帳號角色的團本 CD（Plus 團本 CD /dcd）")
    [void]$lk.AppendLine("DUIPlusLockShared = {}")
    $ln = 0; $lr = 0
    foreach ($d in Get-ChildItem $accRoot -Directory -ErrorAction SilentlyContinue) {
        $acc = $d.Name -replace '[^A-Za-z0-9_]', ''
        # 有記錄過副本進度的角色
        $chars = @{}
        $sv = PlusSV $d.FullName "Plus_Core.lua"
        if (Test-Path $sv) {
            $text = [IO.File]::ReadAllText($sv, [Text.Encoding]::UTF8)
            # 只解析 DUIPlusDB 那一段（後面的 DUIPlusMeterLog 戰鬥紀錄很大，用不到）
            $cut = [regex]::Match($text, '(?m)^DUIPlusMeterLog\s*=')
            $dbAt = [regex]::Match($text, '(?m)^DUIPlusDB\s*=')
            if ($cut.Success -and $dbAt.Success) {
                if ($dbAt.Index -lt $cut.Index) { $text = $text.Substring(0, $cut.Index) } else { $text = $text.Substring($dbAt.Index) }
            }
            if ($text -match '(?m)^DUIPlusDB\s*=') {
                try { $db = [DUIPlusLuaSV]::Parse($text, 'DUIPlusDB') } catch { $db = $null }
                if ($db -and $db['lockouts']) { $chars = $db['lockouts'] }
            }
        }
        # 這個帳號在這台電腦登入過的所有角色（WTF\Account\帳號\伺服器\角色 資料夾）；
        #   還沒記錄過副本進度的也列出來，職業從 SeqCast 的存檔（SeqCastDB.chars）找
        $scText = ""
        $scFile = Join-Path $d.FullName "SavedVariables\SeqCast.lua"
        if (Test-Path $scFile) { $scText = [IO.File]::ReadAllText($scFile, [Text.Encoding]::UTF8) }
        foreach ($realm in Get-ChildItem $d.FullName -Directory | ? { $_.Name -ne 'SavedVariables' }) {
            foreach ($ch in Get-ChildItem $realm.FullName -Directory) {
                $key = "$($ch.Name) - $($realm.Name)"
                if ($chars.ContainsKey($key)) { continue }
                $cls = $null
                $m = [regex]::Match($scText, '\["' + [regex]::Escape($key) + '"\]\s*=\s*\{[^{}]*?\["class"\]\s*=\s*"([A-Z]+)"')
                if ($m.Success) { $cls = $m.Groups[1].Value }
                $entry = @{ roster = $true }
                if ($cls) { $entry['class'] = $cls }
                $chars[$key] = $entry
                $lr++
            }
        }
        if ($chars.Count -eq 0) { continue }
        [void]$lk.AppendLine("DUIPlusLockShared[`"$acc`"] = " + (LockLua $chars))
        $ln += $chars.Count
    }
    if ($lockOwn) {
        # 自己的檔案：整個重寫
        [IO.File]::WriteAllText($lockOut, $lk.ToString(), (New-Object Text.UTF8Encoding $false))
    } else {
        if (-not (Test-Path $lockOut)) { [IO.File]::WriteAllText($lockOut, "", (New-Object Text.UTF8Encoding $false)) }
        [IO.File]::AppendAllText($lockOut, $lk.ToString(), (New-Object Text.UTF8Encoding $false))
    }
    Write-Host "已同步 $ln 個角色的團本 CD（其中 $lr 個還沒記錄過副本進度） → $lockOut" -ForegroundColor Green
}
