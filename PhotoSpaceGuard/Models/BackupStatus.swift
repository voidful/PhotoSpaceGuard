import Foundation

/// Combined or provider-specific backup verification result.
public enum BackupVerificationStatus: String, Codable, Sendable {
    case verified
    case notVerified
    case unknown
    case mockVerified

    public var allowsDeletion: Bool {
        self == .verified || self == .mockVerified
    }

    public var displayText: String {
        switch self {
        case .verified: return "已完成備份驗證"
        case .mockVerified: return "Mock 備份已驗證"
        case .notVerified: return "尚未完成備份驗證"
        case .unknown: return "備份狀態未知"
        }
    }
}

/// A single provider's status response.
public struct BackupStatus: Codable, Hashable, Sendable {
    public let providerName: String
    public let status: BackupVerificationStatus
    public let checkedAt: Date
    public let detail: String?

    public init(
        providerName: String,
        status: BackupVerificationStatus,
        checkedAt: Date = Date(),
        detail: String? = nil
    ) {
        self.providerName = providerName
        self.status = status
        self.checkedAt = checkedAt
        self.detail = detail
    }
}
