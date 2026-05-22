import Foundation
import SQLite3

public protocol FeatureStoreType: Sendable {
    func upsertAssetMetadata(_ items: [AssetMetadata]) throws
    func fetchAssetMetadata(assetID: String) throws -> AssetMetadata?
    func upsertFeature(assetID: String, featureData: Data, modelVersion: String) throws
    func fetchFeature(assetID: String) throws -> FeatureRecord?
    func fetchAllFeatures() throws -> [FeatureRecord]
}

/// SQLite-backed storage for metadata and feature records.
public final class FeatureStore: FeatureStoreType, @unchecked Sendable {
    private let store: SQLiteStore

    public init(store: SQLiteStore) {
        self.store = store
    }

    public func upsertAssetMetadata(_ items: [AssetMetadata]) throws {
        guard !items.isEmpty else { return }
        let encoder = JSONEncoder()
        try store.writeBatch(
            items,
            sql:
            """
            INSERT INTO asset_metadata(local_id, media_type, subtype, creation_date, duration, pixel_width,
            pixel_height, file_size_estimate, is_favorite, is_live_photo, burst_id, local_state_json, updated_at)
            VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(local_id) DO UPDATE SET
            media_type=excluded.media_type, subtype=excluded.subtype, creation_date=excluded.creation_date,
            duration=excluded.duration, pixel_width=excluded.pixel_width, pixel_height=excluded.pixel_height,
            file_size_estimate=excluded.file_size_estimate, is_favorite=excluded.is_favorite,
            is_live_photo=excluded.is_live_photo, burst_id=excluded.burst_id,
            local_state_json=excluded.local_state_json, updated_at=excluded.updated_at;
            """
        ) { statement, item in
            let subtype = item.mediaSubtypes.joined(separator: ",")
            let stateJSON: String?
            if let localStateJSON = item.localStateJSON {
                stateJSON = localStateJSON
            } else {
                stateJSON = String(data: try encoder.encode(item.defaultRiskFlags), encoding: .utf8)
            }
            try SQLiteStore.bindText(statement, 1, item.localIdentifier)
            try SQLiteStore.bindText(statement, 2, item.mediaType)
            try SQLiteStore.bindText(statement, 3, subtype)
            try SQLiteStore.bindDouble(statement, 4, item.creationDate?.timeIntervalSince1970)
            try SQLiteStore.bindDouble(statement, 5, item.duration)
            try SQLiteStore.bindInt64(statement, 6, Int64(item.pixelWidth))
            try SQLiteStore.bindInt64(statement, 7, Int64(item.pixelHeight))
            try SQLiteStore.bindInt64(statement, 8, item.fileSizeEstimate)
            try SQLiteStore.bindInt64(statement, 9, item.isFavorite ? 1 : 0)
            try SQLiteStore.bindInt64(statement, 10, item.isLivePhoto ? 1 : 0)
            try SQLiteStore.bindText(statement, 11, item.burstIdentifier)
            try SQLiteStore.bindText(statement, 12, stateJSON)
            try SQLiteStore.bindDouble(statement, 13, item.updatedAt.timeIntervalSince1970)
        }
    }

