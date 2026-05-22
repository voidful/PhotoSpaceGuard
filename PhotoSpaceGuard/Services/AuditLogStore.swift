import Foundation

public protocol AuditLogStoring {
    func append(_ event: AuditEvent) throws
    func fetchAll() throws -> [AuditEvent]
    func fetch(batchID: UUID) throws -> [AuditEvent]
}

/// Service facade for high-risk operation audit logs.
public final class AuditLogStore: AuditLogStoring {
    private let repository: AuditLogRepositoryType

    public init(repository: AuditLogRepositoryType) {
        self.repository = repository
    }

    public func append(_ event: AuditEvent) throws {
        try repository.insert(event)
    }

    public func fetchAll() throws -> [AuditEvent] {
        try repository.all()
    }

    public func fetch(batchID: UUID) throws -> [AuditEvent] {
        try repository.events(batchID: batchID)
    }
}

