import Foundation
import Photos
import SwiftUI

public struct DashboardSummary: Sendable {
    public var reclaimableBytes: Int64
    public var pendingCandidateCount: Int
    public var unverifiedBackupCount: Int
    public var flowOutlierCount: Int
    public var lastScanDate: Date?

    public static let empty = DashboardSummary(
        reclaimableBytes: 0,
        pendingCandidateCount: 0,
        unverifiedBackupCount: 0,
        flowOutlierCount: 0,
        lastScanDate: nil
    )
}

public struct ScanActivity: Equatable, Sendable {
    public let title: String
    public let detail: String
    public let progress: Double
    public let stageIndex: Int
    public let stageCount: Int
    public let iconName: String

    public init(
        title: String,
        detail: String,
        progress: Double,
        stageIndex: Int,
        stageCount: Int = 6,
        iconName: String
    ) {
        self.title = title
        self.detail = detail
        self.progress = min(1, max(0, progress))
        self.stageIndex = max(0, stageIndex)
        self.stageCount = max(1, stageCount)
        self.iconName = iconName
    }

    public static let idle = ScanActivity(
        title: "準備掃描",
        detail: "按一下開始，我們會先讀取中繼資料。",
        progress: 0,
        stageIndex: 0,
        iconName: "sparkles"
    )

    public static let finished = ScanActivity(
        title: "掃描完成",
        detail: "建議已整理好，請查看結果。",
        progress: 1,
        stageIndex: 6,
        iconName: "checkmark.seal"
    )
}

/// Composition root for MVVM views and services.
public final class AppEnvironment: ObservableObject {
    private static let quickReviewKeptAssetIDsKey = "PhotoSpaceGuard.quickReviewKeptAssetIDs.v1"
    private static let metadataBatchSize = 350
    private static let interactiveAnalysisAssetLimit = 6_000
    private static let interactiveRecentAssetLimit = 4_500
    private static let interactiveOpportunityAssetLimit = 1_500
    private static let interactiveDuplicateGroupLimit = 120
    private static let interactiveCandidateLimit = Int.max
    private static let displayedGroupLimit = 80
    private static let displayedGroupMemberLimit = 24
    private static let visualFeatureAssetLimit = 90
    private static let visualFeatureTargetSize = CGSize(width: 256, height: 256)
    private static let visualFeatureEstimatedByteBudget: Int64 = 10 * 1024 * 1024 * 1024

    public static let shared: AppEnvironment = {
        do {
            return try AppEnvironment()
        } catch {
            fatalError("Failed to initialize AppEnvironment: \(error)")
        }
    }()

    public let sqliteStore: SQLiteStore
    public let featureStore: FeatureStoreType
    public let photoAccessManager: PhotoAccessManaging
    public let scannerEngine: ScannerEngineType
    public let featurePrintExtractor: FeaturePrintExtracting
    public let similarityClusterer: SimilarityClustering
    public let flowEntropyScorer: FlowEntropyScoring
    public let informationValueScorer: InformationValueScoring
    public let videoSummaryService: VideoSummaryServicing
    public let audioSummaryService: AudioSummaryServicing
    public let modelRunner: ModelRunning
    public let backupVerifier: BackupVerifying
    public let deleteGuardService: DeleteGuardServicing
    public let deletionCoordinator: DeletionCoordinating
    public let auditLogStore: AuditLogStoring
    public let backgroundTaskScheduler: BackgroundTaskScheduling

    @Published public var dashboardSummary = DashboardSummary.empty
    @Published public var suggestedGroups: [SimilarGroup] = []
    @Published public var deletionCandidates: [DeletionCandidate] = []
    @Published public var isScanning = false
    @Published public var scanActivity = ScanActivity.idle
    @Published public var scanErrorMessage: String?
    @Published public var userSettings = UserSettings()

    @MainActor private var lastMetadataProgressUpdate = Date.distantPast

    public init() throws {
        let sqliteStore = try SQLiteStore()
        let featureStore = FeatureStore(store: sqliteStore)
        let scanner = ScannerEngine(featureStore: featureStore)
        let thumbnailProvider = ThumbnailProvider()
        let auditRepository = SQLiteAuditLogRepository(store: sqliteStore)
        let auditLogStore = AuditLogStore(repository: auditRepository)
        let deleteGuard = DeleteGuardService()
        let audioService = AudioSummaryService()
        let videoService = VideoSummaryService(audioSummaryService: audioService)
        let backupVerifier = BackupVerifier(providers: [])

        self.sqliteStore = sqliteStore
        self.featureStore = featureStore
        self.photoAccessManager = PhotoAccessManager()
        self.scannerEngine = scanner
        self.featurePrintExtractor = FeaturePrintExtractor(thumbnailProvider: thumbnailProvider, featureStore: featureStore)
        self.similarityClusterer = SimilarityClusterer()
        self.flowEntropyScorer = FlowEntropyService()
        self.informationValueScorer = InformationValueScorer()
        self.audioSummaryService = audioService
        self.videoSummaryService = videoService
        self.modelRunner = CoreMLScorer()
        self.backupVerifier = backupVerifier
        self.deleteGuardService = deleteGuard
        self.auditLogStore = auditLogStore
        self.deletionCoordinator = DeletionCoordinator(
            guardService: deleteGuard,
            auditLogStore: auditLogStore
        )
        self.backgroundTaskScheduler = BackgroundTaskScheduler(scanner: scanner)
    }

