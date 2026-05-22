import Foundation

public enum AuditEventType: String, Codable, Sendable {
    case dryRunCreated
    case firstConfirmed
    case secondConfirmed
    case preparedForSystemDeletion
    case deleted
    case failed
}

/// Structured high-risk operation log used for review.
public struct AuditEvent: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let batchID: UUID
    public let eventType: AuditEventType
    public let candidateIDs: [String]
    public let reasonStrings: [String]
    public let backupStatuses: [String: BackupVerificationStatus]
    public let userConfirmState: String
    public let estimatedBytes: Int64
    public let result: String
    public let detailJSON: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        batchID: UUID,
        eventType: AuditEventType,
        candidateIDs: [String],
        reasonStrings: [String],
        backupStatuses: [String: BackupVerificationStatus],
        userConfirmState: String,
        estimatedBytes: Int64,
        result: String,
        detailJSON: String = "{}",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.batchID = batchID
        self.eventType = eventType
        self.candidateIDs = candidateIDs
        self.reasonStrings = reasonStrings
        self.backupStatuses = backupStatuses
        self.userConfirmState = userConfirmState
        self.estimatedBytes = estimatedBytes
        self.result = result
        self.detailJSON = detailJSON
        self.createdAt = createdAt
    }
}
