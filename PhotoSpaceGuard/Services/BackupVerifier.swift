import Foundation

public protocol BackupStatusProvider {
    var providerName: String { get }
    func verificationStatus(for asset: AssetMetadata) async -> BackupVerificationStatus
}

public protocol BackupVerifying {
    func combinedStatus(for asset: AssetMetadata) async -> BackupVerificationStatus
}

/// Deterministic provider for UI demos and tests.
public final class MockBackupProvider: BackupStatusProvider {
    public let providerName = "MockBackupProvider"
    private let statuses: [String: BackupVerificationStatus]
    private let defaultStatus: BackupVerificationStatus

    public init(statuses: [String: BackupVerificationStatus] = [:], defaultStatus: BackupVerificationStatus = .mockVerified) {
        self.statuses = statuses
        self.defaultStatus = defaultStatus
    }

    public func verificationStatus(for asset: AssetMetadata) async -> BackupVerificationStatus {
        statuses[asset.localIdentifier] ?? defaultStatus
    }
}

/// CloudKit metadata-only interface placeholder.
/// 未指定: iCloud Photos per-asset backup verification API is not implemented.
public final class CloudKitMetadataBackupProvider: BackupStatusProvider {
    public let providerName = "CloudKitMetadataBackupProvider"
    public init() {}

    public func verificationStatus(for asset: AssetMetadata) async -> BackupVerificationStatus {
        // 未指定: This provider may sync app-internal UUID, feature timestamp, backup status,
        // and audit metadata only. It must not sync original photos by default.
        return .unknown
    }
}

/// External backup interface placeholder.
/// 未指定: OneDrive / NAS / WebDAV / SMB API keys, auth flows, and per-asset verification.
public final class ExternalBackupProvider: BackupStatusProvider {
    public let providerName: String

    public init(providerName: String = "ExternalBackupProvider") {
        self.providerName = providerName
    }

    public func verificationStatus(for asset: AssetMetadata) async -> BackupVerificationStatus {
        .unknown
    }
}

/// Combines multiple providers. External backup is an optional signal in the simplified UI.
public final class BackupVerifier: BackupVerifying {
    private let providers: [BackupStatusProvider]

    public init(providers: [BackupStatusProvider]) {
        self.providers = providers
    }

    public func combinedStatus(for asset: AssetMetadata) async -> BackupVerificationStatus {
        var sawMock = false
        var sawNotVerified = false
        for provider in providers {
            let status = await provider.verificationStatus(for: asset)
            switch status {
            case .verified:
                return .verified
            case .mockVerified:
                sawMock = true
            case .notVerified:
                sawNotVerified = true
            case .unknown:
                continue
            }
        }
        if sawMock { return .mockVerified }
        if sawNotVerified { return .notVerified }
        return .unknown
    }
}
