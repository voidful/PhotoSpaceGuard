import AVFoundation
import Foundation
import Photos
import UIKit

public enum VideoSummaryError: Error {
    case avAssetUnavailable
    case noKeyframes
}

public protocol VideoSummaryServicing {
    func summarizeVideo(asset: PHAsset) async throws -> VideoSummary
}

/// Uses AVAssetImageGenerator to sample 3-8 keyframes and detect low-motion videos.
public final class VideoSummaryService: VideoSummaryServicing {
    private let audioSummaryService: AudioSummaryServicing

    public init(audioSummaryService: AudioSummaryServicing = AudioSummaryService()) {
        self.audioSummaryService = audioSummaryService
    }

    public func summarizeVideo(asset: PHAsset) async throws -> VideoSummary {
        let avAsset = try await requestAVAsset(for: asset)
        let durationTime = try await avAsset.load(.duration)
        let durationSeconds = max(0, CMTimeGetSeconds(durationTime))
        let times = keyframeTimes(duration: durationSeconds)
        let generator = AVAssetImageGenerator(asset: avAsset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)

        var frames: [CGImage] = []
        for time in times {
            if let image = try? generator.copyCGImage(at: time, actualTime: nil) {
                frames.append(image)
            }
        }
        guard !frames.isEmpty else {
            throw VideoSummaryError.noKeyframes
        }

        let brightnessValues = frames.map(Self.averageBrightness)
        let deltas = zip(brightnessValues, brightnessValues.dropFirst()).map { abs($0 - $1) }
        let averageDelta = deltas.isEmpty ? 1 : deltas.reduce(0, +) / Double(deltas.count)
        let lowMotionScore = max(0, min(1, 1 - averageDelta * 4))
        let isLongLowMotion = durationSeconds >= 30 && lowMotionScore >= 0.78
        let audioSummary = try await audioSummaryService.summarizeAudio(for: asset)

        var reasons: [String] = []
        if isLongLowMotion {
            reasons.append("影片長度 \(Int(durationSeconds)) 秒，但多數片段畫面變化低")
        }
        if frames.count >= 3 {
            reasons.append("已抽取 \(frames.count) 張代表影格進行摘要")
        }

        let thumbnailData = UIImage(cgImage: frames[frames.count / 2]).jpegData(compressionQuality: 0.78)
        return VideoSummary(
            assetID: asset.localIdentifier,
            duration: durationSeconds,
            sampledKeyframeCount: frames.count,
            representativeThumbnailData: thumbnailData,
            lowMotionScore: lowMotionScore,
            isLongLowMotion: isLongLowMotion,
            audioSummary: audioSummary,
            reasons: reasons
        )
    }

    private func requestAVAsset(for asset: PHAsset) async throws -> AVAsset {
        let options = PHVideoRequestOptions()
        options.deliveryMode = .mediumQualityFormat
        options.isNetworkAccessAllowed = false
        return try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                if let avAsset {
                    continuation.resume(returning: avAsset)
                } else {
                    continuation.resume(throwing: VideoSummaryError.avAssetUnavailable)
                }
            }
        }
    }

    private func keyframeTimes(duration: TimeInterval) -> [CMTime] {
        guard duration > 0 else { return [CMTime(seconds: 0, preferredTimescale: 600)] }
        let sampleCount: Int
        if duration <= 8 {
            sampleCount = 3
        } else {
            sampleCount = min(8, max(3, Int(duration / 20) + 3))
        }
        return (0..<sampleCount).map { index in
            let fraction = sampleCount == 1 ? 0 : Double(index) / Double(sampleCount - 1)
            let seconds = min(duration, max(0, duration * fraction))
            return CMTime(seconds: seconds, preferredTimescale: 600)
        }
    }

    private static func averageBrightness(_ image: CGImage) -> Double {
        let width = 8
        let height = 8
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return 0.5
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var total: Double = 0
        for index in stride(from: 0, to: bytes.count, by: 4) {
            total += (Double(bytes[index]) + Double(bytes[index + 1]) + Double(bytes[index + 2])) / 3.0 / 255.0
        }
        return total / Double(width * height)
    }
}
