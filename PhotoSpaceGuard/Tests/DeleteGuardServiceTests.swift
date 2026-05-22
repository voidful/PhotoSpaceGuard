import XCTest
@testable import PhotoSpaceGuard

final class DeleteGuardServiceTests: XCTestCase {
    func testFirstConfirmationMissingBlocksDelete() {
        let service = DeleteGuardService()
        let candidate = makeCandidate()
        let plan = makePlan(first: false)

        XCTAssertThrowsError(try service.validate(plan: plan, candidates: [candidate])) { error in
            XCTAssertEqual(error as? DeleteGuardError, .firstConfirmationMissing)
        }
    }

    func testSecondConfirmationMissingBlocksDelete() {
        let service = DeleteGuardService()
        let candidate = makeCandidate()
        let plan = makePlan(second: false)

        XCTAssertThrowsError(try service.validate(plan: plan, candidates: [candidate])) { error in
            XCTAssertEqual(error as? DeleteGuardError, .secondConfirmationMissing)
        }
    }

    func testDryRunBlocksDelete() {
        let service = DeleteGuardService()
        let candidate = makeCandidate()
        let plan = makePlan(dryRun: true)

        XCTAssertThrowsError(try service.validate(plan: plan, candidates: [candidate])) { error in
            XCTAssertEqual(error as? DeleteGuardError, .dryRunOnly)
        }
    }

    func testUnknownBackupCanProceedBecauseSystemRecentlyDeletedIsRecoveryLayer() {
        let service = DeleteGuardService()
        let candidate = makeCandidate(status: .unknown)
        let plan = makePlan()

        XCTAssertNoThrow(try service.validate(plan: plan, candidates: [candidate]))
    }

    func testMissingSystemRecentlyDeletedNoticeBlocksDelete() {
        let service = DeleteGuardService()
        let candidate = makeCandidate()
        let plan = makePlan(systemNotice: false)

        XCTAssertThrowsError(try service.validate(plan: plan, candidates: [candidate])) { error in
            XCTAssertEqual(error as? DeleteGuardError, .systemRecentlyDeletedNoticeMissing)
        }
    }

    func testLargeSelectionAndLargeEstimatedBytesAreAllowedAfterUserAction() {
        let service = DeleteGuardService()
        let candidates = (0..<120).map { makeCandidate(id: "asset-\($0)") }
        let plan = makePlan(
            ids: candidates.map { $0.asset.localIdentifier },
            estimatedBytes: 80 * 1024 * 1024 * 1024
        )

        XCTAssertNoThrow(try service.validate(plan: plan, candidates: candidates))
    }

    func testFourAxisGateFailureBlocksDelete() {
        let service = DeleteGuardService()
        let candidate = makeCandidate(
            informationValue: AssetInformationValueScore(
                assetID: "asset-1",
                novelty: 0.20,
                redundancy: 0.20,
                utility: 0.80,
                risk: 0.20,
                deleteCandidateScore: 0.10,
                confidence: 0.90,
                reasons: ["效用太高"]
            ),
            userExplicitlyIncluded: false
        )
        let plan = makePlan()

        XCTAssertThrowsError(try service.validate(plan: plan, candidates: [candidate])) { error in
            XCTAssertEqual(error as? DeleteGuardError, .fourAxisGateFailed(assetID: "asset-1"))
        }
    }

    func testManualGroupSelectionCanBypassFourAxisSuggestionGate() {
        let service = DeleteGuardService()
        let candidate = makeCandidate(
            informationValue: AssetInformationValueScore(
                assetID: "asset-1",
                novelty: 0.10,
                redundancy: 0.10,
                utility: 0.90,
                risk: 0.60,
                deleteCandidateScore: 0.05,
                confidence: 0.80,
                reasons: ["系統建議保留"]
            ),
            userExplicitlyIncluded: true
        )
        let plan = makePlan()

        XCTAssertNoThrow(try service.validate(plan: plan, candidates: [candidate]))
    }

    private func makePlan(
        ids: [String] = ["asset-1"],
        dryRun: Bool = false,
        first: Bool = true,
        second: Bool = true,
        systemNotice: Bool = true,
        estimatedBytes: Int64 = 1_000_000
    ) -> DeletionPlan {
        DeletionPlan(
            dryRun: dryRun,
            candidateIDs: ids,
            estimatedReclaimableBytes: estimatedBytes,
            firstConfirmed: first,
            secondConfirmed: second,
            systemRecentlyDeletedNoticeShown: systemNotice,
            auditLogWritten: true,
            requestedFromForeground: true
        )
    }

    private func makeCandidate(
        id: String = "asset-1",
        status: BackupVerificationStatus = .verified,
        informationValue: AssetInformationValueScore? = nil,
        userExplicitlyIncluded: Bool = true
    ) -> DeletionCandidate {
        DeletionCandidate(
            asset: AssetMetadata(localIdentifier: id, creationDate: Date(), mediaType: "image", fileSizeEstimate: 1_000_000),
            reasons: ["測試候選"],
            backupStatus: status,
            informationValue: informationValue ?? passingInformationValue(assetID: id),
            userExplicitlyIncluded: userExplicitlyIncluded
        )
    }

    private func passingInformationValue(assetID: String) -> AssetInformationValueScore {
        AssetInformationValueScore(
            assetID: assetID,
            novelty: 0.20,
            redundancy: 0.86,
            utility: 0.18,
            risk: 0.12,
            deleteCandidateScore: 0.72,
            confidence: 0.88,
            reasons: ["四軸通過"]
        )
    }
}
