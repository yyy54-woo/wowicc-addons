# wowicc-addons

World of Warcraft 3.3.5a（巫妖王之怒）自製插件，以繁體中文客戶端為主，可在 Warmane 等私服使用。

## 下載

到 [Releases](https://github.com/yyy54-woo/wowicc-addons/releases/latest) 下載：

- **統整版 `wowicc-addons-all.zip`**：下面所有插件＋設定同步工具。解壓縮到**遊戲資料夾**（有 `Wow.exe` 的那層）就全部就位。
- **單一插件 zip**：只要某一個就下載那個，解壓縮到 `Interface\AddOns\`。**Plus 系列要連 `Plus_Core` 一起裝。**

也可以直接在 [AddOns](AddOns/) 資料夾裡挑。

裝好後要**整個重開遊戲**（3.3.5a 新增的插件 `/reload` 讀不到）。

## 獨立插件

| 插件 | 說明 |
|---|---|
| [SeqCast](AddOns/SeqCast/) | 類似 GSE 的巨集序列施法＋怪物技能偵測警示、打斷提示、DBM 聯動。`/sc` |
| [KeyBoardBar](AddOns/KeyBoardBar/) | 鍵盤樣式的快捷列：顯示所有按鍵綁定（技能、背包、人物、SeqCast 序列），點擊施放、右鍵或拖曳改按鍵 |
| [3DHudMap](AddOns/3DHudMap/) | 首領抬頭地圖：3D 斜視地板、範圍預警與點名動畫（冰冠城塞）。以 Antiarc 的 HudMap 為基礎改作 |
| [LootTradeLog](AddOns/LootTradeLog/) | 拾取交易紀錄：誰拿到什麼、大家擲多少、哪隻怪掉的，以及交易紀錄。`/lt` |

## Plus 系列（都要先裝 Plus_Core）

| 插件 | 說明 |
|---|---|
| [Plus_Core](AddOns/Plus_Core/) | **必裝**：Plus 系列共用的核心（外觀、小地圖按鈕、模組開關、設定存檔） |
| [Plus_Hub](AddOns/Plus_Hub/) | 插件總覽：所有自製插件在一個視窗管理（啟用、小地圖按鈕、設定、配置檔匯出入、內建預設）。`/plus` |
| [Plus_AuraMon](AddOns/Plus_AuraMon/) | BUFF 監控：自己的觸發 buff（層數、秒數、內部冷卻）與 debuff、目標的 buff/debuff。`/dpa` |
| [Plus_RaidFrames](AddOns/Plus_RaidFrames/) | 團隊框架（仿 Cell）：版面自動切換、指示器、團隊減益、點擊施法、一鍵驅散。`/duiraid` |
| [Plus_RaidTools](AddOns/Plus_RaidTools/) | 團隊助手：就位確認、開怪倒數、BUFF 檢查、團隊冷卻監控、拍賣 roll、團隊標記。`/rtool` |
| [Plus_Meter](AddOns/Plus_Meter/) | 戰鬥紀錄（類似 Details!）：傷害、治療、承受、技能明細，可封存、可送到 SeqCast |
| [Plus_Meter_Archive](AddOns/Plus_Meter_Archive/) | 戰鬥紀錄封存（平常不載入，內容由設定同步工具產生） |
| [Plus_Lockout](AddOns/Plus_Lockout/) | 團本 CD：所有角色（含其他帳號）的副本進度與重置時間。`/dcd` |
| [Plus_LFG](AddOns/Plus_LFG/) | 隨機副本狀態：缺幾個坦補輸出、等了多久、傳送進出、離開佇列 |
| [Plus_Gear](AddOns/Plus_Gear/) | 裝備清單／GearScore：人物與觀察視窗旁顯示整排裝備、裝等、附魔、掉落來源 |
| [Plus_Bags](AddOns/Plus_Bags/) | 整合背包：所有背包（含銀行）合成一個視窗，可搜尋、顯示裝等與裝綁 |
| [Plus_Tooltip](AddOns/Plus_Tooltip/) | 滑鼠提示加強：職業色、目標的目標、血條、天賦、GearScore、公會階級。`/ptip` |
| [Plus_CastLatency](AddOns/Plus_CastLatency/) | 施法延遲：施法條尾端顯示延遲紅區、引導法術每一跳位置。`/clat` |
| [Plus_WorldMap](AddOns/Plus_WorldMap/) | 浮動地圖：可移動縮放的世界地圖、座標顯示。`/dmap` |
| [Plus_Atlas](AddOns/Plus_Atlas/) | 副本圖鑑：副本地圖、首領位置、掉落（需要 Atlas／AtlasLoot 資料）。`/duiatlas` |
| [Plus_ChatBar](AddOns/Plus_ChatBar/) | 聊天快捷：一排頻道按鈕、表情面板（團隊標記、顏文字、動作） |
| [Plus_Phrase](AddOns/Plus_Phrase/) | 常用語組合：點中文按鈕組出英文徵人／交易句子。`/phrase` |
| [Plus_Abbr](AddOns/Plus_Abbr/) | 縮寫翻譯：聊天裡的英文縮寫（ICC25HC、WTS、LFM、MS/OS…）換成中文。`/dabbr` |
| [Plus_HideForeign](AddOns/Plus_HideForeign/) | 隱藏不同陣營發言（亂碼）。`/hidelang` |
| [Plus_Skin](AddOns/Plus_Skin/) | 介面換膚：內建視窗換成深色平面外觀（實驗，預設關閉） |

## 工具

| 工具 | 說明 |
|---|---|
| [SeqCastSync](工具/SeqCastSync/) | 設定同步工具：把同一個遊戲資料夾裡**所有帳號**的 SeqCast、鍵盤快捷列設定收集起來，讓每個帳號都能匯入其他帳號的設定；也會把戰鬥紀錄轉成文字檔。多開必備 |

## SeqCast 職業基本配置檔

火焰法師、狂怒戰士、暗影牧師、德魯伊（鳥D）的現成 SeqCast 配置檔，匯入就能用：見 [職業配置檔](職業配置檔/)。

SeqCast 詳細用法見 [AddOns/SeqCast/README.md](AddOns/SeqCast/README.md)。

## SeqCast 截圖

### 按鍵面板：每個序列一列，起手式展開成小圖示，冷卻、距離、法力即時亮燈
![按鍵面板](screenshots/sc1.png)
![按鍵面板](screenshots/sc2.png)

### 面板外觀：多列配置、標示按鍵
![面板外觀](screenshots/sc3.png)
![面板外觀](screenshots/sc4.png)

### 序列編輯器：積木模式，不用寫巨集也能排步驟
![序列編輯器 積木模式](screenshots/sc5.png)

### 文字模式 + 巨集文法大全：中文說明，點一下插入英文條件
![文字模式與巨集文法大全](screenshots/sc6.png)

### 警示：觸發／怪物技能規則，可對應到序列的按鍵
![警示設定](screenshots/sc7.png)

### 怪物施法警示框 + 畫面中央觸發大圖示
![施法警示](screenshots/sc8.png)

### 快捷：用滑鼠中鍵拖出獨立按鈕，含編輯模式與使用說明
![快捷分頁](screenshots/sc9.png)
