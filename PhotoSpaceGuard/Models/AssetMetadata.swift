import Foundation

/// Lightweight, metadata-first representation of a PhotoKit asset.
/// The scanner intentionally reads these fields before touching image bytes.
public struct AssetMetadata: Codable, Hashable, Identifiable, Sendable {
    public var id: String { localIdentifier }

    public let localIdentifier: String
    public let creationDate: Date?
    public let mediaType: String
    public let mediaSubtypes: [String]
    public let duration: TimeInterval
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isFavorite: Bool
    public let isLivePhoto: Bool
    public let burstIdentifier: String?
    public let fileSizeEstimate: Int64
    public let isEdited: Bool
    public let isSensitive: Bool
    public let isUniqueUserProtected: Bool
    public let localStateJSON: String?
    public let updatedAt: Date

    public init(
        localIdentifier: String,
        creationDate: Date?,
        mediaType: String,
        mediaSubtypes: [String] = [],
        duration: TimeInterval = 0,
        pixelWidth: Int = 0,
        pixelHeight: Int = 0,
        isFavorite: Bool = false,
        isLivePhoto: Bool = false,
        burstIdentifier: String? = nil,
        fileSizeEstimate: Int64 = 0,
        isEdited: Bool = false,
        isSensitive: Bool = false,
        isUniqueUserProtected: Bool = false,
        localStateJSON: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.localIdentifier = localIdentifier
        self.creationDate = creationDate
        self.mediaType = mediaType
        self.mediaSubtypes = mediaSubtypes
        self.duration = duration
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isFavorite = isFavorite
        self.isLivePhoto = isLivePhoto
        self.burstIdentifier = burstIdentifier
        self.fileSizeEstimate = fileSizeEstimate
        self.isEdited = isEdited
        self.isSensitive = isSensitive
        self.isUniqueUserProtected = isUniqueUserProtected
        self.localStateJSON = localStateJSON
        self.updatedAt = updatedAt
    }

    /// Risk flags that should block default batch deletion unless selected item-by-item.
    public var defaultRiskFlags: [DeletionRiskFlag] {
        var flags: [DeletionRiskFlag] = []
        if isSensitive { flags.append(.sensitive) }
        if isFavorite { flags.append(.favorite) }
        if isEdited { flags.append(.edited) }
        if isUniqueUserProtected { flags.append(.unique) }
        if isLivePhoto { flags.append(.livePhoto) }
        if burstIdentifier != nil { flags.append(.burst) }
        return flags
    }
}

