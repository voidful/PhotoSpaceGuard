import Foundation
import Photos
import UIKit
import Vision

public enum FeaturePrintExtractorError: Error {
    case missingImage
    case missingCGImage
    case missingObservation
    case incompatibleFeatureData
}

public protocol FeaturePrintExtracting {
    func featurePrint(for asset: PHAsset, targetSize: CGSize) async throws -> Data
    func distance(_ lhs: Data, _ rhs: Data) throws -> Float
}

/// Vision feature-print extractor.
/// API usage: VNGenerateImageFeaturePrintRequest, VNFeaturePrintObservation.
public final class FeaturePrintExtractor: FeaturePrintExtracting {
    public static let modelVersion = "vision-feature-print-v1"

    private let thumbnailProvider: ThumbnailProviding
    private let featureStore: FeatureStoreType?

    public init(
        thumbnailProvider: ThumbnailProviding = ThumbnailProvider(),
        featureStore: FeatureStoreType? = nil
    ) {
        self.thumbnailProvider = thumbnailProvider
        self.featureStore = featureStore
    }

    public func featurePrint(for asset: PHAsset, targetSize: CGSize = CGSize(width: 384, height: 384)) async throws -> Data {
        let image = try await thumbnailProvider.thumbnail(for: asset, targetSize: targetSize)
        guard let cgImage = image.cgImage else {
            throw FeaturePrintExtractorError.missingCGImage
        }

        let data = try await Task.detached(priority: .utility) {
            let request = VNGenerateImageFeaturePrintRequest()
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])
            guard let observation = request.results?.first else {
                throw FeaturePrintExtractorError.missingObservation
            }

            // 版本行為未指定:
            // VNFeaturePrintObservation.data exists on modern iOS, but Apple does not promise a
            // stable custom vector format for every deployment target. This MVP stores the Data blob
            // and uses a conservative byte/f32 fallback distance. Production can replace this with
            // an app-owned Core ML embedding or compute VNFeaturePrintObservation distances immediately.
            return observation.data
        }.value
        if let featureStore {
            let assetID = asset.localIdentifier
            try await Task.detached(priority: .utility) {
                try featureStore.upsertFeature(
                    assetID: assetID,
                    featureData: data,
                    modelVersion: Self.modelVersion
                )
            }.value
        }
        return data
    }

    public func distance(_ lhs: Data, _ rhs: Data) throws -> Float {
        guard !lhs.isEmpty, lhs.count == rhs.count else {
            throw FeaturePrintExtractorError.incompatibleFeatureData
        }
        if lhs.count.isMultiple(of: MemoryLayout<Float>.size) {
            return float32Distance(lhs, rhs)
        }
        return byteDistance(lhs, rhs)
    }

    private func float32Distance(_ lhs: Data, _ rhs: Data) -> Float {
        lhs.withUnsafeBytes { leftRaw in
            rhs.withUnsafeBytes { rightRaw in
                let left = leftRaw.bindMemory(to: Float.self)
                let right = rightRaw.bindMemory(to: Float.self)
                let count = min(left.count, right.count)
                guard count > 0 else { return .greatestFiniteMagnitude }
                var sum: Float = 0
                for index in 0..<count {
                    let delta = left[index] - right[index]
                    sum += delta * delta
                }
                return sqrt(sum / Float(count))
            }
        }
    }

    private func byteDistance(_ lhs: Data, _ rhs: Data) -> Float {
        let count = lhs.count
        var sum: Float = 0
        for index in 0..<count {
            let delta = Float(lhs[index]) - Float(rhs[index])
            sum += delta * delta
        }
        return sqrt(sum / Float(count)) / 255.0
    }
}