    public func fetchAssetMetadata(assetID: String) throws -> AssetMetadata? {
        try store.read(
            """
            SELECT local_id, media_type, subtype, creation_date, duration, pixel_width, pixel_height,
                   file_size_estimate, is_favorite, is_live_photo, burst_id, local_state_json, updated_at
            FROM asset_metadata
            WHERE local_id = ?
            LIMIT 1;
            """
        ) { statement in
            try SQLiteStore.bindText(statement, 1, assetID)
        } row: { statement in
            let riskFlags = Self.decodeRiskFlags(from: SQLiteStore.text(statement, 11))
            let creationDate: Date?
            if sqlite3_column_type(statement, 3) == SQLITE_NULL {
                creationDate = nil
            } else {
                creationDate = Date(timeIntervalSince1970: SQLiteStore.double(statement, 3))
            }
            return AssetMetadata(
                localIdentifier: SQLiteStore.text(statement, 0) ?? assetID,
                creationDate: creationDate,
                mediaType: SQLiteStore.text(statement, 1) ?? "unknown",
                mediaSubtypes: Self.decodeSubtypes(SQLiteStore.text(statement, 2)),
                duration: SQLiteStore.double(statement, 4),
                pixelWidth: Int(SQLiteStore.int64(statement, 5)),
                pixelHeight: Int(SQLiteStore.int64(statement, 6)),
                isFavorite: SQLiteStore.int64(statement, 8) == 1 || riskFlags.contains(.favorite),
                isLivePhoto: SQLiteStore.int64(statement, 9) == 1 || riskFlags.contains(.livePhoto),
                burstIdentifier: SQLiteStore.text(statement, 10),
                fileSizeEstimate: SQLiteStore.int64(statement, 7),
                isEdited: riskFlags.contains(.edited),
                isSensitive: riskFlags.contains(.sensitive),
                isUniqueUserProtected: riskFlags.contains(.unique),
                localStateJSON: SQLiteStore.text(statement, 11),
                updatedAt: Date(timeIntervalSince1970: SQLiteStore.double(statement, 12))
            )
        }.first
    }

    public func upsertFeature(assetID: String, featureData: Data, modelVersion: String) throws {
        try store.write(
            """
            INSERT INTO feature_records(asset_id, feature_blob, model_version, distance_cache_json, updated_at)
            VALUES(?,?,?,?,?)
            ON CONFLICT(asset_id) DO UPDATE SET
            feature_blob=excluded.feature_blob, model_version=excluded.model_version,
            distance_cache_json=excluded.distance_cache_json, updated_at=excluded.updated_at;
            """
        ) { statement in
            try SQLiteStore.bindText(statement, 1, assetID)
            try SQLiteStore.bindBlob(statement, 2, featureData)
            try SQLiteStore.bindText(statement, 3, modelVersion)
            try SQLiteStore.bindText(statement, 4, nil)
            try SQLiteStore.bindDouble(statement, 5, Date().timeIntervalSince1970)
        }
    }

    public func fetchFeature(assetID: String) throws -> FeatureRecord? {
        try store.read(
            "SELECT asset_id, feature_blob, model_version, distance_cache_json, updated_at FROM feature_records WHERE asset_id = ? LIMIT 1;"
        ) { statement in
            try SQLiteStore.bindText(statement, 1, assetID)
        } row: { statement in
            FeatureRecord(
                assetID: SQLiteStore.text(statement, 0) ?? "",
                featureData: SQLiteStore.blob(statement, 1),
                modelVersion: SQLiteStore.text(statement, 2) ?? "unknown",
                distanceCacheJSON: SQLiteStore.text(statement, 3),
                updatedAt: Date(timeIntervalSince1970: SQLiteStore.double(statement, 4))
            )
        }.first
    }

    public func fetchAllFeatures() throws -> [FeatureRecord] {
        try store.read(
            "SELECT asset_id, feature_blob, model_version, distance_cache_json, updated_at FROM feature_records;"
        ) { statement in
            FeatureRecord(
                assetID: SQLiteStore.text(statement, 0) ?? "",
                featureData: SQLiteStore.blob(statement, 1),
                modelVersion: SQLiteStore.text(statement, 2) ?? "unknown",
                distanceCacheJSON: SQLiteStore.text(statement, 3),
                updatedAt: Date(timeIntervalSince1970: SQLiteStore.double(statement, 4))
            )
        }
    }

    private static func decodeSubtypes(_ value: String?) -> [String] {
        guard let value, !value.isEmpty else { return [] }
        return value.split(separator: ",").map(String.init)
    }

    private static func decodeRiskFlags(from value: String?) -> [DeletionRiskFlag] {
        guard let value,
              let data = value.data(using: .utf8),
              let flags = try? JSONDecoder().decode([DeletionRiskFlag].self, from: data)
        else { return [] }
        return flags
    }
}
