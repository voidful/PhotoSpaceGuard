import Foundation

/// Local-first settings. No original photo upload is enabled by default.
public struct UserSettings: Codable, Hashable, Sendable {
    public var enableCloudKitMetadataSync: Bool
    public var enableExternalBackupVerification: Bool

    public init(
        enableCloudKitMetadataSync: Bool = false,
        enableExternalBackupVerification: Bool = false
    ) {
        self.enableCloudKitMetadataSync = enableCloudKitMetadataSync
        self.enableExternalBackupVerification = enableExternalBackupVerification
    }
}
