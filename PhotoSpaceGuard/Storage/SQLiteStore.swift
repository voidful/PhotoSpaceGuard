import Foundation
import SQLite3

public enum SQLiteStoreError: Error, LocalizedError {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
    case bindFailed(String)
    case missingDatabase

    public var errorDescription: String? {
        switch self {
        case .openFailed(let message): return "SQLite open failed: \(message)"
        case .prepareFailed(let message): return "SQLite prepare failed: \(message)"
        case .stepFailed(let message): return "SQLite step failed: \(message)"
        case .bindFailed(let message): return "SQLite bind failed: \(message)"
        case .missingDatabase: return "SQLite database is not open"
        }
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Minimal SQLite3 wrapper. This keeps the prototype self-contained.
public final class SQLiteStore: @unchecked Sendable {
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "PhotoSpaceGuard.SQLiteStore")
    public let url: URL

    public init(url: URL? = nil) throws {
        if let url {
            self.url = url
        } else {
            self.url = try FileExporter.appSupportDirectory().appendingPathComponent("PhotoSpaceGuard.sqlite")
        }
        try open()
        try migrate()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    private func open() throws {
        var handle: OpaquePointer?
        let result = sqlite3_open(url.path, &handle)
        guard result == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(handle)
            throw SQLiteStoreError.openFailed(message)
        }
        db = handle
        try configureForAppWorkload()
    }

    private func migrate() throws {
        for statement in Schema.statements {
            try execute(statement)
        }
    }

    private func configureForAppWorkload() throws {
        guard let db else { throw SQLiteStoreError.missingDatabase }
        // WAL keeps read-heavy UI paths from blocking metadata/feature writes during large scans.
        try executeRaw("PRAGMA journal_mode=WAL;", db: db)
        try executeRaw("PRAGMA synchronous=NORMAL;", db: db)
        try executeRaw("PRAGMA temp_store=MEMORY;", db: db)
        try executeRaw("PRAGMA busy_timeout=5000;", db: db)
        try executeRaw("PRAGMA foreign_keys=ON;", db: db)
    }

    private func executeRaw(_ sql: String, db: OpaquePointer) throws {
        var error: UnsafeMutablePointer<Int8>?
        if sqlite3_exec(db, sql, nil, nil, &error) != SQLITE_OK {
            let message = error.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
            sqlite3_free(error)
            throw SQLiteStoreError.stepFailed(message)
        }
    }

    public func execute(_ sql: String) throws {
        try queue.sync {
            guard let db else { throw SQLiteStoreError.missingDatabase }
            try executeRaw(sql, db: db)
        }
    }

    public func write(_ sql: String, bindings: (OpaquePointer?) throws -> Void = { _ in }) throws {
        try queue.sync {
            guard let db else { throw SQLiteStoreError.missingDatabase }
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                throw SQLiteStoreError.prepareFailed(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }
            try bindings(statement)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SQLiteStoreError.stepFailed(String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    public func writeBatch<Item>(
        _ items: [Item],
        sql: String,
        bindings: (OpaquePointer?, Item) throws -> Void
    ) throws {
        guard !items.isEmpty else { return }
        try queue.sync {
            guard let db else { throw SQLiteStoreError.missingDatabase }
            var statement: OpaquePointer?
            var didBegin = false
            do {
                try executeRaw("BEGIN IMMEDIATE TRANSACTION;", db: db)
                didBegin = true
                guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                    throw SQLiteStoreError.prepareFailed(String(cString: sqlite3_errmsg(db)))
                }
                defer { sqlite3_finalize(statement) }

                for item in items {
                    sqlite3_reset(statement)
                    sqlite3_clear_bindings(statement)
                    try bindings(statement, item)
                    guard sqlite3_step(statement) == SQLITE_DONE else {
                        throw SQLiteStoreError.stepFailed(String(cString: sqlite3_errmsg(db)))
                    }
                }
                try executeRaw("COMMIT;", db: db)
                didBegin = false
            } catch {
                if didBegin {
                    try? executeRaw("ROLLBACK;", db: db)
                }
                throw error
            }
        }
    }

    public func read<T>(_ sql: String, bindings: (OpaquePointer?) throws -> Void = { _ in }, row: (OpaquePointer?) throws -> T) throws -> [T] {
        try queue.sync {
            guard let db else { throw SQLiteStoreError.missingDatabase }
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                throw SQLiteStoreError.prepareFailed(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }
            try bindings(statement)
            var results: [T] = []
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_ROW {
                    results.append(try row(statement))
                } else if step == SQLITE_DONE {
                    return results
                } else {
                    throw SQLiteStoreError.stepFailed(String(cString: sqlite3_errmsg(db)))
                }
            }
        }
    }

    public static func bindText(_ statement: OpaquePointer?, _ index: Int32, _ value: String?) throws {
        if let value {
            guard sqlite3_bind_text(statement, index, value, -1, sqliteTransient) == SQLITE_OK else {
                throw SQLiteStoreError.bindFailed("text index \(index)")
            }
        } else {
            sqlite3_bind_null(statement, index)
        }
    }

    public static func bindInt64(_ statement: OpaquePointer?, _ index: Int32, _ value: Int64) throws {
        guard sqlite3_bind_int64(statement, index, value) == SQLITE_OK else {
            throw SQLiteStoreError.bindFailed("int64 index \(index)")
        }
    }

    public static func bindDouble(_ statement: OpaquePointer?, _ index: Int32, _ value: Double?) throws {
        if let value {
            guard sqlite3_bind_double(statement, index, value) == SQLITE_OK else {
                throw SQLiteStoreError.bindFailed("double index \(index)")
            }
        } else {
            sqlite3_bind_null(statement, index)
        }
    }

    public static func bindBlob(_ statement: OpaquePointer?, _ index: Int32, _ data: Data) throws {
        try data.withUnsafeBytes { buffer in
            guard sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(data.count), sqliteTransient) == SQLITE_OK else {
                throw SQLiteStoreError.bindFailed("blob index \(index)")
            }
        }
    }

    public static func text(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: pointer)
    }

    public static func double(_ statement: OpaquePointer?, _ index: Int32) -> Double {
        sqlite3_column_double(statement, index)
    }

    public static func int64(_ statement: OpaquePointer?, _ index: Int32) -> Int64 {
        sqlite3_column_int64(statement, index)
    }

    public static func blob(_ statement: OpaquePointer?, _ index: Int32) -> Data {
        guard let bytes = sqlite3_column_blob(statement, index) else { return Data() }
        let count = Int(sqlite3_column_bytes(statement, index))
        return Data(bytes: bytes, count: count)
    }
}
