import Foundation

public struct InformationValueContext: Sendable {
    public let entropyByAssetID: [String: FlowEntropyScore]
    public let exactDuplicateGroupSizes: [String: Int]
    public let visualSimilarGroupSizes: [String: Int]

    public init(
        entropyByAssetID: [String: FlowEntropyScore] = [:],
        exactDuplicateGroupSizes: [String: Int] = [:],
        visualSimilarGroupSizes: [String: Int] = [:]
    ) {
        self.entropyByAssetID = entropyByAssetID
        self.exactDuplicateGroupSizes = exactDuplicateGroupSizes
        self.visualSimilarGroupSizes = visualSimilarGroupSizes
    }
}

public protocol InformationValueScoring {
    func score(assets: [AssetMetadata], context: InformationValueContext) -> [String: AssetInformationValueScore]
}

/// On-device information value scorer.
/// It implements the report's four-axis decision layer: novelty, redundancy, utility, risk.
public final class InformationValueScorer: InformationValueScoring {
    public init() {}

    public func score(assets: [AssetMetadata], context: InformationValueContext) -> [String: AssetInformationValueScore] {
        let eventSizes = eventSizeByAssetID(assets)
        let sameDayCounts = sameDayCountByAssetID(assets)
        return Dictionary(uniqueKeysWithValues: assets.map { asset in
            let score = score(
                asset: asset,
                context: context,
                eventSize: eventSizes[asset.localIdentifier] ?? 1,
                sameDayCount: sameDayCounts[asset.localIdentifier] ?? 1
            )
            return (asset.localIdentifier, score)
        })
    }

    private func score(
        asset: AssetMetadata,
        context: InformationValueContext,
        eventSize: Int,
        sameDayCount: Int
    ) -> AssetInformationValueScore {
        let entropy = context.entropyByAssetID[asset.localIdentifier]
        let exactSize = context.exactDuplicateGroupSizes[asset.localIdentifier] ?? 1
        let visualSize = context.visualSimilarGroupSizes[asset.localIdentifier] ?? 1

        let novelty = noveltyScore(asset: asset, entropy: entropy, eventSize: eventSize)
        let redundancy = redundancyScore(
            asset: asset,
            exactGroupSize: exactSize,
            visualGroupSize: visualSize,
            eventSize: eventSize,
            sameDayCount: sameDayCount
        )
        let utility = utilityScore(asset: asset, novelty: novelty, redundancy: redundancy)
        let risk = riskScore(asset: asset, novelty: novelty, redundancy: redundancy)
        let garbageEvidence = lowInformationEvidence(asset: asset, novelty: novelty, redundancy: redundancy)
        let candidateEvidence = max(redundancy, novelty * garbageEvidence)
        let deleteScore = candidateEvidence * (1 - utility * 0.72) * (1 - risk * 0.86)
        let confidence = confidenceScore(exactSize: exactSize, visualSize: visualSize, entropy: entropy, redundancy: redundancy)
        let reasons = reasons(
            asset: asset,
            novelty: novelty,
            redundancy: redundancy,
            utility: utility,
            risk: risk,
            exactGroupSize: exactSize,
            visualGroupSize: visualSize,
            eventSize: eventSize,
            entropy: entropy
        )

        return AssetInformationValueScore(
            assetID: asset.localIdentifier,
            novelty: novelty,
            redundancy: redundancy,
            utility: utility,
            risk: risk,
            deleteCandidateScore: deleteScore,
            confidence: confidence,
            reasons: reasons
        )
    }

    private func noveltyScore(asset: AssetMetadata, entropy: FlowEntropyScore?, eventSize: Int) -> Double {
        let entropyNovelty = min(1, (entropy?.localOutlierScore ?? entropy?.entropyBits ?? 0) / 6.0)
        let eventRarity = eventSize <= 2 ? 0.18 : 0
        let subtypeNovelty: Double
        if asset.mediaSubtypes.contains("photoScreenshot") {
            subtypeNovelty = 0.12
        } else if asset.mediaType == "video", asset.duration > 180 {
            subtypeNovelty = 0.10
        } else {
            subtypeNovelty = 0
        }
        return min(1, entropyNovelty + eventRarity + subtypeNovelty)
    }

    private func redundancyScore(
        asset: AssetMetadata,
        exactGroupSize: Int,
        visualGroupSize: Int,
        eventSize: Int,
        sameDayCount: Int
    ) -> Double {
        var score = 0.0
        if exactGroupSize > 1 {
            score = max(score, min(1, 0.82 + Double(exactGroupSize - 2) * 0.04))
        }
        if visualGroupSize > 1 {
            score = max(score, min(0.88, 0.58 + Double(visualGroupSize - 2) * 0.07))
        }
        if asset.burstIdentifier != nil {
            score = max(score, 0.72)
        }
        let eventDensity = min(0.30, Double(max(0, eventSize - 8)) / 70.0)
        let dayDensity = min(0.20, Double(max(0, sameDayCount - 20)) / 120.0)
        return min(1, score + eventDensity + dayDensity)
    }

