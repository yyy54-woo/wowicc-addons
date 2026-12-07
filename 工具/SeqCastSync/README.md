# SeqCastSync 設定同步工具（Windows）

多開（同一個遊戲資料夾登入很多帳號）用：把**所有帳號**的設定收集到插件裡，任何帳號都能在遊戲中匯入其他帳號的設定。

- SeqCast：`/sc` →「配置檔」分頁可以看到其他帳號（和它們的角色），選一個匯入。
- KeyBoardBar：其他帳號／角色的按鍵設定。
- Plus_Meter：戰鬥紀錄轉成文字檔，放在「遊戲資料夾\戰鬥紀錄\帳號\」；封存的戰鬥放進 Plus_Meter_Archive。

## 安裝

把這三個 `.bat`／`.ps1` 檔放到**遊戲資料夾**（有 `Wow.exe` 的那層）。

## 使用

- **`SeqCastSync_Launch.bat`（建議）**：先同步 → 開遊戲 → 遊戲關掉後再同步一次。平常就用它開遊戲。
- **`SeqCastSync.bat`**：只同步。要在遊戲**關閉**時執行（遊戲登出／關閉時才把設定寫進存檔）。

只讀取 `WTF\Account\*\SavedVariables` 裡的插件存檔，寫入 `Interface\AddOns\SeqCast\Shared.lua` 等插件資料檔；不會上網、不會動帳號密碼。
