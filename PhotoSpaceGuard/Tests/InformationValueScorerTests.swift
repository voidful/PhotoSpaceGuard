import XCTest
@testable import PhotoSpaceGuard

final class InformationValueScorerTests: XCTestCase {
    func testRedundantUneditedScreenshotBecomesDeleteCandidate() throws {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let assets = (0..<8).map { index in
            AssetMetadata(
                localIdentifier: "screenshot-\(index)",
                creationDate: baseDate.addingTimeInterval(Double(index * 20)),
                mediaType: "image",
                mediaSubtypes: ["photoScreenshot"],
                pixelWidth: 1170,
                pixelHeight: 2532,
                fileSizeEstimate: 900_000
            )
        }
        let context = InformationValueContext(
            exactDuplicateGroupSizes: Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, assets.count) })
        )

        let scores = InformationValueScorer().score(assets: assets, context: context)
        let score = try XCTUnwrap(scores["screenshot-0"])

        XCTAssertGreaterThan(score.redundancy, 0.8)
        XCTAssertLessThan(score.utility, 0.5)
        XCTAssertGreaterThan(score.deleteCandidateScore, 0.4)
        XCTAssertTrue(score.passesFourAxisGate)
        XCTAssertTrue(score.reasons.contains { $0.contains("重複") || $0.contains("冗餘") })
    }

    func testRareFavoriteOutlierIsProtectedByUtilityAndRisk() throws {
        let asset = AssetMetadata(
            localIdentifier: "rare-favorite",
            creationDate: Date(),
            mediaType: "image",
            pixelWidth: 4032,
            pixelHeight: 3024,
            isFavorite: true,
            fileSizeEstimate: 3_500_000
        )
        let entropy = FlowEntropyScore(
            assetID: asset.localIdentifier,
            sequenceIndex: 4,
            token: "image|rare",
            previousToken: nil,
            entropyBits: 5.5,
            localOutlierScore: 5.5,
            deletionPrior: 0.05,
            reasons: ["高突兀"]
        )

        let scores = InformationValueScorer().score(
            assets: [asset],
            context: InformationValueContext(entropyByAssetID: [asset.localIdentifier: entropy])
        )
        let score = try XCTUnwrap(scores[asset.localIdentifier])

        XCTAssertGreaterThan(score.novelty, 0.7)
        XCTAssertGreaterThan(score.utility, 0.6)
        XCTAssertGreaterThan(score.risk, 0.5)
        XCTAssertLessThan(score.deleteCandidateScore, 0.2)
        XCTAssertFalse(score.passesFourAxisGate)
        XCTAssertTrue(score.reasons.contains { $0.contains("已收藏") || $0.contains("稀有重要") })
    }
}
