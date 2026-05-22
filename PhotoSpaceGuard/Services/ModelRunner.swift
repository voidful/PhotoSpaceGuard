import CoreML
import Foundation

/// Local scoring output for anomaly / density / utility ranking.
public struct AssetScore: Codable, Hashable, Sendable {
    public let novelty: Double
    public let redundancy: Double
    public let utility: Double
    public let risk: Double
    public let finalDeleteCandidateScore: Double

    public init(novelty: Double, redundancy: Double, utility: Double, risk: Double, finalDeleteCandidateScore: Double) {
        self.novelty = novelty
        self.redundancy = redundancy
        self.utility = utility
        self.risk = risk
        self.finalDeleteCandidateScore = finalDeleteCandidateScore
    }
}

public protocol ModelRunning {
    func score(asset: AssetMetadata, feature: FeatureRecord?, context: [AssetMetadata]) async throws -> AssetScore
}

/// Always-available fallback scorer. This keeps the MVP buildable without a real .mlmodel.
public final class HeuristicScorer: ModelRunning {
    public init() {}

    public func score(asset: AssetMetadata, feature: FeatureRecord?, context: [AssetMetadata]) async throws -> AssetScore {
        let sameDayCount = context.filter { other in
            guard let lhs = asset.creationDate, let rhs = other.creationDate else { return false }
            return Calendar.current.isDate(lhs, inSameDayAs: rhs)
        }.count
        let redundancy = min(1.0, Double(sameDayCount) / 30.0)
        let resolution = Double(asset.pixelWidth * asset.pixelHeight)
        let utility = min(1.0, resolution / 12_000_000.0) + (asset.isFavorite ? 0.35 : 0)
        let risk = Double(asset.defaultRiskFlags.count) / 6.0
        let novelty = max(0.0, 1.0 - redundancy)
        let deleteScore = max(0.0, redundancy - utility - risk)
        return AssetScore(
            novelty: novelty,
            redundancy: redundancy,
            utility: min(1.0, utility),
            risk: min(1.0, risk),
            finalDeleteCandidateScore: min(1.0, deleteScore)
        )
    }
}

/// Core ML scorer placeholder.
/// 真實 anomaly / density model 權重：未指定。
/// 建議未來使用 float16 或 8-bit quantization，並在裝置上執行。
public final class CoreMLScorer: ModelRunning {
    private let fallback = HeuristicScorer()
    private let model: MLModel?

    public init(modelURL: URL? = Bundle.main.url(forResource: "OnDeviceAnomalyScorer", withExtension: "mlmodelc")) {
        if let modelURL {
            self.model = try? MLModel(contentsOf: modelURL)
        } else {
            self.model = nil
        }
    }

    public func score(asset: AssetMetadata, feature: FeatureRecord?, context: [AssetMetadata]) async throws -> AssetScore {
        guard model != nil else {
            return try await fallback.score(asset: asset, feature: feature, context: context)
        }
        // 未指定: model input/output schema is intentionally not implemented in MVP.
        // Replace this block after adding a real .mlmodel and typed generated interface.
        return try await fallback.score(asset: asset, feature: feature, context: context)
    }
}

