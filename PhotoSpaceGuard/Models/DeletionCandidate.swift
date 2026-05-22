import Foundation

/// Flags that make deletion riskier and require per-item explicit selection.
public enum DeletionRiskFlag: String, Codable, CaseIterable, Sendable {
    case sensitive
    case favorite
    case edited
    case unique
    case livePhoto
    case burst
    case missingBackup
    case largeFile

    public var displayText: String {
        switch self {
        case .sensitive: return "可能含敏感內容"
        case .favorite: return "已加入收藏"
        case .edited: return "可能已編輯"
        case .unique: return "可能是唯一內容"
        case .livePhoto: return "Live Photo"
        case .burst: return "連拍照片"
        case .missingBackup: return "未外部備份"
        case .largeFile: return "大型檔案"
        }
    }
}

/// Candidate shown in the foreground review flow before any deletion.
public struct DeletionCandidate: Codable, Hashable, Identifiable, Sendable {
    public var id: String { asset.localIdentifier }

    public let asset: AssetMetadata
    public let reasons: [String]
    public let backupStatus: BackupVerificationStatus
    public let informationValue: AssetInformationValueScore?
    public let estimatedBytes: Int64
    public var riskFlags: [DeletionRiskFlag]
    public var userExplicitlyIncluded: Bool

    public init(
        asset: AssetMetadata,
        reasons: [String],
        backupStatus: BackupVerificationStatus,
        informationValue: AssetInformationValueScore? = nil,
        estimatedBytes: Int64? = nil,
        riskFlags: [DeletionRiskFlag]? = nil,
        userExplicitlyIncluded: Bool = false
    ) {
        self.asset = asset
        self.reasons = reasons
        self.backupStatus = backupStatus
        self.informationValue = informationValue
        self.estimatedBytes = estimatedBytes ?? asset.fileSizeEstimate
        var mergedFlags = riskFlags ?? asset.defaultRiskFlags
        if !backupStatus.allowsDeletion && !mergedFlags.contains(.missingBackup) {
            mergedFlags.append(.missingBackup)
        }
        if (estimatedBytes ?? asset.fileSizeEstimate) > 500 * 1024 * 1024,
           !mergedFlags.contains(.largeFile) {
            mergedFlags.append(.largeFile)
        }
        self.riskFlags = mergedFlags
        self.userExplicitlyIncluded = userExplicitlyIncluded
    }

    public func withBackupStatus(_ status: BackupVerificationStatus) -> DeletionCandidate {
        DeletionCandidate(
            asset: asset,
            reasons: reasons,
            backupStatus: status,
            informationValue: informationValue,
            estimatedBytes: estimatedBytes,
            riskFlags: riskFlags.filter { $0 != .missingBackup },
            userExplicitlyIncluded: userExplicitlyIncluded
        )
    }
}
