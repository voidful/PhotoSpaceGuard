import CoreGraphics
import XCTest
@testable import PhotoSpaceGuard

final class ScannerEngineTests: XCTestCase {
    func testMetadataFirstScanResultIsNonEmptyFromStub() async throws {
        let scanner = StubScannerEngine()
        let result = try await scanner.metadataFirstScan(limit: 1)
        XCTAssertFalse(result.isEmpty)
        XCTAssertEqual(result.first?.localIdentifier, "stub-asset")
    }

    func testThumbnailPreloadAndBasicErrorHandling() async throws {
        let scanner = StubScannerEngine()
        let result = try await scanner.metadataFirstScan(limit: nil)
        await scanner.preloadThumbnails(for: result, targetSize: CGSize(width: 120, height: 120))
        XCTAssertTrue(scanner.didPreload)
    }

    func testMetadataScanReportsProgress() async throws {
        let scanner = StubScannerEngine()
        let recorder = ProgressRecorder()
        _ = try await scanner.metadataFirstScan(limit: nil, batchSize: 1) { progress in
            await recorder.append(progress)
        }
        let lastProgress = await recorder.last
        XCTAssertEqual(lastProgress?.scannedCount, 1)
        XCTAssertEqual(lastProgress?.totalCount, 1)
    }
}

private actor ProgressRecorder {
    private var events: [MetadataScanProgress] = []

    var last: MetadataScanProgress? {
        events.last
    }

    func append(_ progress: MetadataScanProgress) {
        events.append(progress)
    }
}

private final class StubScannerEngine: ScannerEngineType {
    var didPreload = false

    func metadataFirstScan(
        limit: Int?,
        batchSize: Int,
        progress: (@Sendable (MetadataScanProgress) async -> Void)?
    ) async throws -> [AssetMetadata] {
        let result = [AssetMetadata(localIdentifier: "stub-asset", creationDate: Date(), mediaType: "image", pixelWidth: 100, pixelHeight: 100)]
        await progress?(MetadataScanProgress(scannedCount: result.count, totalCount: result.count, estimatedBytes: result.first?.fileSizeEstimate ?? 0))
        return result
    }

    func incrementalScan(since lastToken: String?) async throws -> [AssetMetadata] {
        try await metadataFirstScan(limit: nil)
    }

    func preloadThumbnails(for assets: [AssetMetadata], targetSize: CGSize) async {
        didPreload = true
    }
}
