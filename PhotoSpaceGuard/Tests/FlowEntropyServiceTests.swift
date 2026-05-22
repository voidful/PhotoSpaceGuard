import XCTest
@testable import PhotoSpaceGuard

final class FlowEntropyServiceTests: XCTestCase {
    func testScreenshotOutlierGetsHighDeletionPriorButDoesNotBypassGuards() throws {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        var assets: [AssetMetadata] = []
        for index in 0..<24 {
            assets.append(
                AssetMetadata(
                    localIdentifier: "photo-\(index)",
                    creationDate: baseDate.addingTimeInterval(Double(index * 60)),
                    mediaType: "image",
                    mediaSubtypes: [],
                    pixelWidth: 4032,
                    pixelHeight: 3024,
                    fileSizeEstimate: 3_000_000
                )
            )
        }
        assets.insert(
            AssetMetadata(
                localIdentifier: "odd-screenshot",
                creationDate: baseDate.addingTimeInterval(12.5 * 60),
                mediaType: "image",
                mediaSubtypes: ["photoScreenshot"],
                pixelWidth: 1170,
                pixelHeight: 2532,
                fileSizeEstimate: 1_000_000
            ),
            at: 12
        )

        let scores = FlowEntropyService().score(assets: assets)
        let screenshotScore = try XCTUnwrap(scores.first { $0.assetID == "odd-screenshot" })

        XCTAssertGreaterThan(screenshotScore.entropyBits, 3.0)
        XCTAssertGreaterThan(screenshotScore.deletionPrior, 0.65)
        XCTAssertTrue(screenshotScore.reasons.contains { $0.contains("entropy") })
    }

    func testShortFlowDoesNotOverInterpretEntropy() {
        let assets = [
            AssetMetadata(localIdentifier: "a", creationDate: Date(), mediaType: "image"),
            AssetMetadata(localIdentifier: "b", creationDate: Date().addingTimeInterval(60), mediaType: "video", duration: 2)
        ]

        let scores = FlowEntropyService().score(assets: assets)

        XCTAssertTrue(scores.allSatisfy { $0.entropyBits == 0 })
        XCTAssertTrue(scores.allSatisfy { $0.deletionPrior == 0 })
    }
}