    private func utilityScore(asset: AssetMetadata, novelty: Double, redundancy: Double) -> Double {
        var score = 0.20
        let pixels = Double(asset.pixelWidth * asset.pixelHeight)
        score += min(0.22, pixels / 60_000_000)
        if asset.isFavorite { score += 0.42 }
        if asset.isEdited { score += 0.28 }
        if asset.isLivePhoto { score += 0.08 }
        if asset.mediaType == "video", asset.duration >= 5, asset.duration <= 180 { score += 0.08 }
        if novelty > 0.65, redundancy < 0.35 { score += 0.18 }
        if asset.mediaSubtypes.contains("photoScreenshot"), !asset.isFavorite, !asset.isEdited { score -= 0.14 }
        if asset.mediaType == "video", asset.duration < 3 { score -= 0.10 }
        return min(1, max(0, score))
    }

    private func riskScore(asset: AssetMetadata, novelty: Double, redundancy: Double) -> Double {
        var score = 0.08
        if asset.isSensitive { score += 0.46 }
        if asset.isFavorite { score += 0.34 }
        if asset.isEdited { score += 0.24 }
        if asset.isUniqueUserProtected { score += 0.38 }
        if novelty > 0.70, redundancy < 0.35 { score += 0.28 }
        if asset.isLivePhoto { score += 0.08 }
        if asset.fileSizeEstimate > 500 * 1024 * 1024 { score += 0.05 }
        return min(1, score)
    }

    private func lowInformationEvidence(asset: AssetMetadata, novelty: Double, redundancy: Double) -> Double {
        if redundancy >= 0.65 { return 1.0 }
        var evidence = 0.25
        if asset.mediaSubtypes.contains("photoScreenshot"), !asset.isFavorite, !asset.isEdited {
            evidence += 0.35
        }
        if asset.mediaType == "video", asset.duration < 3 {
            evidence += 0.28
        }
        let pixels = asset.pixelWidth * asset.pixelHeight
        if pixels > 0, pixels < 1_000_000 {
            evidence += 0.18
        }
        if novelty > 0.75, asset.isFavorite || asset.isEdited || asset.isSensitive {
            evidence -= 0.30
        }
        return min(1, max(0, evidence))
    }

    private func confidenceScore(exactSize: Int, visualSize: Int, entropy: FlowEntropyScore?, redundancy: Double) -> Double {
        var score = 0.36 + redundancy * 0.30
        if exactSize > 1 { score += 0.22 }
        if visualSize > 1 { score += 0.14 }
        if let entropy, entropy.localOutlierScore > 3.2 { score += 0.08 }
        return min(0.95, score)
    }

    private func reasons(
        asset: AssetMetadata,
        novelty: Double,
        redundancy: Double,
        utility: Double,
        risk: Double,
        exactGroupSize: Int,
        visualGroupSize: Int,
        eventSize: Int,
        entropy: FlowEntropyScore?
    ) -> [String] {
        var lines: [String] = []
        if exactGroupSize > 1 {
            lines.append("精確重複群組 \(exactGroupSize) 項，冗餘訊號強")
        } else if visualGroupSize > 1 {
            lines.append("視覺相似群組 \(visualGroupSize) 項，建議在同群內比較保留")
        } else if let entropy, entropy.localOutlierScore > 3.2 {
            lines.append("照片流 entropy 偏高，但需搭配低效用與低風險才會進入候選")
        }
        if eventSize >= 12 {
            lines.append("同一事件內共有 \(eventSize) 項，採事件內相對評分降低旅行/節慶誤判")
        }
        if utility >= 0.65 {
            lines.append("使用者效用偏高，刪除排序會被壓低")
        }
        if risk >= 0.55 {
            lines.append("誤刪風險偏高，需要逐項人工確認")
        }
        if asset.isFavorite { lines.append("已收藏，提高效用與風險，預設不適合批次刪除") }
        if asset.isEdited { lines.append("已編輯，提高效用與風險") }
        if asset.isSensitive { lines.append("可能敏感內容，提高風險") }
        if novelty > 0.70, redundancy < 0.35 {
            lines.append("高突兀但低冗餘，可能是稀有重要內容，預設保守處理")
        }
        return lines
    }

    private func eventSizeByAssetID(_ assets: [AssetMetadata]) -> [String: Int] {
        let sorted = assets.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        var eventIDs: [String: Int] = [:]
        var currentEvent = 0
        var previousDate: Date?
        for asset in sorted {
            if let previousDate, let currentDate = asset.creationDate {
                let gap = currentDate.timeIntervalSince(previousDate)
                let sameDay = Calendar.current.isDate(currentDate, inSameDayAs: previousDate)
                if gap > 2 * 60 * 60 || !sameDay {
                    currentEvent += 1
                }
            }
            eventIDs[asset.localIdentifier] = currentEvent
            previousDate = asset.creationDate ?? previousDate
        }
        let counts = Dictionary(grouping: eventIDs.values, by: { $0 }).mapValues(\.count)
        return eventIDs.mapValues { counts[$0] ?? 1 }
    }

    private func sameDayCountByAssetID(_ assets: [AssetMetadata]) -> [String: Int] {
        let dayByAsset = Dictionary(uniqueKeysWithValues: assets.map { asset in
            (asset.localIdentifier, dayKey(asset.creationDate))
        })
        let counts = Dictionary(grouping: dayByAsset.values, by: { $0 }).mapValues(\.count)
        return dayByAsset.mapValues { counts[$0] ?? 1 }
    }

    private func dayKey(_ date: Date?) -> String {
        guard let date else { return "unknown" }
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }

    private func percent(_ value: Double) -> String {
        "\(Int((min(1, max(0, value)) * 100).rounded()))%"
    }
}
