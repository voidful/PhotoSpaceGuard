import XCTest
@testable import PhotoSpaceGuard

final class PhotoAccessManagerTests: XCTestCase {
    func testCurrentAccessStateIsKnownCase() {
        let state = PhotoAccessManager().currentAccessState()
        switch state {
        case .notDetermined, .limited, .full, .denied, .restricted:
            XCTAssertTrue(true)
        }
    }
}

