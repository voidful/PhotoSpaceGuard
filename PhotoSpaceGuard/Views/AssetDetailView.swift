import AVKit
import Photos
import SwiftUI
import UIKit

private final class DetailContinuationBox<Value> {
    private let lock = NSLock()
    private var didResume = false
    private let continuation: CheckedContinuation<Value, Never>

    init(_ continuation: CheckedContinuation<Value, Never>) {
        self.continuation = continuation
    }

    func resume(returning value: Value) {
        lock.lock()
        defer { lock.unlock() }
        guard !didResume else { return }
        didResume = true
        continuation.resume(returning: value)
    }
}

/// Full-screen asset preview for a PhotoKit item.
/// Photos are loaded as screen-sized previews; videos use AVKit's native player.
public struct AssetDetailView: View {
    @Environment(\.dismiss) private var dismiss

    let assetID: String
    let metadata: AssetMetadata?
    let reasons: [String]

    @State private var asset: PHAsset?
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var resources: [String] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    public init(
        assetID: String,
        metadata: AssetMetadata? = nil,
        reasons: [String] = []
    ) {
        self.assetID = assetID
        self.metadata = metadata
        self.reasons = reasons
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                preview
                detailSection
                reasonSection
            }
            .padding(16)
        }
        .background(ColorfulAppBackground())
        .navigationTitle(titleText)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("關閉") { dismiss() }
            }
        }
        .task(id: assetID) {
            await loadAsset()
        }
        .onDisappear {
            player?.pause()
        }
    }

    @ViewBuilder
    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThinMaterial)

            if isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在載入預覽")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 280)
            } else if let player {
                VideoPlayer(player: player)
                    .frame(maxWidth: .infinity, minHeight: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, minHeight: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.largeTitle)
                    Text(errorMessage ?? "無法載入這個項目")
                        .font(.subheadline)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 280)
            }
        }
        .frame(maxWidth: .infinity)
        .liquidGlass(tint: previewTint, materialOpacity: 0.18)
        .animation(.easeInOut(duration: 0.2), value: isLoading)
    }

    private var detailSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("項目資訊", systemImage: "info.circle")
                .font(.headline)

            DetailRow(title: "類型", value: mediaTypeText, icon: mediaTypeIcon)
            if let creationDate {
                DetailRow(title: "拍攝時間", value: Self.dateFormatter.string(from: creationDate), icon: "calendar")
            }
            DetailRow(title: "解析度", value: "\(pixelWidth) x \(pixelHeight)", icon: "rectangle.expand.vertical")
            if duration > 0 {
                DetailRow(title: "影片長度", value: TimeFormatter.durationString(duration), icon: "timer")
            }
            if estimatedBytes > 0 {
                DetailRow(title: "預估大小", value: SizeFormatter.string(from: estimatedBytes), icon: "externaldrive")
            }
            if let asset {
                DetailRow(title: "收藏", value: asset.isFavorite ? "是" : "否", icon: asset.isFavorite ? "heart.fill" : "heart")
                if asset.mediaSubtypes.contains(.photoLive) {
                    DetailRow(title: "Live Photo", value: "是", icon: "livephoto")
                }
                if let burstIdentifier = asset.burstIdentifier, !burstIdentifier.isEmpty {
                    DetailRow(title: "連拍", value: "同一組連拍", icon: "square.stack.3d.up")
                }
            }
            if !resources.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("資源")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(Array(resources.enumerated()), id: \.offset) { _, resource in
                        Text(resource)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(tint: previewTint, materialOpacity: 0.22)
    }

    @ViewBuilder
    private var reasonSection: some View {
        if !reasons.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("為什麼提醒你", systemImage: "sparkles")
                    .font(.headline)
                ForEach(Array(reasons.prefix(6).enumerated()), id: \.offset) { _, reason in
                    Text("• \(reason)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text("這裡只顯示判斷理由。是否刪除仍要回到清單頁，由你按下刪除。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlass(tint: PSGPalette.amber, materialOpacity: 0.22)
        }
    }

    private var titleText: String {
        mediaTypeText == "影片" ? "影片詳細" : "照片詳細"
    }

    private var creationDate: Date? {
        metadata?.creationDate ?? asset?.creationDate
    }

    private var pixelWidth: Int {
        metadata?.pixelWidth ?? asset?.pixelWidth ?? 0
    }

    private var pixelHeight: Int {
        metadata?.pixelHeight ?? asset?.pixelHeight ?? 0
    }

    private var duration: TimeInterval {
        metadata?.duration ?? asset?.duration ?? 0
    }

    private var estimatedBytes: Int64 {
        metadata?.fileSizeEstimate ?? 0
    }

    private var mediaTypeText: String {
        if metadata?.mediaType == "video" || asset?.mediaType == .video { return "影片" }
        if metadata?.mediaType == "image" || asset?.mediaType == .image { return "照片" }
        return "媒體"
    }

    private var mediaTypeIcon: String {
        mediaTypeText == "影片" ? "video" : "photo"
    }

    private var previewTint: Color {
        mediaTypeText == "影片" ? PSGPalette.violet : PSGPalette.aqua
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hant_TW")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    @MainActor
    private func loadAsset() async {
        isLoading = true
        errorMessage = nil
        image = nil
        player = nil

        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil)
        guard let fetchedAsset = fetch.firstObject else {
            isLoading = false
            errorMessage = "找不到這個照片圖庫項目"
            return
        }

        asset = fetchedAsset
        resources = PHAssetResource.assetResources(for: fetchedAsset).map { resource in
            "\(resource.originalFilename) · \(resource.uniformTypeIdentifier)"
        }

        switch fetchedAsset.mediaType {
        case .video:
            if let playerItem = await loadPlayerItem(for: fetchedAsset) {
                player = AVPlayer(playerItem: playerItem)
            } else {
                errorMessage = "無法載入影片播放器"
            }
        default:
            if let previewImage = await loadPreviewImage(for: fetchedAsset) {
                image = previewImage
            } else {
                errorMessage = "無法載入照片預覽"
            }
        }

        isLoading = false
    }

    private func loadPreviewImage(for asset: PHAsset) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        options.isSynchronous = false

        let scale = UIScreen.main.scale
        let screenSize = UIScreen.main.bounds.size
        let targetSize = CGSize(
            width: max(screenSize.width, screenSize.height) * scale,
            height: max(screenSize.width, screenSize.height) * scale
        )

        return await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            let box = DetailContinuationBox(continuation)
            PHCachingImageManager.default().requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFit,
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
                let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
                if !isDegraded {
                    box.resume(returning: image)
                }
            }
        }
    }

    private func loadPlayerItem(for asset: PHAsset) async -> AVPlayerItem? {
        let options = PHVideoRequestOptions()
        options.deliveryMode = .automatic
        options.isNetworkAccessAllowed = true

        return await withCheckedContinuation { (continuation: CheckedContinuation<AVPlayerItem?, Never>) in
            let box = DetailContinuationBox(continuation)
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { playerItem, info in
                if let cancelled = info?[PHImageCancelledKey] as? Bool, cancelled {
                    box.resume(returning: nil)
                    return
                }
                if info?[PHImageErrorKey] != nil {
                    box.resume(returning: nil)
                    return
                }
                box.resume(returning: playerItem)
            }
        }
    }
}

private struct DetailRow: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.blue)
                .frame(width: 24)
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}