    /// Persists a quick-review keep decision so the same asset is not shown again next time.
    @MainActor
    public func markQuickReviewKept(assetID: String) {
        var keptIDs = Self.quickReviewKeptAssetIDs()
        keptIDs.insert(assetID)
        Self.saveQuickReviewKeptAssetIDs(keptIDs)
        applyQuickReviewKeepFilter(keptIDs: keptIDs)
    }

    /// Removes a previous keep decision when the user goes back and queues the item for deletion.
    @MainActor
    public func unmarkQuickReviewKept(assetID: String) {
        var keptIDs = Self.quickReviewKeptAssetIDs()
        guard keptIDs.remove(assetID) != nil else { return }
        Self.saveQuickReviewKeptAssetIDs(keptIDs)
    }

    /// Commits quick-review keep/delete decisions in one UI update.
    /// This avoids re-filtering large suggestion lists on every card swipe.
    @MainActor
    public func commitQuickReviewKeepDecisions(keptIDs: Set<String>, unkeptIDs: Set<String>) {
        guard !keptIDs.isEmpty || !unkeptIDs.isEmpty else { return }
        var storedKeptIDs = Self.quickReviewKeptAssetIDs()
        storedKeptIDs.formUnion(keptIDs)
        storedKeptIDs.subtract(unkeptIDs)
        Self.saveQuickReviewKeptAssetIDs(storedKeptIDs)
        applyQuickReviewKeepFilter(keptIDs: storedKeptIDs)
    }

    /// Removes items that were deleted from the visible review lists immediately after PhotoKit succeeds.
    @MainActor
    public func removeQuickReviewItems(assetIDs: [String]) {
        let removedIDs = Set(assetIDs)
        guard !removedIDs.isEmpty else { return }
        deletionCandidates.removeAll { removedIDs.contains($0.asset.localIdentifier) }
        suggestedGroups = Self.groupsRemovingDeletedAssets(suggestedGroups, deletedIDs: removedIDs)
        refreshDashboardSummaryFromCurrentSuggestions()
    }

