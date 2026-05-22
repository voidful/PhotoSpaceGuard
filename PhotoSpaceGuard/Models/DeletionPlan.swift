import Foundation

/// Dry-run or executable deletion plan. Executable plans must pass DeleteGuardService.
public struct DeletionPlan: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var dryRun: Bool
    public var candidateIDs: [String]
    public var estimatedReclaimableBytes: Int64
    public var firstConfirmed: Bool
    public var secondConfirmed: Bool
    public var systemRecentlyDeletedNoticeShown: Bool
    public var auditLogWritten: Bool
    public var requestedFromForeground: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        dryRun: Bool = true,
        candidateIDs: [String],
        estimatedReclaimableBytes: Int64,
        firstConfirmed: Bool = false,
        secondConfirmed: Bool = false,
        systemRecentlyDeletedNoticeShown: Bool = false,
        auditLogWritten: Bool = false,
        requestedFromForeground: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.dryRun = dryRun
        self.candidateIDs = candidateIDs
        self.estimatedReclaimableBytes = estimatedReclaimableBytes
        self.firstConfirmed = firstConfirmed
        self.secondConfirmed = secondConfirmed
        self.systemRecentlyDeletedNoticeShown = systemRecentlyDeletedNoticeShown
        self.auditLogWritten = auditLogWritten
        self.requestedFromForeground = requestedFromForeground
        self.createdAt = createdAt
    }
}
