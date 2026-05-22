import Foundation
import Photos
import UIKit

public enum ThumbnailProviderError: Error {
    case imageUnavailable
}

public protocol ThumbnailProviding {
    func thumbnail(for asset: PHAsset, targetSize: CGSize) async throws -> UIImage
}

private final class ThumbnailProviderContinuationBox {
    private let lock = NSLock()
    private var didResume = false
    private let continuation: CheckedContinuation<UIImage, Error>

    init(_ continuation: CheckedContinuation<UIImage, Error>) {
        self.continuation = continuation
    }

    func resume(returning image: UIImage) {
        lock.lock()
        defer { lock.unlock() }
        guard !didResume else { return }
        didResume = true
        continuation.resume(returning: image)
    }

    func resume(throwing error: Error) {
        lock.lock()
        defer { lock.unlock() }
        guard !didResume else { return }
        didResume = true
        continuation.resume(throwing: error)
    }
}

private final class ThumbnailProviderCancellationBox: @unchecked Sendable {
    private let lock = NSLock()
    private let manager: PHCachingImageManager
    private var requestID: PHImageRequestID?
    private var isCancelled = false

    init(manager: PHCachingImageManager) {
        self.manager = manager
    }

    func setRequestID(_ requestID: PHImageRequestID) {
        lock.lock()
        let shouldCancel = isCancelled
        if !shouldCancel {
            self.requestID = requestID
        }
        lock.unlock()

        if shouldCancel {
            manager.cancelImageRequest(requestID)
        }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let requestID = requestID
        lock.unlock()

        if let requestID {
            manager.cancelImageRequest(requestID)
        }
    }
}

/// Wraps PHCachingImageManager callback API with async/await.
public final class ThumbnailProvider: ThumbnailProviding {
    private let manager: PHCachingImageManager

    public init(manager: PHCachingImageManager = PHCachingImageManager()) {
        self.manager = manager
    }

    public func thumbnail(for asset: PHAsset, targetSize: CGSize) async throws -> UIImage {
        let options = PHImageRequestOptions()
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        options.version = .current
        options.isSynchronous = false

        let cancellationBox = ThumbnailProviderCancellationBox(manager: manager)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let box = ThumbnailProviderContinuationBox(continuation)
                let requestID = manager.requestImage(
                    for: asset,
                    targetSize: targetSize,
                    contentMode: .aspectFill,
                    options: options
                ) { image, info in
                    if let cancelled = info?[PHImageCancelledKey] as? Bool, cancelled {
                        box.resume(throwing: CancellationError())
                        return
                    }
                    if let error = info?[PHImageErrorKey] as? Error {
                        box.resume(throwing: error)
                        return
                    }
                    if let image {
                        box.resume(returning: image)
                    } else {
                        box.resume(throwing: ThumbnailProviderError.imageUnavailable)
                    }
                }
                cancellationBox.setRequestID(requestID)
            }
        } onCancel: {
            cancellationBox.cancel()
        }
    }
}
