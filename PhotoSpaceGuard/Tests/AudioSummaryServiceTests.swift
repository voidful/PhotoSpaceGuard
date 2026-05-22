import XCTest
@testable import PhotoSpaceGuard

final class AudioSummaryServiceTests: XCTestCase {
    func testPCMMetricsDetectPeakAndRMS() throws {
        let service = AudioSummaryService()
        let metrics = try service.metrics(
            for: [0.1, -0.1, 0.1, -0.1],
            sampleRate: 48_000,
            channelCount: 2,
            duration: 1
        )

        XCTAssertEqual(metrics.channelCount, 2)
        XCTAssertEqual(metrics.sampleRate, 48_000)
        XCTAssertEqual(metrics.peak, 0.1, accuracy: 0.0001)
        XCTAssertEqual(metrics.rms, 0.1, accuracy: 0.0001)
    }

    func testPCMMetricsDetectClipping() throws {
        let service = AudioSummaryService()
        let metrics = try service.metrics(
            for: [1.0, -1.0, 0.2, -0.2],
            sampleRate: 44_100,
            channelCount: 1,
            duration: 1
        )

        XCTAssertGreaterThan(metrics.clippingRatio, 0.49)
        XCTAssertTrue(metrics.summaryLines.contains { $0.contains("削波") })
    }
}

