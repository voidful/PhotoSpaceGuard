import Foundation

public protocol SimilarityClustering {
    func findExactDuplicateBuckets(_ assets: [AssetMetadata]) -> [[AssetMetadata]]
    func buildSimilarGroups(_ features: [FeatureRecord], threshold: Float) throws -> [SimilarGroup]
    func deletionReasons(for group: SimilarGroup) -> [String]
}

/// Groups exact duplicates by metadata bucket and visual similarity by feature distance.
public final class SimilarityClusterer: SimilarityClustering {
    private let distance: (Data, Data) throws -> Float

    public init(distance: @escaping (Data, Data) throws -> Float = SimilarityClusterer.defaultDistance) {
        self.distance = distance
    }

    public func findExactDuplicateBuckets(_ assets: [AssetMetadata]) -> [[AssetMetadata]] {
        let buckets = Dictionary(grouping: assets) { asset in
            [
                asset.creationDate.map { String(Int($0.timeIntervalSince1970 / 60)) } ?? "nil",
                "\(asset.pixelWidth)x\(asset.pixelHeight)",
                String(Int(asset.duration.rounded())),
                String(asset.fileSizeEstimate / 64_000),
                asset.burstIdentifier ?? "no-burst"
            ].joined(separator: "|")
        }
        return buckets.values
            .filter { $0.count > 1 }
            .map { $0.sorted { Self.keepScore($0) > Self.keepScore($1) } }
    }

    public func buildSimilarGroups(_ features: [FeatureRecord], threshold: Float) throws -> [SimilarGroup] {
        var unvisited = Set(features.map(\.assetID))
        let byID = Dictionary(uniqueKeysWithValues: features.map { ($0.assetID, $0) })
        var groups: [SimilarGroup] = []

        for feature in features {
            guard unvisited.contains(feature.assetID) else { continue }
            unvisited.remove(feature.assetID)

            var members: [(FeatureRecord, Float)] = [(feature, 0)]
            for otherID in Array(unvisited) {
                guard let other = byID[otherID] else { continue }
                let value = try distance(feature.featureData, other.featureData)
                if value <= threshold {
                    members.append((other, value))
                    unvisited.remove(otherID)
                }
            }

            guard members.count > 1 else { continue }
            let representative = members.min { $0.1 < $1.1 }?.0.assetID ?? feature.assetID
            let groupMembers = members.map { record, value in
                SimilarGroupMember(
                    assetID: record.assetID,
                    distanceToRepresentative: value,
                    suggestedAction: record.assetID == representative ? .keep : .reviewForDeletion,
                    reasons: record.assetID == representative
                        ? ["建議保留：代表影像最接近群組中心"]
                        : ["與同群內容高度相似", "可在刪除前逐項比較"]
                )
            }
            groups.append(
                SimilarGroup(
                    groupType: .visuallySimilar,
                    representativeAssetID: representative,
                    members: groupMembers,
                    primaryReason: "同群 \(members.count) 張內容的 Vision feature print 距離低於門檻",
                    estimatedReclaimableBytes: 0
                )
            )
        }
        return groups
    }

    public func deletionReasons(for group: SimilarGroup) -> [String] {
        group.members
            .filter { $0.suggestedAction == .reviewForDeletion }
            .flatMap(\.reasons)
            .uniqued()
    }

    private static func keepScore(_ asset: AssetMetadata) -> Int64 {
        let favoriteBonus: Int64 = asset.isFavorite ? 1_000_000_000_000 : 0
        let editedBonus: Int64 = asset.isEdited ? 100_000_000_000 : 0
        let resolutionScore = Int64(asset.pixelWidth * asset.pixelHeight)
        return favoriteBonus + editedBonus + resolutionScore
    }

    public static func defaultDistance(_ lhs: Data, _ rhs: Data) throws -> Float {
        guard !lhs.isEmpty, lhs.count == rhs.count else { return .greatestFiniteMagnitude }
        var sum: Float = 0
        for index in 0..<lhs.count {
            let delta = Float(lhs[index]) - Float(rhs[index])
            sum += delta * delta
        }
        return sqrt(sum / Float(lhs.count)) / 255
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
