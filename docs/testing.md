# 測試說明

## 自動測試

使用 Xcode 27 或以上（Swift 6.4 或以上）的開發工具執行：

```sh
swift test
scripts/build-app.sh release
```

CI 使用 GitHub 的 `xcode-27` 映像執行建置、測試及 App 打包。CI 的實際結果以該次執行紀錄為準。SwiftTerm 1.99.3 雖標示較早的最低工具版本，本次確認 Swift 6.2 無法編譯其部分陣列運算，故目前建置要求 Swift 6.4。

## 功能與操作檢查

目前整理了 110 個靜態功能與操作項目；這是檢查範圍的數量，不能當作實機操作通過的數量。

48 個 native fixture 檢查項目已通過，其中 18 組在動畫完成的 callback 回報之前，單次事件已觸發按鈕。實機 GUI 結果見下方。

可在有 macOS 圖形工作階段的環境重跑 native fixture：

```sh
TMPDIR=/tmp bash docs/verification/click-delivery-0.1.6/run-native.sh
```

這項測試向測試視窗送出 NSEvent，檢查本專案轉場與原生命中範圍。它不會啟動實際工具功能，也不代表跨 App 的實體滑鼠測試。

## 0.1.6 實機檢查

在 Apple Silicon、macOS 27.2／Swift 6.4.2 的本機圖形工作階段，以 14 個工具頁、獨立 DEBUG 測試資料及 Finder 作為背景 App 進行單擊檢查。媒體、行事曆、捷徑與 Agents 使用合成資料；相機只觀察啟動／停止狀態，沒有擷取影像。下載使用 localhost 伺服器，圖片轉檔使用自行產生的 PNG。

本輪保留 119 筆成功檢查紀錄，其中 106 筆為 Finder 前景後的實體單擊，9 筆為從背景 App 開啟選單後的操作，2 筆為切頁後指定時間的單擊，其餘為狀態或檔案回讀。紀錄包含重複動作，不能解讀成同數量的不同按鈕。詳見 [實機檢查紀錄](verification/ui-click-checks-0.1.6.json)；[110 項來源碼盤點](verification/button-inventory-0.1.6.json) 另列停用條件與功能副作用。

最初的腳本有文字輸入未送達、選擇器未對應到按鈕、動畫座標移動及過早讀取 AX 狀態等問題，這些診斷失敗未當成功紀錄。PNG 轉檔在系統選檔視窗剛結束時的第一次檢查未確認，待頁面穩定後重測成功，因此這份紀錄不保證系統對話框剛關閉的每一個時刻都能接受點擊。

48 組 native fixture 涵蓋 Classic／Glass、減少動態效果與三種按鈕樣式，其中 18 組在動畫 logicallyComplete callback 前觸發成功。實際工具頁的計時點擊與這項 callback 測試分開記錄；沒有宣稱所有工具頁的每顆按鈕、每個動畫影格都已逐一測過。

AirDrop 檢查到系統接收裝置選擇視窗，未實際傳送。系統選檔／存檔視窗檢查開啟後取消；轉檔的選檔步驟使用 AX 選取合成圖片。空白終端機的清除與未選取文字時的複製不列入可觀察的成功動作。Voice 功能目前明確停用。一般使用者資料、外部音樂播放及真實行事曆寫入不屬於本輪 DEBUG fixture 的驗證結果。

DEBUG UI fixture 必須同時設定 `MOMO_NOTCH_UI_FIXTURE=1` 與位於 `/tmp` 的 `CFFIXED_USER_HOME`，程式會檢查 Foundation 家目錄是否確實隔離；偏好設定另用獨立 suite。Release 不含 fixture 分支。
