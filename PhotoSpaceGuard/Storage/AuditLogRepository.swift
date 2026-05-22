import Foundation

public protocol AuditLogRepositoryType {
    func insert(_ event: AuditEvent) throws
    func all() throws -> [AuditEvent]
    func events(batchID: UUID) throws -> [AuditEvent]
}

/// SQLite repository for structured audit events.
public final class SQLiteAuditLogRepository: AuditLogRepositoryType {
    private let store: SQLiteStore
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(store: SQLiteStore) {
        self.store = store
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    public func insert(_ event: AuditEvent) throws {
        let detail = try String(data: encoder.encode(event), encoding: .utf8) ?? "{}"
        try store.write(
            "INSERT INTO audit_events(id, batch_id, event_type, detail_json, created_at) VALUES(?,?,?,?,?);"
        ) { statement in
            try SQLiteStore.bindText(statement, 1, event.id.uuidString)
            try SQLiteStore.bindText(statement, 2, event.batchID.uuidString)
            try SQLiteStore.bindText(statement, 3, event.eventType.rawValue)
            try SQLiteStore.bindText(statement, 4, detail)
            try SQLiteStore.bindDouble(statement, 5, event.createdAt.timeIntervalSince1970)
        }
    }

    public func all() throws -> [AuditEvent] {
        try fetch(whereClause: nil, batchID: nil)
    }

    public func events(batchID: UUID) throws -> [AuditEvent] {
        try fetch(whereClause: "WHERE batch_id = ?", batchID: batchID)
    }

    private func fetch(whereClause: String?, batchID: UUID?) throws -> [AuditEvent] {
        let sql = "SELECT detail_json FROM audit_events \(whereClause ?? "") ORDER BY created_at DESC;"
        return try store.read(sql) { statement in
            if let batchID {
                try SQLiteStore.bindText(statement, 1, batchID.uuidString)
            }
        } row: { [decoder] statement in
            let json = SQLiteStore.text(statement, 0) ?? "{}"
            return try decoder.decode(AuditEvent.self, from: Data(json.utf8))
        }
    }
}

