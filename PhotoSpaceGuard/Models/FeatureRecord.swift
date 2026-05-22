import Foundation

/// Stored embedding or Vision feature-print blob for one asset.
public struct FeatureRecord: Codable, Hashable, Identifiable, Sendable {
    public var id: String { assetID }

    public let assetID: String
    public let featureData: Data
    public let modelVersion: String
    public let distanceCacheJSON: String?
    public let updatedAt: Date

    public init(
        assetID: String,
        featureData: Data,
        modelVersion: String,
        distanceCacheJSON: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.assetID = assetID
        self.featureData = featureData
        self.modelVersion = modelVersion
        self.distanceCacheJSON = distanceCacheJSON
        self.updatedAt = updatedAt
    }
}

