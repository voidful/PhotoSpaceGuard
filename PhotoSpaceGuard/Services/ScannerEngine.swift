import Foundation
import Photos
import UIKit

public struct MetadataScanProgress: Equatable, Sendable {
    public let scannedCount: Int
    public let totalCount: Int
    public let estimatedBytes: Int64

    public var fractionCompleted: Double {
        guard totalCount > 0 else { return 1 }
        return min(1, max(0, Double(scannedCount) / Double(totalCount)))
    }
}

public protocol ScannerEngineType {
    func metadataFirstScan(
        limit: Int?,
        batchSize: Int,
        progress: (@Sendable (MetadataScanProgress) async -> Void)?
    ) async throws -> [AssetMetadata]
    func incrementalScan(since lastToken: String?) async throws -> [AssetMetadata]
    func preloadThumbnails(for assets: [AssetMetadata], targetSize: CGSize) async
}

public extension ScannerEngineType {
    func metadataFirstScan(limit: Int?) async throws -> [AssetMetadata] {
        try await metadataFirstScan(limit: limit, batchSize: ScannerEngine.defaultMetadataBatchSize, progress: nil)
    }
}

/// Metadata-first PhotoKit scanner.
/// API usage: PHAsset, PHFetchOptions, PHCachingImageManager, PHPhotoLibrary.
public final class ScannerEngine: ScannerEngineType {
    public static let defaultMetadataBatchSize = 350
    private static let maxThumbnailPreheatCount = 220

    private let imageManager: PHCachingImageManager
    private let featureStore: FeatureStoreType?

    public init(
        imageManager: PHCachingImageManager = PHCachingImageManager(),
        featureStore: FeatureStoreType? = nil
    ) {
        self.imageManager = imageManager
        self.featureStore = featureStore
    }

    public func metadataFirstScan(
        limit: Int? = nil,
        batchSize: Int = ScannerEngine.defaultMetadataBatchSize,
        progress: (@Sendable (MetadataScanProgress) async -> Void)? = nil
    ) async throws -> [AssetMetadata] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        if let limit {
            options.fetchLimit = limit
        }
        let result = PHAsset.fetchAssets(with: options)
        return try await metadata(from: result, batchSize: batchSize, progress: progress)
    }

    public func incrementalScan(since lastToken: String?) async throws -> [AssetMetadata] {
        let options = PHFetchOptions()
        if let lastToken, let timestamp = Double(lastToken) {
            let date = Date(timeIntervalSince1970: timestamp)
            options.predicate = NSPredicate(format: "modificationDate > %@", date as NSDate)
        }
        options.sortDescriptors = [NSSortDescriptor(key: "modificationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: options)
        return try await metadata(from: result, batchSize: Self.defaultMetadataBatchSize, progress: nil)
    }

    public func preloadThumbnails(for assets: [AssetMetadata], targetSize: CGSize) async {
        let ids = assets.prefix(Self.maxThumbnailPreheatCount).map(\.localIdentifier)
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var photoAssets: [PHAsset] = []
        photoAssets.reserveCapacity(ids.count)
        fetch.enumerateObjects { asset, _, _ in
            photoAssets.append(asset)
        }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        imageManager.startCachingImages(
            for: photoAssets,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        )
    }

    private func metadata(
        from result: PHFetchResult<PHAsset>,
        batchSize requestedBatchSize: Int,
        progress: (@Sendable (MetadataScanProgress) async -> Void)?
    ) async throws -> [AssetMetadata] {
        let batchSize = max(50, requestedBatchSize)
        let totalCount = result.count
        var items: [AssetMetadata] = []
        items.reserveCapacity(min(totalCount, 20_000))
        var pendingBatch: [AssetMetadata] = []
        pendingBatch.reserveCapacity(batchSize)
        var estimatedBytes: Int64 = 0

        for index in 0..<totalCount {
            try Task.checkCancellation()
            let item = autoreleasepool {
                Self.makeMetadata(from: result.object(at: index))
            }
            items.append(item)
            pendingBatch.append(item)
            estimatedBytes += item.fileSizeEstimate

            if pendingBatch.count >= batchSize {
                try featureStore?.upsertAssetMetadata(pendingBatch)
                pendingBatch.removeAll(keepingCapacity: true)
                await progress?(
                    MetadataScanProgress(
                        scannedCount: index + 1,
                        totalCount: totalCount,
                        estimatedBytes: estimatedBytes
                    )
                )
                await Task.yield()
            }
        }
        if !pendingBatch.isEmpty {
            try featureStore?.upsertAssetMetadata(pendingBatch)
        }
        await progress?(
            MetadataScanProgress(
                scannedCount: totalCount,
                totalCount: totalCount,
                estimatedBytes: estimatedBytes
            )
        )
        return items
    }

    public static func makeMetadata(from asset: PHAsset) -> AssetMetadata {
        let mediaType = Self.mediaTypeString(asset.mediaType)
        let subtypeStrings = Self.subtypeStrings(asset.mediaSubtypes)
        let isLivePhoto = asset.mediaSubtypes.contains(.photoLive)
        let estimatedBytes = Self.estimateBytes(asset: asset)

        // isEdited is not reliably available metadata-first; fetching adjustment data is heavier.
        // Keep false for MVP and let later enrichment update this field.
        return AssetMetadata(
            localIdentifier: asset.localIdentifier,
            creationDate: asset.creationDate,
            mediaType: mediaType,
            mediaSubtypes: subtypeStrings,
            duration: asset.duration,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            isFavorite: asset.isFavorite,
            isLivePhoto: isLivePhoto,
            burstIdentifier: asset.burstIdentifier,
            fileSizeEstimate: estimatedBytes,
            isEdited: false,
            isSensitive: asset.isHidden,
            isUniqueUserProtected: false,
            localStateJSON: nil,
            updatedAt: Date()
        )
    }

    private static func mediaTypeString(_ mediaType: PHAssetMediaType) -> String {
        switch mediaType {
        case .image: return "image"
        case .video: return "video"
        case .audio: return "audio"
        case .unknown: return "unknown"
        @unknown default: return "unknown"
        }
    }

    private static func subtypeStrings(_ subtypes: PHAssetMediaSubtype) -> [String] {
        var values: [String] = []
        if subtypes.contains(.photoPanorama) { values.append("photoPanorama") }
        if subtypes.contains(.photoHDR) { values.append("photoHDR") }
        if subtypes.contains(.photoScreenshot) { values.append("photoScreenshot") }
        if subtypes.contains(.photoLive) { values.append("photoLive") }
        if subtypes.contains(.videoHighFrameRate) { values.append("videoHighFrameRate") }
        if subtypes.contains(.videoTimelapse) { values.append("videoTimelapse") }
        return values
    }

    private static func estimateBytes(asset: PHAsset) -> Int64 {
        let pixels = Int64(max(asset.pixelWidth, 1) * max(asset.pixelHeight, 1))
        switch asset.mediaType {
        case .image:
            return max(500_000, Int64(Double(pixels) * 0.35))
        case .video:
            return max(1_000_000, Int64(asset.duration * 5_000_000))
        default:
            return max(200_000, Int64(Double(pixels) * 0.10))
        }
    }
}
