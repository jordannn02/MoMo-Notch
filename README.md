# MoMo Notch

![MoMo Notch 品牌主視覺](docs/images/hero.png)

**常用內容，放在瀏海旁。**

MoMo Notch 是以 SwiftUI 和 AppKit 製作的 macOS 瀏海工具，提供音樂、系統資訊、檔案抽屜、剪貼簿、計時器、行事曆、終端機及其他工具。

[下載 MoMo Notch 0.1.19（Apple Silicon）](https://github.com/jordannn02/MoMo-Notch/releases/download/v0.1.19/MoMo-Notch-0.1.19-arm64.dmg) · [版本說明與 SHA-256 校驗檔](https://github.com/jordannn02/MoMo-Notch/releases/tag/v0.1.19)

適用於 macOS 14.6 以上。App 和 DMG 均以 Developer ID 簽署，已通過 Apple 公證與 Gatekeeper 驗證。開啟 DMG，把 MoMo Notch 拖進「應用程式」即可安裝。升級前請先結束舊版。

## 0.1.19 更新內容

滑鼠移到下方工具列時，圖示會提亮並浮現玻璃光圈。按下時按鈕會輕微縮小，放開後才切頁。這次修正了按鈕間隙、切頁動畫和手部輕微移動造成的漏點。收合時，相機左右的點擊範圍仍各為 12 點。

![游標移到音樂按鈕時出現光圈，行事曆仍是目前頁面](docs/images/dock-hover.png)

在「設定 → 外觀」選擇「玻璃」，即可看到動態島展開與收合時的回彈和光澤，以及切頁時滑動的選取底板。也可以沿用經典黑色外觀。

MoMo Notch 支援傳統寬瀏海與窄型動態島。首次安裝預設點擊展開。首頁可直接使用 File Tray 與剪貼簿，待辦事項有獨立入口。文字、連結與圖片歷程支援搜尋、釘選、圖片縮圖、再次複製及保留期限設定。

## 畫面預覽

主視覺為 AI 製作的品牌示意圖；以下是 App 在隔離示範環境中的實際截圖，音樂、檔案、剪貼簿與待辦均使用示範資料。

### 常用工具，一次展開

音樂、系統狀態、File Tray 與最近複製的內容集中在首頁。把檔案暫放在手邊，切換工作時隨時取用。

![首頁：音樂、系統狀態、File Tray 與剪貼簿](docs/images/home.png)

### 複製過的內容，隨時找回來

文字、連結與圖片分成卡片，支援搜尋、釘選與再次複製。歷程保留多久，可在設定自行選擇。

![剪貼簿：文字、圖片與連結歷程](docs/images/clipboard.png)

### 從一件小事開始

獨立的待辦入口，輸入後按 Enter 新增，完成後直接勾選。玻璃材質與其他面板保持一致。

![待辦事項：新增、勾選與完成狀態](docs/images/tasks.png)

## 系統需求

- macOS 14.6 或以上。
- 建置需要 Xcode 27 或以上（Swift 6.4 或以上）的開發工具與網路連線，以下載 Swift 套件。
- 目前以 Apple Silicon 為主要測試平台。

## 自行建置與安裝

```sh
swift test
scripts/build-app.sh release
```

建置後的 App 位於 `~/Library/Caches/MoMoNotch/Build/MoMo Notch.app`。可設定 `MOMO_NOTCH_BUILD_DIR` 指定輸出目錄。將 App 複製到「應用程式」後開啟。自行執行上述建置指令預設使用 ad hoc 簽章，不含 Apple 公證；macOS 可能要求先在「系統設定 → 隱私權與安全性」允許開啟。

如需使用自己的簽章身分，可先設定 `MOMO_NOTCH_SIGNING_IDENTITY`。使用適當的 Developer ID 簽章不會自動完成 Apple 公證。

### 正式發布流程

發布者需備妥有效的 Developer ID Application 憑證，並透過 `xcrun notarytool store-credentials` 將公證登入資訊存入本機 Keychain。密碼與私鑰不要放入程式庫。

```sh
export MOMO_NOTCH_SIGNING_IDENTITY='Developer ID Application: YOUR NAME (TEAM_ID)'
export MOMO_NOTCH_NOTARY_PROFILE='your-keychain-profile'
scripts/build-app.sh release
scripts/notarize-release.sh "$HOME/Library/Caches/MoMoNotch/Build/MoMo Notch.app"
```

公證腳本會簽署 App、送交 Apple 公證並附加票證，再製作與簽署 DMG，完成 DMG 公證及 Gatekeeper 檢查。全部通過後才會把 DMG 與 SHA-256 校驗檔放入 `artifacts/`；可用 `MOMO_NOTCH_RELEASE_DIR` 指定輸出位置。兩次公證的 JSON 回覆也會保留在輸出目錄。一般 CI 建置不會取得發布憑證，也不代表已完成公證。

## 操作與資料

- 再次開啟 App 可叫出主面板。`Control + Option + Space` 由 App 註冊處理；快捷鍵是否生效受應用程式事件焦點及系統快捷鍵衝突影響。
- 面板中可用 `Command + [` 返回上一層；終端機操作時可使用返回按鈕。滑鼠移入自動展開可在設定中調整。
- 檔案抽屜保存檔案位置，不會複製原檔。清空抽屜不會刪除原檔。
- 剪貼簿記錄需手動啟用。Nook 右側顯示最近 10 筆歷程；左上角與導覽列也有完整剪貼簿入口。暫停後仍可查看既有歷程。相機和行事曆功能依 macOS 授權狀態運作。
- 筆記、待辦、提詞稿、抽屜與剪貼簿歷程存放於 `~/Library/Application Support/MoMo Notch/`；下載與轉檔預設輸出至 `~/Downloads/MoMo Notch/`。
- YouTube 下載需要另行安裝可用的 `yt-dlp`。行事曆可新增活動，尚未提供修改或刪除既有活動。
- 互動式終端機使用 SwiftTerm 1.99.3。Agents 顯示本機 Codex 工作階段的狀態摘要。

## 剪貼簿歷程

從舊版升級會沿用原本的記錄開關；若原本已啟用，升級後也會記錄圖片。首頁預設顯示既有歷程與縮圖，暫停記錄不會隱藏已存內容。分享螢幕前可在「設定 → Nook → 首頁小工具」關閉剪貼簿預覽；提詞機的分享隱私設定不會隱藏剪貼簿。

點一下卡片可再次複製；圖片會以圖片格式複製，文字與連結以文字複製。右鍵可預覽完整內容、釘選或移除，搜尋支援文字及有提供來源資訊的 App 名稱。圖片頁籤可只顯示圖片。歷程只儲存在這台 Mac，不會上傳或同步到其他裝置。

在「設定 → 剪貼簿 → 歷程保留」可選擇 1、7、30、90 天或「不按時間清除」，也可從剪貼簿右上角選單直接進入。預設不按時間清除。期限從最後一次擷取該內容起算，一天為 24 小時；縮短期限且有到期紀錄時，會先列出將清除的筆數供確認。釘選項目不受期限影響。暫停記錄時仍會清理到期項目；關閉 App 期間到期的內容，會在下次啟動或開啟歷程時清除。

全部歷程合計最多 100 筆，文字總量上限 10 MiB，圖片總量上限 40 MiB。容量不足時優先保留釘選項目，但釘選仍受總容量限制。單筆文字最多 1 MiB。圖片接受剪貼簿中的 PNG、JPEG、TIFF，儲存為 PNG，最長邊最多 4,096 px、單張最多 8 MiB；必要時會縮小圖片，因此不適合作為原圖備份。超過 64 MiB 或約 3,355 萬像素的輸入不收錄。此功能記錄實際圖片資料，不會因為複製 Finder 中的檔案路徑就讀入該圖檔。

清除歷程也會移除其中保存的圖片，不會刪除來源檔案。程式會略過帶有隱密、暫存與已知密碼管理器標記的內容；未加標記的敏感文字無法保證自動辨識。

## 顯示器適配

寬度與高度依目前螢幕的 AppKit 避讓區取得，不再強制把窄型動態島拉寬。窄型動態島螢幕的 MoMo 外框保持頂部定位，收合高度依相機避讓區取得，黑色膠囊寬度依相機避讓區取得，相機左右各保留 12 點的點擊空間；展開時由同一膠囊長成面板，不另設下方把手。內容頂部保留至少 56 點，讓系統的麥克風等狀態指示與工具內容分開。傳統寬瀏海保留貼頂形狀，左右各增加 12 點近乎透明的點擊區，不拉寬黑色外觀；沒有瀏海的外接螢幕也使用 72 × 6 點把手。AppKit 不提供原生狀態區的即時展開尺寸，此處依螢幕安全區留白。Nook 小工具在窄螢幕放不下時可水平捲動。

傳統寬瀏海沿用 0.1.6 的幾何基準。本版涵蓋 190 × 32、185 × 38 點尺寸的版面測試，並以隔離的 DEBUG 模擬寬瀏海檢查操作；本輪未取得寬瀏海實機重測，不等同所有機型已完成實機驗證。

測試項目與目前進度見 [測試說明](docs/testing.md)。

## 授權與來源

本專案自行撰寫的部分採用 [MIT License](LICENSE)。SwiftTerm 1.99.3 採用 MIT 授權，第三方套件授權文字位於 `Resources/Licenses/`。
