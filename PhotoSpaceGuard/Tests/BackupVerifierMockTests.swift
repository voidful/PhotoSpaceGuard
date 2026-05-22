import XCTest
@testable import PhotoSpaceGuard

final class BackupVerifierMockTests: XCTestCase {
    func testMockProviderReturnsMockVerified() async {
        let asset = AssetMetadata(localIdentifier: "asset-1", creationDate: Date(), mediaType: "image")
        let verifier = BackupVerifier(providers: [MockBackupProvider(defaultStatus: .mockVerified)])
        let status = await verifier.combinedStatus(for: asset)
        XCTAssertEqual(status, .mockVerified)
    }

    func testNoProviderReturnsUnknown() async {
        let asset = AssetMetadata(localIdentifier: "asset-1", creationDate: Date(), mediaType: "image")
        let verifier = BackupVerifier(providers: [])
        let status = await verifier.combinedStatus(for: asset)

        XCTAssertEqual(status, .unknown)
    }
}
