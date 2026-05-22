import Photos
import SwiftUI
import UIKit

private final class ThumbnailContinuationBox {
    private let lock = NSLock()
    private var didResume = false
    private let continuation: CheckedContinuation<UIImage?, Never>

    init(_ continuation: CheckedContinuation<UIImage?, Never>) {
        self.continuation = continuation
    }

    func resume(returning image: UIImage?) {
        lock.lock()
        defer { lock.unlock() }
        guard !didResume else { return }
        didResume = true
        continuation.resume(returning: image)
    }
}

private enum ThumbnailMemoryCache {
    final class Entry {
        let image: UIImage
        let mediaType: PHAssetMediaType

        init(image: UIImage, mediaType: PHAssetMediaType) {
            self.image = image
            self.mediaType = mediaType
        }
    }

    static let cache: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 450
        cache.totalCostLimit = 90 * 1024 * 1024
        return cache
    }()

    static func key(assetID: String, size: CGSize) -> NSString {
        "\(assetID)|\(Int(size.width.rounded()))x\(Int(size.height.rounded()))" as NSString
    }

    static func cost(_ image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 256 * 1024 }
        return cgImage.bytesPerRow * cgImage.height
    }
}

private final class ThumbnailRequestCancellationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var requestID: PHImageRequestID?
    private var isCancelled = false

    func setRequestID(_ requestID: PHImageRequestID) {
        lock.lock()
        let shouldCancel = isCancelled
        if !shouldCancel {
            self.requestID = requestID
        }
        lock.unlock()

        if shouldCancel {
            PHCachingImageManager.default().cancelImageRequest(requestID)
        }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let requestID = requestID
        lock.unlock()

        if let requestID {
            PHCachingImageManager.default().cancelImageRequest(requestID)
        }
    }
}

/// Displays a PhotoKit thumbnail by local identifier.
/// This keeps UI code visual without leaking PhotoKit request details everywhere.
public struct AssetThumbnailView: View {
    let assetID: String
    let size: CGSize
    let isSuggestedDelete: Bool
    let opensDetailOnTap: Bool
    let detailMetadata: AssetMetadata?
    let detailReasons: [String]

    @State private var image: UIImage?
    @State private var mediaType: PHAssetMediaType = .unknown
    @State private var showDetail = false
    @State private var isLoading = true

    public init(
        assetID: String,
        size: CGSize = CGSize(width: 88, height: 88),
        isSuggestedDelete: Bool = false,
        opensDetailOnTap: Bool = true,
        detailMetadata: AssetMetadata? = nil,
        detailReasons: [String] = []
    ) {
        self.assetID = assetID
        self.size = size
        self.isSuggestedDelete = isSuggestedDelete
        self.opensDetailOnTap = opensDetailOnTap
        self.detailMetadata = detailMetadata
        self.detailReasons = detailReasons
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle()
                        .fill(.quaternary)
                        .overlay {
                            if isLoading {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "photo")
                                    .foregroundStyle(.secondary)
                            }
                        }
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 8))

            if mediaType == .video {
                Image(systemName: "play.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(5)
                    .background(.black.opacity(0.55))
                    .clipShape(Circle())
                    .padding(4)
            }

            if isSuggestedDelete {
                Image(systemName: "trash.circle.fill")
                    .font(.body)
                    .foregroundStyle(.orange)
                    .background(.white, in: Circle())
                    .padding(4)
            }

            if opensDetailOnTap {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .background(.black.opacity(0.45), in: Circle())
                    .padding(4)
                    .frame(width: size.width, height: size.height, alignment: .bottomLeading)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture {
            guard opensDetailOnTap else { return }
            showDetail = true
        }
        .accessibilityAddTraits(opensDetailOnTap ? .isButton : [])
        .accessibilityLabel(opensDetailOnTap ? "查看照片或影片詳細" : "縮圖")
        .sheet(isPresented: $showDetail) {
            NavigationStack {
                AssetDetailView(
                    assetID: assetID,
                    metadata: detailMetadata,
                    reasons: detailReasons
                )
            }
        }
        .task(id: assetID) {
            await loadThumbnail()
        }
    }

    private func loadThumbnail() async {
        let cacheKey = ThumbnailMemoryCache.key(assetID: assetID, size: size)
        if let cachedEntry = ThumbnailMemoryCache.cache.object(forKey: cacheKey) {
            await MainActor.run {
                mediaType = cachedEntry.mediaType
                image = cachedEntry.image
                isLoading = false
            }
            return
        }

        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil)
        guard let asset = fetch.firstObject else {
            await MainActor.run { isLoading = false }
            return
        }

        let options = PHImageRequestOptions()
        // PhotoKit may call the result handler more than once in opportunistic mode
        // (degraded preview + final image). This view bridges to async with a checked
        // continuation, so we request a single fast thumbnail and guard resume-once.
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        options.isSynchronous = false

        let cancellationBox = ThumbnailRequestCancellationBox()
        let loadedImage = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
                let box = ThumbnailContinuationBox(continuation)
                let requestID = PHCachingImageManager.default().requestImage(
                    for: asset,
                    targetSize: CGSize(width: size.width * 2, height: size.height * 2),
                    contentMode: .aspectFill,
                    options: options
                ) { image, info in
                    if let cancelled = info?[PHImageCancelledKey] as? Bool, cancelled {
                        box.resume(returning: nil)
                        return
                    }
                    if info?[PHImageErrorKey] != nil {
                        box.resume(returning: nil)
                        return
                    }
                    box.resume(returning: image)
                }
                cancellationBox.setRequestID(requestID)
            }
        } onCancel: {
            cancellationBox.cancel()
        }
        guard !Task.isCancelled else { return }
        if let loadedImage {
            ThumbnailMemoryCache.cache.setObject(
                ThumbnailMemoryCache.Entry(image: loadedImage, mediaType: asset.mediaType),
                forKey: cacheKey,
                cost: ThumbnailMemoryCache.cost(loadedImage)
            )
        }
        await MainActor.run {
            mediaType = asset.mediaType
            image = loadedImage
            isLoading = false
        }
    }
}

public struct ThumbnailStripView: View {
    let members: [SimilarGroupMember]
    let maxCount: Int
    let opensDetailOnTap: Bool

    public init(
        members: [SimilarGroupMember],
        maxCount: Int = 5,
        opensDetailOnTap: Bool = true
    ) {
        self.members = members
        self.maxCount = maxCount
        self.opensDetailOnTap = opensDetailOnTap
    }

    public var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(members.prefix(maxCount))) { member in
                AssetThumbnailView(
                    assetID: member.assetID,
                    size: CGSize(width: 54, height: 54),
                    isSuggestedDelete: member.suggestedAction == .reviewForDeletion,
                    opensDetailOnTap: opensDetailOnTap,
                    detailReasons: member.reasons
                )
            }
            if members.count > maxCount {
                Text("+\(members.count - maxCount)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .frame(width: 54, height: 54)
                    .background(.quaternary)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
