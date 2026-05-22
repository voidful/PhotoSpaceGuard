# PhotoSpaceGuard

PhotoSpaceGuard 是一個 iOS 17+ SwiftUI 產品 App，用於整理照片與影片並釋放儲存空間。UX 採「傻瓜相機」思路：首頁只有掃描、結果摘要與快速檢查，不提供額外工具抽屜。

設計原則是本地優先、漸進式權限、可解釋建議、使用 Apple 照片「最近刪除」作為還原入口，以及可審計操作日誌。

## 專案檔案樹

```text
PhotoSpaceGuard/
  App/
    PhotoSpaceGuardApp.swift
    AppDelegate.swift
    AppEnvironment.swift
  Models/
    AssetMetadata.swift
    FeatureRecord.swift
    SimilarGroup.swift
    FlowEntropyScore.swift
    AssetInformationValueScore.swift
    VideoSummary.swift
    BackupStatus.swift
    DeletionCandidate.swift
    DeletionPlan.swift
    AuditEvent.swift
    UserSettings.swift
  Services/
    PhotoAccessManager.swift
    ScannerEngine.swift
    ThumbnailProvider.swift
    FeaturePrintExtractor.swift
    SimilarityClusterer.swift
    VideoSummaryService.swift
    AudioSummaryService.swift
    FlowEntropyService.swift
    InformationValueScorer.swift
    ModelRunner.swift
    BackupVerifier.swift
    DeleteGuardService.swift
    DeletionCoordinator.swift
    AuditLogStore.swift
    BackgroundTaskScheduler.swift
  Storage/
    SQLiteStore.swift
    Schema.swift
    FeatureStore.swift
    AuditLogRepository.swift
  Views/
    OnboardingView.swift
    PermissionUpgradeView.swift
    DashboardView.swift
    AssetThumbnailView.swift
    ScanProgressView.swift
    SuggestionsView.swift
    GroupDetailView.swift
    DeleteReviewView.swift
    SecondConfirmDialog.swift
    AuditLogView.swift
    SettingsView.swift
  Utilities/
    Logger.swift
    FileExporter.swift
    SizeFormatter.swift
    TimeFormatter.swift
  Resources/
    PrivacyInfo.xcprivacy
    Models/
      OnDeviceAnomalyScorer.placeholder.md
  Tests/
    PhotoAccessManagerTests.swift
    ScannerEngineTests.swift
    SimilarityClustererTests.swift
    DeleteGuardServiceTests.swift
    DeletionCoordinatorE2ETests.swift
    BackupVerifierMockTests.swift
    AudioSummaryServiceTests.swift
    FlowEntropyServiceTests.swift
    InformationValueScorerTests.swift
  README.md
```

## 建立 Xcode 專案

本工作區已包含可直接開啟的 Xcode 專案：

```text
PhotoSpaceGuard.xcodeproj
```

此 project 內含：

- iOS App target：`PhotoSpaceGuard`
- Unit Test target：`PhotoSpaceGuardTests`
- Shared scheme：`PhotoSpaceGuard`
- Info.plist：`PhotoSpaceGuard/Config/Info.plist`
- 開源版預設使用 placeholder bundle id：`com.example.PhotoSpaceGuard`，正式上架或真機測試前請改成你自己的 reverse-DNS bundle id 與 Apple development team。

已用以下指令驗證可被 Xcode 辨識為 App 並成功建置：

```bash
xcodebuild -list -project PhotoSpaceGuard.xcodeproj
xcodebuild build -project PhotoSpaceGuard.xcodeproj -scheme PhotoSpaceGuard -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
xcodebuild test -project PhotoSpaceGuard.xcodeproj -scheme PhotoSpaceGuard -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

若你要從零手動建立 Xcode project，也可以照下面步驟做：

1. Xcode 建立 `iOS App`，Product Name: `PhotoSpaceGuard`，Interface: SwiftUI，Language: Swift，Minimum Deployments: iOS 17.0。
2. 將本目錄下 `App/ Models/ Services/ Storage/ Views/ Utilities/ Resources/Models/` 加入 App target。
3. 將 `Tests/` 加入 Unit Test target，並確認 test target 可 `@testable import PhotoSpaceGuard`。
4. Linked Frameworks 使用系統 framework：SwiftUI、Photos、PhotosUI、Vision、CoreML、AVFoundation、BackgroundTasks、SQLite3。

## Info.plist keys

```xml
<key>ITSAppUsesNonExemptEncryption</key>
<false/>
<key>NSPhotoLibraryAddUsageDescription</key>
<string>整理相簿只有在你主動選擇將內容加入照片圖庫時才會寫入；整理與刪除流程不會自動新增照片。</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>整理相簿需要讀取照片與影片中繼資料，用於本機整理、相似度分析與刪除前審查。</string>
<key>BGTaskSchedulerPermittedIdentifiers</key>
<array>
  <string>com.photospaceguard.nightly-scan</string>
