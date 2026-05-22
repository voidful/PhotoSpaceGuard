import Foundation

/// One member inside a duplicate or similar-content group.
public struct SimilarGroupMember: Codable, Hashable, Identifiable, Sendable {
    public var id: String { assetID }

    public let assetID: String
    public let distanceToRepresentative: Float
    public let suggestedAction: SuggestedAssetAction
    public let reasons: [String]
    public let estimatedBytes: Int64

    public init(
        assetID: String,
        distanceToRepresentative: Float,
        suggestedAction: SuggestedAssetAction,
        reasons: [String],
        estimatedBytes: Int64 = 0
    ) {
        self.assetID = assetID
        self.distanceToRepresentative = distanceToRepresentative
        self.suggestedAction = suggestedAction
        self.reasons = reasons
        self.estimatedBytes = estimatedBytes
    }
}

public enum SuggestedAssetAction: String, Codable, Sendable {
    case keep
    case reviewForDeletion
    case ignore
}

/// Similarity or exact-duplicate group with explainable recommendations.
public struct SimilarGroup: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let groupType: SimilarGroupType
    public let representativeAssetID: String
    public let members: [SimilarGroupMember]
    public let primaryReason: String
    public let estimatedReclaimableBytes: Int64
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        groupType: SimilarGroupType,
        representativeAssetID: String,
        members: [SimilarGroupMember],
        primaryReason: String,
        estimatedReclaimableBytes: Int64 = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.groupType = groupType
        self.representativeAssetID = representativeAssetID
        self.members = members
        self.primaryReason = primaryReason
        self.estimatedReclaimableBytes = estimatedReclaimableBytes
        self.createdAt = createdAt
    }

    public var suggestedDeleteCount: Int {
        members.filter { $0.suggestedAction == .reviewForDeletion }.count
    }
}

public enum SimilarGroupType: String, Codable, Sendable {
    case exactDuplicate
    case visuallySimilar
    case videoSimilar
    case flowOutlier
}