    /// Runs a real PhotoKit metadata scan and builds explainable cleanup suggestions.
    /// External backup status remains an optional reason; deletion recovery uses Apple Photos' Recently Deleted.
    @MainActor
    public func refreshLibrarySuggestions(limit: Int? = nil) async {
        isScanning = true
        scanErrorMessage = nil
        lastMetadataProgressUpdate = .distantPast
        updateScanActivity(
            title: "準備安全掃描",
            detail: "先確認權限與本機索引，這一步不會刪除任何內容。",
            progress: 0.04,
            stageIndex: 0,
            iconName: "lock.shield"
        )
        defer { isScanning = false }

        do {
            await Task.yield()
            updateScanActivity(
                title: "正在讀取相簿資料",
                detail: "只先讀取日期、尺寸、媒體類型與估計容量。",
                progress: 0.12,
                stageIndex: 1,
                iconName: "photo.stack"
            )
            let assets = try await scannerEngine.metadataFirstScan(
                limit: limit,
                batchSize: Self.metadataBatchSize
            ) { [weak self] progress in
                await self?.updateMetadataScanProgress(progress)
            }
            let analysisAssets = await Task.detached(priority: .userInitiated) {
                Self.interactiveAnalysisAssets(from: assets)
            }.value
            let largeLibraryMode = analysisAssets.count < assets.count
            if largeLibraryMode {
                updateScanActivity(
                    title: "已啟用大圖庫模式",
                    detail: "已索引 \(assets.count) 項；先分析最值得看的 \(analysisAssets.count) 項，避免一次吃滿記憶體。",
                    progress: 0.22,
                    stageIndex: 1,
                    iconName: "speedometer"
                )
                await Task.yield()
            }

            updateScanActivity(
                title: "正在找重複項目",
                detail: "比較拍攝時間、尺寸、長度與連拍資訊。",
                progress: 0.26,
                stageIndex: 2,
                iconName: "square.grid.2x2"
            )
            await Task.yield()
            let buckets = await Task.detached(priority: .userInitiated) {
                SimilarityClusterer().findExactDuplicateBuckets(analysisAssets)
            }.value
            let rankedDuplicateBuckets = buckets
                .sorted { Self.reclaimableBytes(in: $0) > Self.reclaimableBytes(in: $1) }
                .prefix(Self.interactiveDuplicateGroupLimit)

            updateScanActivity(
                title: "正在理解照片流",
                detail: "把前後照片當成時間序列，找出需要你看一下的突兀項目。",
                progress: 0.38,
                stageIndex: 3,
                iconName: "waveform.path.ecg"
            )
            await Task.yield()
            let entropyScores = await Task.detached(priority: .userInitiated) {
                FlowEntropyService().score(assets: analysisAssets)
            }.value
            let entropyByID = Dictionary(uniqueKeysWithValues: entropyScores.map { ($0.assetID, $0) })
            let exactGroupSizes = exactGroupSizeMap(from: buckets)

            updateScanActivity(
                title: "正在排序建議",
                detail: "綜合相似度、重要性與風險，先保守篩選候選。",
                progress: 0.50,
                stageIndex: 4,
                iconName: "slider.horizontal.3"
            )
            await Task.yield()
            let informationContext = InformationValueContext(
                entropyByAssetID: entropyByID,
                exactDuplicateGroupSizes: exactGroupSizes
            )
            let informationScores = await Task.detached(priority: .userInitiated) {
                InformationValueScorer().score(
                    assets: analysisAssets,
                    context: informationContext
                )
            }.value
            var groups: [SimilarGroup] = []
            var candidates: [DeletionCandidate] = []
            var candidateIDs = Set<String>()
            let exactCandidateEstimate = rankedDuplicateBuckets.reduce(0) { $0 + max(0, $1.count - 1) }
            var exactBackupChecks = 0

            for bucket in rankedDuplicateBuckets {
                guard candidates.count < Self.interactiveCandidateLimit else { break }
                guard let keeper = bucket.max(by: { assetKeepRank($0) < assetKeepRank($1) }) else { continue }
                var members: [SimilarGroupMember] = []
                for asset in bucket {
                    let isKeeper = asset.localIdentifier == keeper.localIdentifier
                    let informationValue = informationScores[asset.localIdentifier]
                    let reasons = isKeeper
                        ? keepReasons(for: asset)
                        : fourAxisDeleteReasons(
                            for: asset,
                            score: informationValue,
                            baseReasons: deleteReasons(for: asset, keeper: keeper, groupSize: bucket.count)
                        )
                    let entropyReasons = entropyByID[asset.localIdentifier]?.reasons ?? []
                    let valueReasons = informationReasons(for: asset.localIdentifier, scores: informationScores)
                    var status: BackupVerificationStatus = .unknown
                    if !isKeeper, informationValue?.passesFourAxisGate == true {
                        if exactBackupChecks % 8 == 0 {
                            updateScanActivity(
                                title: "正在檢查四軸保護",
                                detail: exactCandidateEstimate == 0
                                    ? "低效用、低風險項目會進候選；刪除仍需你主動按下刪除。"
                                    : "已檢查 \(exactBackupChecks)/\(exactCandidateEstimate) 個四軸候選。",
                                progress: 0.54 + min(0.08, Double(exactBackupChecks) / Double(max(1, exactCandidateEstimate)) * 0.08),
                                stageIndex: 4,
                                iconName: "checkmark.shield"
                            )
                            await Task.yield()
                        }
                        status = await backupVerifier.combinedStatus(for: asset)
                        exactBackupChecks += 1
                    }
                    let isApprovedCandidate = !isKeeper &&
                        candidates.count < Self.interactiveCandidateLimit &&
                        informationValue?.passesFourAxisGate == true
                    members.append(
                        SimilarGroupMember(
                            assetID: asset.localIdentifier,
                            distanceToRepresentative: 0,
                            suggestedAction: isKeeper ? .keep : (isApprovedCandidate ? .reviewForDeletion : .ignore),
                            reasons: reasons + Array(valueReasons.prefix(2)) + (isKeeper ? [] : backupGateReasons(status: status, score: informationValue)) + Array(entropyReasons.prefix(1)),
                            estimatedBytes: informationValue?.passesFourAxisGate == true ? asset.fileSizeEstimate : 0
                        )
                    )
                    if isApprovedCandidate, let informationValue {
                        candidates.append(
                            DeletionCandidate(
                                asset: asset,
                                reasons: reasons + valueReasons + backupGateReasons(status: status, score: informationValue) + entropyReasons,
                                backupStatus: status,
                                informationValue: informationValue,
                                estimatedBytes: asset.fileSizeEstimate,
                                userExplicitlyIncluded: false
                            )
                        )
                        candidateIDs.insert(asset.localIdentifier)
                    }
                }
                groups.append(
                    SimilarGroup(
                        groupType: .exactDuplicate,
                        representativeAssetID: keeper.localIdentifier,
                        members: members,
                        primaryReason: "四軸決策使用重複訊號作為冗餘特徵；低效用、低風險者會進候選，刪除後會進入 Apple 最近刪除",
                        estimatedReclaimableBytes: members.reduce(0) { $0 + $1.estimatedBytes }
                    )
                )
            }

            updateScanActivity(
                title: "正在比對相似照片",
                detail: "使用低解析縮圖建立本機特徵，只產生建議。",
                progress: 0.64,
                stageIndex: 5,
                iconName: "rectangle.on.rectangle.angled"
            )
            await Task.yield()
            let visualResult = await buildVisualSimilaritySuggestions(
                assets: analysisAssets,
                existingCandidateIDs: candidateIDs,
                entropyByID: entropyByID
            )
            groups.append(contentsOf: visualResult.groups)
            candidates.append(contentsOf: visualResult.candidates)
            if candidates.count > Self.interactiveCandidateLimit {
                candidates = Array(candidates.prefix(Self.interactiveCandidateLimit))
            }
            candidateIDs.formUnion(visualResult.candidates.map { $0.asset.localIdentifier })

            updateScanActivity(
                title: "正在檢查刪除保護",
                detail: "真正刪除前仍需要你確認，刪除後會進入 Apple 照片的最近刪除。",
                progress: 0.82,
                stageIndex: 5,
                iconName: "checkmark.shield"
            )
            await Task.yield()
            let assetsByID = Dictionary(uniqueKeysWithValues: analysisAssets.map { ($0.localIdentifier, $0) })
            for score in entropyScores
                .filter({
                    (informationScores[$0.assetID]?.passesFourAxisGate ?? false) &&
                    !candidateIDs.contains($0.assetID)
                })
                .sorted(by: {
                    (informationScores[$0.assetID]?.deleteCandidateScore ?? $0.deletionPrior) >
                    (informationScores[$1.assetID]?.deleteCandidateScore ?? $1.deletionPrior)
                })
                .prefix(30) {
                guard candidates.count < Self.interactiveCandidateLimit else { break }
                guard let asset = assetsByID[score.assetID],
                      let informationValue = informationScores[asset.localIdentifier]
                else { continue }
                let status = await backupVerifier.combinedStatus(for: asset)
                let valueReasons = informationReasons(for: asset.localIdentifier, scores: informationScores)
                let reasons = score.reasons + [
                    "flow entropy：\(String(format: "%.2f", score.entropyBits)) bits",
                    "刪除 prior：\(String(format: "%.0f", score.deletionPrior * 100))%，仍需人工確認"
                ] + valueReasons + backupGateReasons(status: status, score: informationValue)
                groups.append(
                    SimilarGroup(
                        groupType: .flowOutlier,
                        representativeAssetID: asset.localIdentifier,
                        members: [
                            SimilarGroupMember(
                                assetID: asset.localIdentifier,
                                distanceToRepresentative: Float(score.entropyBits),
                                suggestedAction: .reviewForDeletion,
                                reasons: reasons,
                                estimatedBytes: asset.fileSizeEstimate
                            )
                        ],
                        primaryReason: "四軸決策：照片流突兀，同時效用低、風險低；刪除後會進入 Apple 最近刪除",
                        estimatedReclaimableBytes: asset.fileSizeEstimate
                    )
                )
                candidates.append(
                    DeletionCandidate(
                        asset: asset,
                        reasons: reasons,
                        backupStatus: status,
                        informationValue: informationValue,
                        estimatedBytes: asset.fileSizeEstimate,
                        riskFlags: asset.defaultRiskFlags,
                        userExplicitlyIncluded: false
                    )
                )
                candidateIDs.insert(asset.localIdentifier)
            }

            updateScanActivity(
                title: "正在整理結果",
                detail: "把建議轉成可檢查的清單與容量摘要。",
                progress: 0.94,
                stageIndex: 6,
                iconName: "checklist"
            )
            await Task.yield()
            let rawDisplayCandidates = Array(candidates.prefix(Self.interactiveCandidateLimit))
            let reviewGroups = groups.filter { group in
                group.members.contains {
                    $0.suggestedAction == .reviewForDeletion ||
                    Self.isLockedFourAxisMember($0)
                }
            }
            let rawDisplayGroups = Self.displayReadyGroups(reviewGroups)
            let keptIDs = Self.quickReviewKeptAssetIDs()
            let filteredSuggestions = Self.suggestionsHidingKeptAssets(
                groups: rawDisplayGroups,
                candidates: rawDisplayCandidates,
                keptIDs: keptIDs
            )
            let displayCandidates = filteredSuggestions.candidates
            let displayGroups = filteredSuggestions.groups
            let lockedSuggestionCount = displayGroups.reduce(0) { count, group in
                count + group.members.filter(Self.isLockedFourAxisMember).count
            }
            let candidateBytes = displayCandidates.reduce(0) { $0 + $1.estimatedBytes }
            let potentialBytes = displayGroups.reduce(0) { $0 + $1.estimatedReclaimableBytes }
            suggestedGroups = displayGroups
            deletionCandidates = displayCandidates
            dashboardSummary = DashboardSummary(
                reclaimableBytes: candidateBytes > 0 ? candidateBytes : potentialBytes,
                pendingCandidateCount: displayCandidates.count,
                unverifiedBackupCount: displayCandidates.filter { !$0.backupStatus.allowsDeletion }.count + lockedSuggestionCount,
                flowOutlierCount: displayGroups.filter { $0.groupType == .flowOutlier }.count,
                lastScanDate: Date()
            )
            let overflowCount = max(0, candidates.count - displayCandidates.count)
            updateScanActivity(
                title: "掃描完成",
                detail: displayCandidates.isEmpty && lockedSuggestionCount > 0
                    ? "找到 \(lockedSuggestionCount) 項低資訊價值項目，已先保守留在詳細建議。"
                    : displayCandidates.isEmpty
                        ? "目前沒有需要你確認的清理建議。"
                        : overflowCount > 0
                        ? "先顯示最值得檢查的 \(displayCandidates.count) 項，其餘建議會留到下一輪。"
                        : "已找到 \(displayCandidates.count) 項可檢查建議。",
                progress: 1,
                stageIndex: 6,
                iconName: "checkmark.seal"
            )
        } catch {
            scanErrorMessage = error.localizedDescription
            updateScanActivity(
                title: "掃描暫停",
                detail: error.localizedDescription,
                progress: scanActivity.progress,
                stageIndex: scanActivity.stageIndex,
                iconName: "exclamationmark.triangle"
            )
        }
    }

