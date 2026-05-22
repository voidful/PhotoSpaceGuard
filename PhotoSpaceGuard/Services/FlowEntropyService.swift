import Foundation

public protocol FlowEntropyScoring {
    func score(assets: [AssetMetadata], visualClusterTokens: [String: String]) -> [FlowEntropyScore]
}

public extension FlowEntropyScoring {
    func score(assets: [AssetMetadata]) -> [FlowEntropyScore] {
        score(assets: assets, visualClusterTokens: [:])
    }
}

/// Treats the photo library as a temporal token stream and computes sequence surprise.
/// This is an on-device n-gram baseline, not a cloud model.
public final class FlowEntropyService: FlowEntropyScoring {
    private let smoothing: Double
    private let highEntropyThreshold: Double

    public init(smoothing: Double = 0.5, highEntropyThreshold: Double = 3.2) {
        self.smoothing = smoothing
        self.highEntropyThreshold = highEntropyThreshold
    }

    public func score(assets: [AssetMetadata], visualClusterTokens: [String: String] = [:]) -> [FlowEntropyScore] {
        let sortedAssets = assets.sorted {
            ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast)
        }
        guard sortedAssets.count >= 8 else {
            return sortedAssets.enumerated().map { index, asset in
                FlowEntropyScore(
                    assetID: asset.localIdentifier,
                    sequenceIndex: index,
                    token: token(for: asset, visualClusterTokens: visualClusterTokens),
                    previousToken: index > 0 ? token(for: sortedAssets[index - 1], visualClusterTokens: visualClusterTokens) : nil,
                    nextToken: index + 1 < sortedAssets.count ? token(for: sortedAssets[index + 1], visualClusterTokens: visualClusterTokens) : nil,
                    entropyBits: 0,
                    deletionPrior: 0,
                    reasons: ["照片流太短，entropy 判斷信心不足"]
                )
            }
        }

        let tokens = sortedAssets.map { token(for: $0, visualClusterTokens: visualClusterTokens) }
        let vocabulary = Set(tokens)
        let unigramCounts = Dictionary(grouping: tokens, by: { $0 }).mapValues(\.count)
        var bigramCounts: [String: [String: Int]] = [:]
        var reverseBigramCounts: [String: [String: Int]] = [:]
        for index in 1..<tokens.count {
            bigramCounts[tokens[index - 1], default: [:]][tokens[index], default: 0] += 1
            reverseBigramCounts[tokens[index], default: [:]][tokens[index - 1], default: 0] += 1
        }