</array>
<key>UIBackgroundModes</key>
<array>
  <string>processing</string>
</array>
<key>UISupportedInterfaceOrientations</key>
<array>
  <string>UIInterfaceOrientationPortrait</string>
  <string>UIInterfaceOrientationPortraitUpsideDown</string>
  <string>UIInterfaceOrientationLandscapeLeft</string>
  <string>UIInterfaceOrientationLandscapeRight</string>
</array>
<key>UISupportedInterfaceOrientations~ipad</key>
<array>
  <string>UIInterfaceOrientationPortrait</string>
  <string>UIInterfaceOrientationPortraitUpsideDown</string>
  <string>UIInterfaceOrientationLandscapeLeft</string>
  <string>UIInterfaceOrientationLandscapeRight</string>
</array>
```

App 不設定 `UIRequiresFullScreen`，因此 iPhone / iPad 均宣告支援四個介面方向，以符合 iPad 多工與 App Store 檢查。若未來做 NAS / 區網備份，可加入 `NSLocalNetworkUsageDescription`，但 MVP 的 NAS / WebDAV / SMB 驗證流程未指定。若使用 CloudKit，需在 Signing & Capabilities 開啟 iCloud + CloudKit 並設定 container；MVP 只建議同步 metadata，不同步原始照片。

## Privacy Manifest

`PhotoSpaceGuard/Resources/PrivacyInfo.xcprivacy` 已加入 target resources。內容宣告：

- `NSPrivacyTracking = false`
- `NSPrivacyCollectedDataTypes = []`
- Required Reason API：`NSPrivacyAccessedAPICategoryUserDefaults`，理由 `CA92.1`，用於保存快速檢查中「已留下」的本機記錄。

目前沒有第三方 SDK、廣告追蹤、第三方 AI 或外部資料上傳。若未來把照片、影片、embedding、音訊摘要或 metadata 傳出裝置，必須更新 Privacy Manifest、App Store Connect App Privacy 與使用者同意流程。

## Capabilities

- Photos Library：由 PhotoKit / PhotosUI 使用。
- Background Modes：勾選 `Background processing`。
- BackgroundTasks：identifier 使用 `com.photospaceguard.nightly-scan`。
- iCloud / CloudKit：可選，MVP 預設不開啟。

## 主要使用流程

1. 進入首頁，按「開始安全掃描」。
2. App 只做本機分析，整理出「可檢查項目」。
3. 使用者按「查看建議」，用縮圖快速看重複、相似、影片或照片流提醒。
4. 使用者快速檢查時右滑留下、左滑準備刪除。
5. 快速檢查結束後按「刪除選取項目」即可送出刪除請求；guard 會再次檢查操作日誌、前景流程、四軸條件與「會進入 Apple 最近刪除」提示。

主畫面刻意不顯示 entropy、feature print、dry-run 等工程字眼。這些仍存在於服務層與 README，作為產品差異化與安全保證。

## 產品行為

- 首次啟動用 PhotosPicker 體驗，不要求完整相簿權限。
- 掃整庫時才請求 `PHPhotoLibrary.requestAuthorization(for: .readWrite)`。
- 掃描採 metadata-first：`localIdentifier`、日期、media type、duration、尺寸、favorite、burstIdentifier、subtypes。
- Vision 使用 `VNGenerateImageFeaturePrintRequest` 產生 feature print；主掃描會對最近一批照片建立/重用本機 feature cache，產生可見的視覺相似群組。
- 影片摘要用 `AVAssetImageGenerator` 抽 3 到 8 張 keyframe，並提供 lowMotionScore。
- Audio summary 使用 `AVAssetReader` 解碼 Float32 PCM，在本機計算 RMS / Peak / Silence / Clipping；SoundAnalysis 分類模型未指定。
- 「照片流提醒」使用 entropy lens：把時間相鄰照片/影片視為 token 序列，對前後文突兀的項目提高人工審查優先度；UI 只顯示「需要你看一下」。
- 「資訊價值」使用四軸決策：Novelty / Redundancy / Utility / Risk。Entropy 只影響 Novelty 與排序，不直接授權刪除。
- 背景任務只掃描、預熱縮圖、更新建議，絕不刪除。

## 大圖庫與 10GB+ 防卡策略

互動掃描採用「先快、再深」策略，避免 10GB 以上圖庫讓 UI 像卡住：

- metadata 掃描每 350 筆分批處理，分批寫入 SQLite，並即時更新進度。
- SQLite metadata 寫入使用 transaction + prepared statement batch，不逐筆 prepare/commit。
- 每個 batch 之後呼叫 `Task.yield()`，讓 SwiftUI loading 與進度文字可以更新。
- exact duplicate、照片流 entropy、資訊價值 scoring 移到背景 task 執行，避免佔住主執行緒。
- 互動結果先把高收益群組排前面，列表使用 lazy rendering；使用者可一次選取多項，刪除不限數量與容量。
- Vision feature print 是重型步驟，互動掃描最多先分析最近 120 張照片，且估計容量達 10GB 後會進入大圖庫模式，先回傳可用建議。
- 原始照片/影片不會在掃描階段整批讀入記憶體；刪除交由 PhotoKit 移到 Apple 照片「最近刪除」，App 不建立自己的回收站副本。

後續可把「繼續深入掃描」做成夜間 BGProcessingTask，逐步擴充 feature cache，而不是讓使用者在前景等待整庫重分析。

## 差異化：照片流 Entropy

`FlowEntropyService` 會將照片時間線轉成簡化 token，例如媒體類型、截圖/Live Photo/影片、時間間隔、容量 bucket、尺寸 bucket，以及可接入的視覺群組 token。它用雙向 Markov 近似估計「在前後照片流中，此項有多難被預測」：

- forward entropy：由前一項預測目前項目的 surprise。
- backward entropy：由後一項反推目前項目的 surprise。
- local outlier score：雙向 surprise 平均值。
- deletion prior：只作排序，不授權刪除。

這個能力只作為背景排序訊號，不提供獨立工具頁。一般建議頁只用簡單語言顯示「和前後照片不太一樣」。突兀可能是垃圾，也可能是重要事件；所以它永遠只能產生候選，不能繞過 audit log、四軸條件、Apple 最近刪除提示或使用者主動刪除動作。

## 四軸資訊價值決策

`InformationValueScorer` 會把每個資產評成四個本機分數：

- `Novelty`：由照片流 entropy、事件稀有度、媒體子型別推估。
- `Redundancy`：由 exact duplicate、Vision 相似群、連拍、事件內密度與同日密度推估。
- `Utility`：由收藏、編輯、解析度、Live Photo、合理影片長度與稀有性推估。
- `Risk`：由敏感、收藏、編輯、唯一、Live Photo、大檔案與高突兀低冗餘情境推估。

最後的 `deleteCandidateScore` 只作候選排序。高 entropy 但低冗餘的照片會被視為「可能稀有重要」，預設提高風險並降低刪除排序。這對旅行、節慶、文件型相簿比較安全。

## 刪除安全規則

所有真正刪除集中在 `Services/DeletionCoordinator.swift` 與 `PhotoKitPhotoLibraryDeleter`。`DeleteGuardService` 會強制檢查：

- `dryRun == false`
- 使用者在前景流程主動按下刪除
- 外部備份狀態只作提示；App 不做永久刪除，PhotoKit 刪除會移到 Apple 照片「最近刪除」
- 高風險旗標 `sensitive / favorite / edited / unique` 必須逐項勾選
- 已提示使用者刪除後會進入 Apple 照片「最近刪除」
- 操作日誌寫入完成
- 只能由前景 UI 流程啟動

程式中刪除或相關 mutation 位置已標註：

```swift
// TODO: DOUBLE_CHECK_REQUIRED
// TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
// TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
// TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
```

## SQLite schema

Migration version: `schema_migrations.version = 2`

- `asset_metadata(local_id, media_type, subtype, creation_date, duration, pixel_width, pixel_height, file_size_estimate, is_favorite, is_live_photo, burst_id, local_state_json, updated_at)`
- `feature_records(asset_id, feature_blob, model_version, distance_cache_json, updated_at)`
- `similar_groups(id, group_type, representative_asset_id, members_json, primary_reason, estimated_reclaimable_bytes, created_at)`
- `deletion_candidates(asset_id, batch_id, reasons_json, backup_status, risk_flags_json, estimated_bytes, user_explicitly_included, created_at)`
- `audit_events(id, batch_id, event_type, detail_json, created_at)`
- `information_value_scores(asset_id, novelty, redundancy, utility, risk, delete_candidate_score, confidence, reasons_json, updated_at)`

## 隱私與資料

一般使用者 UI 不顯示「同步設定」或外部備份清單等工程詞彙。設定頁只保留三件事：

- 隱私：只在本機分析，掃描不會上傳原始照片。
- 刪除方式：不限制單次清理數量與容量，並明確提示 Apple 最近刪除。
- 資料管理：操作紀錄。

內部只保留外部備份 provider protocol，供未來專業版或企業情境接 CloudKit、NAS、WebDAV、SMB 或其他外部備份驗證。目前一般版不提供外部清單匯入，也不會同步原始照片。若未來接第三方 AI 或雲端模型，必須另做明確同意流程；目前不實作。

## 使用者同意文案

- 「我們只在本機分析你的照片。」
- 「只有在你明確選擇外部備份功能時，我們才會把你選擇的資料交給指定位置。」
- 「PhotoSpaceGuard 不建立自己的回收站；刪除後請到照片 App 的『最近刪除』還原。」

## App Store 隱私揭露建議

- App Store Connect 必須提供公開的 Privacy Policy URL；草稿在 `../AppStore/PrivacyPolicy.zh-Hant.md`。
- 若目前版本維持本機優先且資料不離開裝置，App Privacy 可填 `Data Collected: No`。
- 照片/影片讀取用途：本機整理、相似度分析、影片摘要、刪除前審查。
- 是否同步 metadata 到 CloudKit：預設否；若啟用需揭露同步欄位。
- 是否保留操作日誌：是，保存在本機 SQLite，不傳出裝置。
- 是否使用外部模型或第三方 AI：目前否。
- 上架文案、審核備註與 checklist 放在 `../AppStore/`。

## 未指定項目

- 真實 anomaly / density model 權重：未指定。
- 第三方雲端服務 API key：未指定。
- OneDrive / NAS / WebDAV / SMB / iCloud Photos 的逐資產驗證 API：未指定。
- Vision feature print 可否直接穩定序列化為自定義向量於所有最低部署版本：版本行為未指定。
- 真實耗電 benchmark、大圖庫掃描耗時：未指定。
- 真實音訊分類模型與其可用性：未指定。
- 具體外部備份認證流程：未指定。

## Core ML 接入

`Services/ModelRunner.swift` 提供：

- `HeuristicScorer`：MVP fallback，保證 build 成功。
- `CoreMLScorer`：嘗試載入 bundle 內 `OnDeviceAnomalyScorer.mlmodelc`，沒有模型時 fallback。

真實模型權重目前未指定。未來若做模型下載，請列為後續工作，加入簽章驗證、版本 pinning、隱私同意與 rollback。

## 手動驗證案例

1. 選 20 張相似照片。
2. 選 3 段短影片。
3. 驗證 UI 先產生安全預覽，不直接刪除。
4. 驗證每個候選顯示刪除理由、備份狀態、風險標記與預估容量。
5. 驗證未外部備份候選會顯示 Apple 最近刪除提示。
6. 驗證快速檢查結束後，一次按下「刪除選取項目」即可進入系統刪除流程。
7. 驗證刪除前會寫入操作紀錄並再次通過 guard。
8. 驗證背景掃描不會呼叫刪除 API。

## CI 建議

```bash
xcodebuild build -scheme PhotoSpaceGuard -destination 'platform=iOS Simulator,name=iPhone 15'
xcodebuild test -scheme PhotoSpaceGuard -destination 'platform=iOS Simulator,name=iPhone 15'
```

至少執行單元測試與一個整合測試 target。建議測試矩陣：

- 低記憶體小螢幕機型 1 台
- 主流機型 1 台
- 新款 Pro 機型 1 台
- 最低部署版本 iOS 17
- 最新公開 iOS 版本
- 圖庫小 / 中 / 大三種情境

具體耗電 benchmark 與大圖庫實測時間目前未指定。
