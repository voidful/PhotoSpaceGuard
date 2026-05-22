import Foundation

/// SQLite schema and migration version for the local-first index.
public enum Schema {
    public static let currentVersion = 2

    public static let statements: [String] = [
        """
        CREATE TABLE IF NOT EXISTS schema_migrations(
            version INTEGER PRIMARY KEY,
            applied_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS asset_metadata(
            local_id TEXT PRIMARY KEY,
            media_type TEXT NOT NULL,
            subtype TEXT NOT NULL,
            creation_date REAL,
            duration REAL NOT NULL,
            pixel_width INT NOT NULL,
            pixel_height INT NOT NULL,
            file_size_estimate INT NOT NULL,
            is_favorite INT NOT NULL,
            is_live_photo INT NOT NULL,
            burst_id TEXT,
            local_state_json TEXT,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS feature_records(
            asset_id TEXT PRIMARY KEY,
            feature_blob BLOB NOT NULL,
            model_version TEXT NOT NULL,
            distance_cache_json TEXT,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS similar_groups(
            id TEXT PRIMARY KEY,
            group_type TEXT NOT NULL,
            representative_asset_id TEXT NOT NULL,
            members_json TEXT NOT NULL,
            primary_reason TEXT NOT NULL,
            estimated_reclaimable_bytes INT NOT NULL,
            created_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS deletion_candidates(
            asset_id TEXT PRIMARY KEY,
            batch_id TEXT,
            reasons_json TEXT NOT NULL,
            backup_status TEXT NOT NULL,
            risk_flags_json TEXT NOT NULL,
            estimated_bytes INT NOT NULL,
            user_explicitly_included INT NOT NULL,
            created_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS audit_events(
            id TEXT PRIMARY KEY,
            batch_id TEXT NOT NULL,
            event_type TEXT NOT NULL,
            detail_json TEXT NOT NULL,
            created_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS flow_entropy_scores(
            asset_id TEXT PRIMARY KEY,
            sequence_index INT NOT NULL,
            token TEXT NOT NULL,
            previous_token TEXT,
            entropy_bits REAL NOT NULL,
            deletion_prior REAL NOT NULL,
            reasons_json TEXT NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS information_value_scores(
            asset_id TEXT PRIMARY KEY,
            novelty REAL NOT NULL,
            redundancy REAL NOT NULL,
            utility REAL NOT NULL,
            risk REAL NOT NULL,
            delete_candidate_score REAL NOT NULL,
            confidence REAL NOT NULL,
            reasons_json TEXT NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        INSERT OR IGNORE INTO schema_migrations(version, applied_at)
        VALUES(2, strftime('%s','now'));
        """
    ]
}
