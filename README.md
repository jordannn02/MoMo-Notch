# MoMo Notch

MoMo Notch 是以 SwiftUI 和 AppKit 製作的 macOS 瀏海工具，提供音樂、系統資訊、檔案抽屜、剪貼簿、計時器、行事曆、終端機及其他工具。

0.1.6 修正背景 App 切回來時的第一次點擊，並擴大小圖示按鈕的命中範圍。動畫期間由原生視窗保留移動中的有效範圍，避免按鈕事件被外框提前擋掉。

## 系統需求

- macOS 14.6 或以上。
- 建置需要 Xcode 26 或以上（Swift 6.2 或以上）的開發工具與網路連線，以下載 Swift 套件。
- 目前以 Apple Silicon 為主要測試平台。

## 建置與安裝

```sh
swift test
scripts/build-app.sh release
```

建置後的 App 位於 `~/Library/Caches/MoMoNotch/Build/MoMo Notch.app`。可設定 `MOMO_NOTCH_BUILD_DIR` 指定輸出目錄。將 App 複製到「應用程式」後開啟。預設使用 ad hoc 簽章，沒有 Apple 公證；macOS 可能要求先在「系統設定 → 隱私權與安全性」允許開啟。

如需使用自己的簽章身分，可先設定 `MOMO_NOTCH_SIGNING_IDENTITY`。使用適當的 Developer ID 簽章不會自動完成 Apple 公證。

## 操作與資料

- 再次開啟 App 可叫出主面板。`Control + Option + Space` 由 App 註冊處理；快捷鍵是否生效受應用程式事件焦點及系統快捷鍵衝突影響。
- 面板中可用 `Command + [` 返回上一層；終端機操作時可使用返回按鈕。滑鼠移入自動展開可在設定中調整。
- 檔案抽屜保存檔案位置，不會複製原檔。清空抽屜不會刪除原檔。
- 剪貼簿文字記錄需手動啟用。相機和行事曆功能依 macOS 授權狀態運作。
- 筆記、待辦、提詞稿、抽屜與文字剪貼簿存放於 `~/Library/Application Support/MoMo Notch/`；下載與轉檔預設輸出至 `~/Downloads/MoMo Notch/`。
- YouTube 下載需要另行安裝可用的 `yt-dlp`。行事曆可新增活動，尚未提供修改或刪除既有活動。
- 互動式終端機使用 SwiftTerm 1.99.3。Agents 顯示本機 Codex 工作階段的狀態摘要。

測試項目與目前進度見 [測試說明](docs/testing.md)。

## 授權與來源

本專案自行撰寫的部分採用 [MIT License](LICENSE)。SwiftTerm 1.99.3 採用 MIT 授權，第三方套件授權文字位於 `Resources/Licenses/`。本專案為獨立實作，部分設計與參數曾參考其他程式的執行結果及二進位分析。本專案未包含該程式的安裝檔、執行檔、素材或反編譯輸出。