        return sortedAssets.enumerated().map { index, asset in
            let currentToken = tokens[index]
            let previousToken = index > 0 ? tokens[index - 1] : nil
            let nextToken = index + 1 < tokens.count ? tokens[index + 1] : nil
            let forwardProbability = conditionalProbability(
                currentToken: currentToken,
                previousToken: previousToken,
                vocabularySize: vocabulary.count,
                unigramCounts: unigramCounts,
                bigramCounts: bigramCounts,
                totalCount: tokens.count
            )
            let backwardProbability = conditionalProbability(
                currentToken: currentToken,
                previousToken: nextToken,
                vocabularySize: vocabulary.count,
                unigramCounts: unigramCounts,
                bigramCounts: reverseBigramCounts,
                totalCount: tokens.count
            )
            let forwardEntropy = -log2(max(forwardProbability, 0.000_001))
            let backwardEntropy = -log2(max(backwardProbability, 0.000_001))
            let entropy = max(forwardEntropy, backwardEntropy)
            let localOutlier = (forwardEntropy + backwardEntropy) / 2
            let prior = deletionPrior(asset: asset, entropy: entropy, localOutlierScore: localOutlier)
            return FlowEntropyScore(
                assetID: asset.localIdentifier,
                sequenceIndex: index,
                token: currentToken,
                previousToken: previousToken,
                nextToken: nextToken,
                entropyBits: entropy,
                forwardEntropyBits: forwardEntropy,
                backwardEntropyBits: backwardEntropy,
                localOutlierScore: localOutlier,
                deletionPrior: prior,
                reasons: reasons(asset: asset, entropy: entropy, localOutlierScore: localOutlier, prior: prior)
            )
        }
    }

    private func conditionalProbability(
        currentToken: String,
        previousToken: String?,
        vocabularySize: Int,
        unigramCounts: [String: Int],
        bigramCounts: [String: [String: Int]],
        totalCount: Int
    ) -> Double {
        guard let previousToken else {
            let count = Double(unigramCounts[currentToken] ?? 0)
            return (count + smoothing) / (Double(totalCount) + smoothing * Double(max(1, vocabularySize)))
        }
        let nextCounts = bigramCounts[previousToken] ?? [:]
        let nextTotal = nextCounts.values.reduce(0, +)
        let count = Double(nextCounts[currentToken] ?? 0)
        return (count + smoothing) / (Double(nextTotal) + smoothing * Double(max(1, vocabularySize)))
    }

    private func token(for asset: AssetMetadata, visualClusterTokens: [String: String]) -> String {
        let media = asset.mediaType
        let subtype = normalizedSubtype(asset)
        let duration = durationBucket(asset.duration)
        let resolution = resolutionBucket(width: asset.pixelWidth, height: asset.pixelHeight)
        let hour = hourBucket(asset.creationDate)
        let visual = visualClusterTokens[asset.localIdentifier] ?? "visual_unknown"
        return [media, subtype, duration, resolution, hour, visual].joined(separator: "|")
    }

    private func normalizedSubtype(_ asset: AssetMetadata) -> String {
        if asset.mediaSubtypes.contains("photoScreenshot") { return "screenshot" }
        if asset.isLivePhoto { return "live_photo" }
        if asset.burstIdentifier != nil { return "burst" }
        if asset.mediaSubtypes.contains("videoTimelapse") { return "timelapse" }
        if asset.mediaSubtypes.contains("videoHighFrameRate") { return "high_fps" }
        return "ordinary"
    }

    private func durationBucket(_ duration: TimeInterval) -> String {
        if duration <= 0 { return "still" }
        if duration < 5 { return "video_tiny" }
        if duration < 30 { return "video_short" }
        if duration < 180 { return "video_medium" }
        return "video_long"
    }

    private func resolutionBucket(width: Int, height: Int) -> String {
        let pixels = width * height
        if pixels >= 12_000_000 { return "res_high" }
        if pixels >= 3_000_000 { return "res_mid" }
        return "res_low"
    }

    private func hourBucket(_ date: Date?) -> String {
        guard let date else { return "hour_unknown" }
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<11: return "morning"
        case 11..<16: return "day"
        case 16..<21: return "evening"
        default: return "night"
        }
    }

    private func deletionPrior(asset: AssetMetadata, entropy: Double, localOutlierScore: Double) -> Double {
        guard entropy >= highEntropyThreshold, localOutlierScore >= highEntropyThreshold * 0.82 else { return 0 }
        guard asset.isFavorite == false, asset.isEdited == false, asset.isSensitive == false else {
            return 0.05
        }
        let disposableBoost: Double
        if asset.mediaSubtypes.contains("photoScreenshot") {
            disposableBoost = 0.35
        } else if asset.mediaType == "video", asset.duration < 5 {
            disposableBoost = 0.25
        } else {
            disposableBoost = 0.10
        }
        return min(0.95, 0.35 + disposableBoost + max(0, localOutlierScore - highEntropyThreshold) * 0.10)
    }

    private func reasons(asset: AssetMetadata, entropy: Double, localOutlierScore: Double, prior: Double) -> [String] {
        if entropy < highEntropyThreshold || localOutlierScore < highEntropyThreshold * 0.82 {
            return ["照片流 entropy 正常，暫不視為突兀內容"]
        }
        var lines = ["照片流 entropy 偏高：此項與前後照片/影片序列較不一致"]
        lines.append("雙向序列分數：最高 \(String(format: "%.2f", entropy)) bits，局部突兀 \(String(format: "%.2f", localOutlierScore))")
        if prior >= 0.65 {
            lines.append("突兀且低保護訊號，適合進入人工刪除審查")
        } else {
            lines.append("突兀不等於可刪，先標為人工查看")
        }
        if asset.isFavorite { lines.append("已收藏，因此降低刪除 prior") }
        if asset.isEdited { lines.append("已編輯，因此降低刪除 prior") }
        return lines
    }
}