    @MainActor
    private func updateMetadataScanProgress(_ progress: MetadataScanProgress) {
        let now = Date()
        let isFinal = progress.scannedCount >= progress.totalCount
        guard isFinal || now.timeIntervalSince(lastMetadataProgressUpdate) >= 0.24 else {
            return
        }
        lastMetadataProgressUpdate = now

        let scannedSize = ByteCountFormatter.string(fromByteCount: progress.estimatedBytes, countStyle: .file)
        let detail: String
        if progress.estimatedBytes >= Self.visualFeatureEstimatedByteBudget {
            detail = "已讀取 \(progress.scannedCount)/\(progress.totalCount) 項，約 \(scannedSize)。大圖庫模式會限制重型分析，避免卡住。"
        } else {
            detail = "已讀取 \(progress.scannedCount)/\(progress.totalCount) 項，約 \(scannedSize)。"
        }
        updateScanActivity(
            title: "正在讀取相簿資料",
            detail: detail,
            progress: 0.10 + progress.fractionCompleted * 0.16,
            stageIndex: 1,
            iconName: "photo.stack"
        )
    }

    @MainActor
    private func updateScanActivity(
        title: String,
        detail: String,
        progress: Double,
        stageIndex: Int,
        iconName: String
    ) {
        let nextActivity = ScanActivity(
            title: title,
            detail: detail,
            progress: progress,
            stageIndex: stageIndex,
            iconName: iconName
        )
        guard scanActivity != nextActivity else { return }
        withAnimation(.easeInOut(duration: 0.22)) {
            scanActivity = nextActivity
        }
    }

