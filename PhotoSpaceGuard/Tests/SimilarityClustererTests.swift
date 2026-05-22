import XCTest
@testable import PhotoSpaceGuard

final class SimilarityClustererTests: XCTestCase {
    func testExactDuplicateBucket() {
        let date = Date()
        let assets = [
            AssetMetadata(localIdentifier: "a", creationDate: date, mediaType: "image", pixelWidth: 100, pixelHeight: 100, fileSizeEstimate: 1_000),
            AssetMetadata(localIdentifier: "b", creationDate: date, mediaType: "image", pixelWidth: 100, pixelHeight: 100, fileSizeEstimate: 1_000),
            AssetMetadata(localIdentifier: "c", creationDate: date, mediaType: "image", pixelWidth: 300, pixelHeight: 100, fileSizeEstimate: 1_000)
        ]

        let buckets = SimilarityClusterer().findExactDuplicateBuckets(assets)

        XCTAssertEqual(buckets.count, 1)
        XCTAssertEqual(Set(buckets[0].map(\.localIdentifier)), Set(["a", "b"]))
    }

    func testSimilarGroupsFromFakeFeatureData() throws {
        let features = [
            FeatureRecord(assetID: "a", featureData: Data([0, 0, 0, 0]), modelVersion: "test"),
            FeatureRecord(assetID: "b", featureData: Data([1, 1, 1, 1]), modelVersion: "test"),
            FeatureRecord(assetID: "c", featureData: Data([255, 255, 255, 255]), modelVersion: "test")
        ]

        let groups = try SimilarityClusterer().buildSimilarGroups(features, threshold: 0.01)

        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].members.count, 2)
    }
}

