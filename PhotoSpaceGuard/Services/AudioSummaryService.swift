import AVFoundation
import Foundation
import Photos

public enum AudioSummaryError: Error, LocalizedError {
    case avAssetUnavailable
    case noAudioTrack
    case cannotAddReaderOutput
    case readerFailed(String)
    case unsupportedPCMBuffer

    public var errorDescription: String? {
        switch self {
        case .avAssetUnavailable: return "無法讀取影片音訊資產"
        case .noAudioTrack: return "此影片沒有音軌"
        case .cannotAddReaderOutput: return "無法建立音訊解碼輸出"
        case .readerFailed(let message): return "音訊讀取失敗：\(message)"
        case .unsupportedPCMBuffer: return "音訊 PCM buffer 格式不支援"
        }
    }
}

/// Product-grade local audio metrics decoded from AVAssetReader Float32 PCM.
public struct AudioSummaryMetrics: Codable, Hashable, Sendable {
    public let duration: TimeInterval
    public let sampleRate: Double
    public let channelCount: Int
    public let rms: Double
    public let peak: Double
    public let averagePowerDBFS: Double
    public let silenceRatio: Double
    public let clippingRatio: Double

    public var summaryLines: [String] {
        var lines = [
            "音訊取樣率：\(Int(sampleRate)) Hz，聲道：\(channelCount)",
            "平均音量：\(formatDB(averagePowerDBFS))，Peak：\(String(format: "%.3f", peak))",
            "靜音比例：約 \(Int((silenceRatio * 100).rounded()))%",
            "削波比例：約 \(String(format: "%.3f", clippingRatio * 100))%"
        ]
        if clippingRatio > 0.001 {
            lines.append("偵測到可能削波，聲音可能破裂或帶金屬感")
        }
        if rms < 0.02 && silenceRatio < 0.9 {
            lines.append("平均能量偏低，聲音可能偏模糊或收音距離過遠")
        }
        if silenceRatio > 0.8 {
            lines.append("多數片段接近靜音")
        }
        return lines
    }

    private func formatDB(_ value: Double) -> String {
        value.isFinite ? "\(Int(value.rounded())) dBFS" : "-∞ dBFS"
    }
}

public protocol AudioSummaryServicing {
    func summarizeAudio(for asset: PHAsset) async throws -> [String]
}

/// Local audio summary service.
/// API usage: AVFoundation / AVAssetReader. SoundAnalysis classifier/model behavior is still 未指定.
public final class AudioSummaryService: AudioSummaryServicing {
    private let silenceThreshold: Double

    public init(silenceThreshold: Double = 0.015) {
        self.silenceThreshold = silenceThreshold
    }

    public func summarizeAudio(for asset: PHAsset) async throws -> [String] {
        guard asset.mediaType == .video else {
            return ["非影片項目，略過音訊摘要"]
        }
        let avAsset = try await requestAVAsset(for: asset)
        let metrics = try await analyzeAudio(in: avAsset)
        var lines = metrics.summaryLines
        lines.append("分析方式：AVAssetReader 解碼 Float32 PCM，本機計算 RMS / Peak / Silence / Clipping")
        lines.append("SoundAnalysis 分類模型：未指定，未使用第三方雲端 AI")
        return lines
    }

    /// Analyzes decoded PCM. This method is separated so unit tests can validate math without PhotoKit.
    public func metrics(for samples: [Float], sampleRate: Double, channelCount: Int, duration: TimeInterval) throws -> AudioSummaryMetrics {
        guard !samples.isEmpty, channelCount > 0, sampleRate > 0 else {
            throw AudioSummaryError.unsupportedPCMBuffer
        }
        var sumSquares = 0.0
        var peak = 0.0
        var clipped = 0
        for sample in samples {
            let value = Double(sample)
            guard value.isFinite else { continue }
            let absValue = abs(value)
            peak = max(peak, absValue)
            sumSquares += value * value
            if absValue >= 0.999 {
                clipped += 1
            }
        }

        let count = max(1, samples.count)
        let rms = sqrt(sumSquares / Double(count))
        let averagePower = rms > 0 ? 20 * log10(rms) : -.infinity
        let windowSamples = max(channelCount * 1024, channelCount)
        var silentWindows = 0
        var totalWindows = 0
        var index = 0
        while index < samples.count {
            let upperBound = min(samples.count, index + windowSamples)
            let window = samples[index..<upperBound]
            let windowRMS = sqrt(window.reduce(0.0) { partial, sample in
                let value = Double(sample)
                return partial + value * value
            } / Double(max(1, window.count)))
            if windowRMS < silenceThreshold {
                silentWindows += 1
            }
            totalWindows += 1
            index = upperBound
        }

        return AudioSummaryMetrics(
            duration: duration,
            sampleRate: sampleRate,
            channelCount: channelCount,
            rms: rms,
            peak: peak,
            averagePowerDBFS: averagePower,
            silenceRatio: Double(silentWindows) / Double(max(1, totalWindows)),
            clippingRatio: Double(clipped) / Double(count)
        )
    }

    private func requestAVAsset(for asset: PHAsset) async throws -> AVAsset {
        let options = PHVideoRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = false
        return try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                if let avAsset {
                    continuation.resume(returning: avAsset)
                } else {
                    continuation.resume(throwing: AudioSummaryError.avAssetUnavailable)
                }
            }
        }
    }

    private func analyzeAudio(in asset: AVAsset) async throws -> AudioSummaryMetrics {
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let track = audioTracks.first else {
            throw AudioSummaryError.noAudioTrack
        }
        let durationTime = try await asset.load(.duration)
        let duration = max(0, CMTimeGetSeconds(durationTime))
        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw AudioSummaryError.cannotAddReaderOutput
        }
        reader.add(output)
        guard reader.startReading() else {
            throw AudioSummaryError.readerFailed(reader.error?.localizedDescription ?? "reader start failed")
        }

        var allSamples: [Float] = []
        var sampleRate = 44_100.0
        var channelCount = 1
        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let format = CMSampleBufferGetFormatDescription(sampleBuffer),
                  let stream = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
                  let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                continue
            }
            sampleRate = stream.mSampleRate > 0 ? stream.mSampleRate : sampleRate
            channelCount = max(1, Int(stream.mChannelsPerFrame))
            let byteLength = CMBlockBufferGetDataLength(blockBuffer)
            guard byteLength > 0 else { continue }
            var data = Data(count: byteLength)
            try data.withUnsafeMutableBytes { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress else {
                    throw AudioSummaryError.unsupportedPCMBuffer
                }
                let status = CMBlockBufferCopyDataBytes(
                    blockBuffer,
                    atOffset: 0,
                    dataLength: byteLength,
                    destination: baseAddress
                )
                guard status == kCMBlockBufferNoErr else {
                    throw AudioSummaryError.unsupportedPCMBuffer
                }
            }
            data.withUnsafeBytes { rawBuffer in
                let samples = rawBuffer.bindMemory(to: Float.self)
                allSamples.append(contentsOf: samples)
            }
        }

        if reader.status == .failed {
            throw AudioSummaryError.readerFailed(reader.error?.localizedDescription ?? "unknown reader failure")
        }
        return try metrics(
            for: allSamples,
            sampleRate: sampleRate,
            channelCount: channelCount,
            duration: duration
        )
    }
}