    private struct BuiltSuggestions {
        var groups: [SimilarGroup]
        var candidates: [DeletionCandidate]
    }

    private static func quickReviewKeptAssetIDs() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: quickReviewKeptAssetIDsKey) ?? [])
    }

    private static func saveQuickReviewKeptAssetIDs(_ ids: Set<String>) {
        UserDefaults.standard.set(Array(ids).sorted(), forKey: quickReviewKeptAssetIDsKey)
    }

    @MainActor
    private func applyQuickReviewKeepFilter(keptIDs: Set<String>) {
        let filtered = Self.suggestionsHidingKeptAssets(
            groups: suggestedGroups,
            candidates: deletionCandidates,
            keptIDs: keptIDs
        )
        suggestedGroups = filtered.groups
        deletionCandidates = filtered.candidates
        refreshDashboardSummaryFromCurrentSuggestions()
    }

    @MainActor
    private func refreshDashboardSummaryFromCurrentSuggestions() {
        let lockedSuggestionCount = suggestedGroups.reduce(0) { count, group in
            count + group.members.filter(Self.isLockedFourAxisMember).count
        }
        let candidateBytes = deletionCandidates.reduce(0) { $0 + $1.estimatedBytes }
        let potentialBytes = suggestedGroups.reduce(0) { $0 + $1.estimatedReclaimableBytes }
        dashboardSummary = DashboardSummary(
            reclaimableBytes: candidateBytes > 0 ? candidateBytes : potentialBytes,
            pendingCandidateCount: deletionCandidates.count,
            unverifiedBackupCount: deletionCandidates.filter { !$0.backupStatus.allowsDeletion }.count + lockedSuggestionCount,
            flowOutlierCount: suggestedGroups.filter { $0.groupType == .flowOutlier }.count,
            lastScanDate: dashboardSummary.lastScanDate
        )
    }

    private static func suggestionsHidingKeptAssets(
        groups: [SimilarGroup],
        candidates: [DeletionCandidate],
        keptIDs: Set<String>
    ) -> BuiltSuggestions {
        guard !keptIDs.isEmpty else {
            return BuiltSuggestions(groups: groups, candidates: candidates)
        }

        let filteredCandidates = candidates.filter {
            !keptIDs.contains($0.asset.localIdentifier)
        }
        let filteredGroups = groups.compactMap { group -> SimilarGroup? in
            let members = group.members.map { member -> SimilarGroupMember in
                guard keptIDs.contains(member.assetID),
                      member.suggestedAction == .reviewForDeletion
                else { return member }
                return SimilarGroupMember(
                    assetID: member.assetID,
                    distanceToRepresentative: member.distanceToRepresentative,
                    suggestedAction: .keep,
                    reasons: ["你已在快速檢查選擇留下，下次不再提醒"] + Array(member.reasons.prefix(2)),
                    estimatedBytes: 0
                )
            }
            guard members.contains(where: { $0.suggestedAction == .reviewForDeletion || isLockedFourAxisMember($0) }) else {
                return nil
            }
            return SimilarGroup(
                id: group.id,
                groupType: group.groupType,
                representativeAssetID: group.representativeAssetID,
                members: members,
                primaryReason: group.primaryReason,
                estimatedReclaimableBytes: members.reduce(0) {
                    $0 + ($1.suggestedAction == .reviewForDeletion ? $1.estimatedBytes : 0)
                },
                createdAt: group.createdAt
            )
        }
        return BuiltSuggestions(groups: filteredGroups, candidates: filteredCandidates)
    }

    private static func groupsRemovingDeletedAssets(_ groups: [SimilarGroup], deletedIDs: Set<String>) -> [SimilarGroup] {
        groups.compactMap { group in
            let members = group.members.filter { !deletedIDs.contains($0.assetID) }
            guard members.contains(where: { $0.suggestedAction == .reviewForDeletion || isLockedFourAxisMember($0) }) else {
                return nil
            }
            return SimilarGroup(
                id: group.id,
                groupType: group.groupType,
                representativeAssetID: group.representativeAssetID,
                members: members,
                primaryReason: group.primaryReason,
                estimatedReclaimableBytes: members.reduce(0) {
                    $0 + ($1.suggestedAction == .reviewForDeletion ? $1.estimatedBytes : 0)
                },
                createdAt: group.createdAt
            )
        }
    }

    private func buildVisualSimilaritySuggestions(
        assets: [AssetMetadata],
        existingCandidateIDs: Set<String>,
        entropyByID: [String: FlowEntropyScore]
    ) async -> BuiltSuggestions {
        let sortedImageAssets = assets
            .filter { $0.mediaType == "image" && !existingCandidateIDs.contains($0.localIdentifier) }
            .sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        var imageAssets: [AssetMetadata] = []
        imageAssets.reserveCapacity(Self.visualFeatureAssetLimit)
        var selectedBytes: Int64 = 0
        for asset in sortedImageAssets {
            guard imageAssets.count < Self.visualFeatureAssetLimit else { break }
            if selectedBytes >= Self.visualFeatureEstimatedByteBudget { break }
            imageAssets.append(asset)
            selectedBytes += asset.fileSizeEstimate
        }

        await updateScanActivity(
            title: "正在比對相似照片",
            detail: "大圖庫會先分析最近 \(imageAssets.count) 張縮圖，避免一次讀取過多照片。",
            progress: 0.64,
            stageIndex: 5,
            iconName: "rectangle.on.rectangle.angled"
        )

        var featureRecords: [FeatureRecord] = []
        for (index, metadata) in imageAssets.enumerated() {
            if index % 8 == 0 {
                await updateScanActivity(
                    title: "正在比對相似照片",
                    detail: "已分析 \(index)/\(imageAssets.count) 張縮圖。照片仍只在本機處理。",
                    progress: 0.64 + Double(index) / Double(max(1, imageAssets.count)) * 0.14,
                    stageIndex: 5,
                    iconName: "rectangle.on.rectangle.angled"
                )
                await Task.yield()
            }
            if let cached = try? featureStore.fetchFeature(assetID: metadata.localIdentifier) {
                featureRecords.append(cached)
                continue
            }
            let fetch = PHAsset.fetchAssets(withLocalIdentifiers: [metadata.localIdentifier], options: nil)
            guard let phAsset = fetch.firstObject else { continue }
            do {
                let featureData = try await featurePrintExtractor.featurePrint(
                    for: phAsset,
                    targetSize: Self.visualFeatureTargetSize
                )
                featureRecords.append(
                    FeatureRecord(
                        assetID: metadata.localIdentifier,
                        featureData: featureData,
                        modelVersion: FeaturePrintExtractor.modelVersion
                    )
                )
            } catch {
                AppLogger.scanner.warning("Vision feature extraction skipped: \(metadata.localIdentifier)")
            }
        }

        guard featureRecords.count > 1,
              let rawGroups = try? similarityClusterer.buildSimilarGroups(featureRecords, threshold: 0.10)
        else {
            return BuiltSuggestions(groups: [], candidates: [])
        }

        let assetsByID = Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, $0) })
        var reservedCandidateIDs = existingCandidateIDs
        var visualGroups: [SimilarGroup] = []
        var visualCandidates: [DeletionCandidate] = []

        for rawGroup in rawGroups {
            let groupAssets = rawGroup.members
                .compactMap { assetsByID[$0.assetID] }
                .filter { !reservedCandidateIDs.contains($0.localIdentifier) }
            guard groupAssets.count > 1,
                  let keeper = groupAssets.max(by: { assetKeepRank($0) < assetKeepRank($1) })
            else { continue }
            let visualGroupSizes = Dictionary(uniqueKeysWithValues: groupAssets.map { ($0.localIdentifier, groupAssets.count) })
            let groupInformationScores = informationValueScorer.score(
                assets: groupAssets,
                context: InformationValueContext(
                    entropyByAssetID: entropyByID,
                    visualSimilarGroupSizes: visualGroupSizes
                )
            )

            var members: [SimilarGroupMember] = []
            for asset in groupAssets {
                let isKeeper = asset.localIdentifier == keeper.localIdentifier
                let informationValue = groupInformationScores[asset.localIdentifier]
                let entropyReasons = entropyByID[asset.localIdentifier]?.reasons ?? []
                let valueReasons = informationReasons(for: asset.localIdentifier, scores: groupInformationScores)
                let reasons = isKeeper
                    ? keepReasons(for: asset)
                    : fourAxisDeleteReasons(
                        for: asset,
                        score: informationValue,
                        baseReasons: visualDeleteReasons(for: asset, keeper: keeper, groupSize: groupAssets.count)
                    )
                var status: BackupVerificationStatus = .unknown
                if !isKeeper, informationValue?.passesFourAxisGate == true {
                    await updateScanActivity(
                        title: "正在確認四軸保護",
                        detail: "低效用、低風險項目會進候選；刪除仍需你主動按下刪除。",
                        progress: 0.78,
                        stageIndex: 5,
                        iconName: "lock.shield"
                    )
                    status = await backupVerifier.combinedStatus(for: asset)
                }
                let isApprovedCandidate = !isKeeper &&
                    informationValue?.passesFourAxisGate == true &&
                    visualCandidates.count < Self.interactiveCandidateLimit
                members.append(
                    SimilarGroupMember(
                        assetID: asset.localIdentifier,
                        distanceToRepresentative: rawGroup.members.first(where: { $0.assetID == asset.localIdentifier })?.distanceToRepresentative ?? 0,
                        suggestedAction: isKeeper ? .keep : (isApprovedCandidate ? .reviewForDeletion : .ignore),
                        reasons: reasons + Array(valueReasons.prefix(2)) + (isKeeper ? [] : backupGateReasons(status: status, score: informationValue)) + Array(entropyReasons.prefix(1)),
                        estimatedBytes: informationValue?.passesFourAxisGate == true ? asset.fileSizeEstimate : 0
                    )
                )
                guard isApprovedCandidate, let informationValue else { continue }
                visualCandidates.append(
                    DeletionCandidate(
                        asset: asset,
                        reasons: reasons + valueReasons + backupGateReasons(status: status, score: informationValue) + entropyReasons,
                        backupStatus: status,
                        informationValue: informationValue,
                        estimatedBytes: asset.fileSizeEstimate,
                        userExplicitlyIncluded: false
                    )
                )
                reservedCandidateIDs.insert(asset.localIdentifier)
            }

            let reclaimable = members.reduce(0) { $0 + $1.estimatedBytes }
            visualGroups.append(
                SimilarGroup(
                    groupType: .visuallySimilar,
                    representativeAssetID: keeper.localIdentifier,
                    members: members.sorted { $0.suggestedAction == .keep && $1.suggestedAction != .keep },
                    primaryReason: "四軸決策使用 Vision 相似度作為冗餘特徵，只推薦低效用、低風險者，刪除後會進入 Apple 最近刪除",
                    estimatedReclaimableBytes: reclaimable
                )
            )
        }

        return BuiltSuggestions(groups: visualGroups, candidates: visualCandidates)
    }

    private static func reclaimableBytes(in bucket: [AssetMetadata]) -> Int64 {
        guard bucket.count > 1 else { return 0 }
        return bucket.dropFirst().reduce(0) { $0 + $1.fileSizeEstimate }
    }

    private static func interactiveAnalysisAssets(from assets: [AssetMetadata]) -> [AssetMetadata] {
        guard assets.count > interactiveAnalysisAssetLimit else {
            return assets
        }

        var selected: [AssetMetadata] = []
        selected.reserveCapacity(interactiveAnalysisAssetLimit)
        var selectedIDs = Set<String>()
        selectedIDs.reserveCapacity(interactiveAnalysisAssetLimit)

        func appendUnique(_ asset: AssetMetadata) {
            guard selected.count < interactiveAnalysisAssetLimit else { return }
            guard selectedIDs.insert(asset.localIdentifier).inserted else { return }
            selected.append(asset)
        }

        let recentAssets = assets
            .sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
            .prefix(interactiveRecentAssetLimit)
        for asset in recentAssets {
            appendUnique(asset)
        }

        let opportunityAssets = assets
            .sorted { cleanupOpportunityRank($0) > cleanupOpportunityRank($1) }
            .prefix(interactiveOpportunityAssetLimit)
        for asset in opportunityAssets {
            appendUnique(asset)
        }

        return selected.sorted {
            ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast)
        }
    }

    private static func cleanupOpportunityRank(_ asset: AssetMetadata) -> Double {
        var score = log2(Double(max(1, asset.fileSizeEstimate)))
        if asset.mediaSubtypes.contains("photoScreenshot") { score += 8 }
        if asset.mediaType == "video" { score += min(12, asset.duration / 20) }
        if asset.mediaType == "video", asset.duration < 3 { score += 6 }
        if asset.burstIdentifier != nil { score += 5 }
        if asset.pixelWidth * asset.pixelHeight < 1_000_000 { score += 4 }
        if asset.isFavorite { score -= 24 }
        if asset.isEdited { score -= 14 }
        if asset.isSensitive { score -= 18 }
        return score
    }

    private static func displayReadyGroups(_ groups: [SimilarGroup]) -> [SimilarGroup] {
        Array(groups.prefix(displayedGroupLimit)).map { group in
            guard group.members.count > displayedGroupMemberLimit else { return group }
            return SimilarGroup(
                id: group.id,
                groupType: group.groupType,
                representativeAssetID: group.representativeAssetID,
                members: Array(group.members.prefix(displayedGroupMemberLimit)),
                primaryReason: "\(group.primaryReason)。為了避免大量相簿一次載入過多縮圖，先顯示前 \(displayedGroupMemberLimit) 項。",
                estimatedReclaimableBytes: group.estimatedReclaimableBytes,
                createdAt: group.createdAt
            )
        }
    }

    private static func isLockedFourAxisMember(_ member: SimilarGroupMember) -> Bool {
        member.suggestedAction == .ignore &&
        member.reasons.contains { $0.contains("通過四軸") } &&
        member.reasons.contains { $0.contains("未外部備份") }
    }

    private func fourAxisDeleteReasons(
        for asset: AssetMetadata,
        score: AssetInformationValueScore?,
        baseReasons: [String]
    ) -> [String] {
        guard let score else {
            return baseReasons + ["缺少四軸評分，不會進入刪除候選"]
        }
        var reasons = [
            score.fourAxisGateText,
            score.summaryText
        ]
        if score.passesFourAxisGate {
            reasons.append("這不是單純找重複，而是綜合新奇度、冗餘度、使用者效用與風險後才提出")
        } else {
            reasons.append("未同時滿足高冗餘/高異常、低效用、低風險，因此只作為訊號保留")
        }
        return reasons + baseReasons
    }

    private func backupGateReasons(
        status: BackupVerificationStatus,
        score: AssetInformationValueScore?
    ) -> [String] {
        var reasons: [String] = []
        if let score {
            reasons.append(score.fourAxisGateText)
        }
        if status.allowsDeletion {
            reasons.append("備份驗證已通過，才允許進入刪除候選")
        } else {
            reasons.append("未外部備份；刪除後會進入 Apple 照片的最近刪除")
        }
        return reasons
    }

    private func keepReasons(for asset: AssetMetadata) -> [String] {
        var reasons: [String] = []
        if asset.isFavorite { reasons.append("已加入收藏") }
        if asset.isEdited { reasons.append("已編輯") }
        reasons.append("解析度較高或品質分數較佳")
        return reasons
    }

    private func deleteReasons(for asset: AssetMetadata, keeper: AssetMetadata, groupSize: Int) -> [String] {
        var reasons = ["與同群 \(groupSize) 項中繼資料高度一致", "建議保留解析度、收藏或編輯狀態較佳的版本"]
        if asset.pixelWidth * asset.pixelHeight < keeper.pixelWidth * keeper.pixelHeight {
            reasons.append("解析度低於建議保留項")
        }
        return reasons
    }

    private func visualDeleteReasons(for asset: AssetMetadata, keeper: AssetMetadata, groupSize: Int) -> [String] {
        var reasons = ["與同群 \(groupSize) 張照片在 Vision feature print 上高度相似", "建議保留收藏、編輯狀態或解析度較佳的版本"]
        if asset.pixelWidth * asset.pixelHeight < keeper.pixelWidth * keeper.pixelHeight {
            reasons.append("解析度低於建議保留項")
        }
        return reasons
    }

    private func assetKeepRank(_ asset: AssetMetadata) -> Int64 {
        let favorite: Int64 = asset.isFavorite ? 1_000_000_000_000 : 0
        let edited: Int64 = asset.isEdited ? 100_000_000_000 : 0
        let resolution = Int64(asset.pixelWidth * asset.pixelHeight)
        return favorite + edited + resolution
    }

    private func exactGroupSizeMap(from buckets: [[AssetMetadata]]) -> [String: Int] {
        var sizes: [String: Int] = [:]
        for bucket in buckets {
            for asset in bucket {
                sizes[asset.localIdentifier] = bucket.count
            }
        }
        return sizes
    }

    private func informationReasons(
        for assetID: String,
        scores: [String: AssetInformationValueScore]
    ) -> [String] {
        guard let score = scores[assetID] else { return [] }
        return [score.summaryText, score.deleteScoreText] + score.reasons
    }
}
