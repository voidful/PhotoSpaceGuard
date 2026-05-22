import Foundation

/// Four-axis score for deletion suggestions. Entropy is only one input, not a delete permission.
public struct AssetInformationValueScore: Codable, Hashable, Identifiable, Sendable {
    public var id: String { assetID }

    public let assetID: String
    public let novelty: Double
    public let redundancy: Double
    public let utility: Double
    public let risk: Double
    public let deleteCandidateScore: Double
    public let confidence: Double
    public let reasons: [String]

    public init(
        assetID: String,
        novelty: Double,
        redundancy: Double,
        utility: Double,
        risk: Double,
        deleteCandidateScore: Double,
        confidence: Double,
        reasons: [String]
    ) {
        self.assetID = assetID
        self.novelty = Self.clamp(novelty)
        self.redundancy = Self.clamp(redundancy)
        self.utility = Self.clamp(utility)
        self.risk = Self.clamp(risk)
        self.deleteCandidateScore = Self.clamp(deleteCandidateScore)
        self.confidence = Self.clamp(confidence)
        self.reasons = reasons
    }

    public var summaryText: String {
        "四軸評估：新奇 \(percent(novelty))、冗餘 \(percent(redundancy))、效用 \(percent(utility))、風險 \(percent(risk))"
    }

    public var deleteScoreText: String {
        "刪除候選分數 \(percent(deleteCandidateScore))，信心 \(percent(confidence))"
    }

    /// The product differentiator gate: entropy/redundancy are only signals.
    /// An item can become a deletion candidate only when it has a strong disposal signal,
    /// low user utility, and low mistaken-delete risk. Backup verification is checked
    /// separately by the caller and again by DeleteGuardService.
    public var passesFourAxisGate: Bool {
        hasDeletionSignal &&
        utility <= 0.46 &&
        risk <= 0.38 &&
        deleteCandidateScore >= 0.28 &&
        confidence >= 0.40
    }

    public var fourAxisGateText: String {
        if passesFourAxisGate {
            return "通過四軸：冗餘或異常高、效用低、風險低"
        }
        return "未通過四軸：不應進入刪除候選"
    }

    private var hasDeletionSignal: Bool {
        redundancy >= 0.62 || novelty >= 0.72
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private static func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}
