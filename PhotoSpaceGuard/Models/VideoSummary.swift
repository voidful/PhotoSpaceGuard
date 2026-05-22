import Foundation

/// Lightweight video summary built from keyframes and audio placeholders.
public struct VideoSummary: Codable, Hashable, Identifiable, Sendable {
    public var id: String { assetID }

    public let assetID: String
    public let duration: TimeInterval
    public let sampledKeyframeCount: Int
    public let representativeThumbnailData: Data?
    public let lowMotionScore: Double
    public let isLongLowMotion: Bool
    public let audioSummary: [String]
    public let reasons: [String]
    public let createdAt: Date

    public init(
        assetID: String,
        duration: TimeInterval,
        sampledKeyframeCount: Int,
        representativeThumbnailData: Data?,
        lowMotionScore: Double,
        isLongLowMotion: Bool,
        audioSummary: [String] = [],
        reasons: [String] = [],
        createdAt: Date = Date()
    ) {
        self.assetID = assetID
        self.duration = duration
        self.sampledKeyframeCount = sampledKeyframeCount
        self.representativeThumbnailData = representativeThumbnailData
        self.lowMotionScore = lowMotionScore
        self.isLongLowMotion = isLongLowMotion
        self.audioSummary = audioSummary
        self.reasons = reasons
        self.createdAt = createdAt
    }
}

