import XCTest
@testable import PhotoSpaceGuard

final class DeletionCoordinatorE2ETests: XCTestCase {
    func testCompleteSuccessfulFlow() async throws {
        let audit = MockAuditLog()
        let deleter = MockPhotoDeleter()
        let coordinator = DeletionCoordinator(
            guardService: DeleteGuardService(),
            auditLogStore: audit,
            photoLibraryDeleter: deleter
        )

        let candidate = makeCandidate()
        let dryRun = try await coordinator.makeDryRunPlan(from: [candidate])
        var executable = dryRun
        executable.dryRun = false
        executable.firstConfirmed = true
        executable.secondConfirmed = true
        executable.requestedFromForeground = true
        executable.systemRecentlyDeletedNoticeShown = true

        try await coordinator.executeDeletion(plan: executable)

        XCTAssertEqual(deleter.deletedIDs, ["asset-1"])
        XCTAssertTrue(audit.events.contains { $0.eventType == .preparedForSystemDeletion })
        XCTAssertTrue(audit.events.contains { $0.eventType == .deleted })
    }

    func testUnknownExternalBackupCanMoveToSystemRecentlyDeleted() async throws {
        let audit = MockAuditLog()
        let deleter = MockPhotoDeleter()
        let coordinator = DeletionCoordinator(
            guardService: DeleteGuardService(),
            auditLogStore: audit,
            photoLibraryDeleter: deleter
        )

        let candidate = makeCandidate(status: .unknown)
        let dryRun = try await coordinator.makeDryRunPlan(from: [candidate])
        var executable = dryRun
        executable.dryRun = false
        executable.firstConfirmed = true
        executable.secondConfirmed = true
        executable.requestedFromForeground = true
        executable.systemRecentlyDeletedNoticeShown = true

        try await coordinator.executeDeletion(plan: executable)

        XCTAssertEqual(deleter.deletedIDs, ["asset-1"])
        XCTAssertTrue(audit.events.contains { event in
            event.backupStatuses["asset-1"] == .unknown
        })
    }

    func testMissingSystemRecentlyDeletedNoticeStopsDeletion() async throws {
        let audit = MockAuditLog()
        let deleter = MockPhotoDeleter()
        let coordinator = DeletionCoordinator(
            guardService: DeleteGuardService(),
            auditLogStore: audit,
            photoLibraryDeleter: deleter
        )
        var plan = try await coordinator.makeDryRunPlan(from: [makeCandidate()])
        plan.dryRun = false
        plan.firstConfirmed = true
        plan.secondConfirmed = true
        plan.requestedFromForeground = true

        await XCTAssertThrowsErrorAsync {
            try await coordinator.executeDeletion(plan: plan)
        }
        XCTAssertTrue(deleter.deletedIDs.isEmpty)
    }

    func testAuditFailStopsDeletion() async throws {
        let audit = MockAuditLog(failOnEventType: .preparedForSystemDeletion)
        let deleter = MockPhotoDeleter()
        let coordinator = DeletionCoordinator(
            guardService: DeleteGuardService(),
            auditLogStore: audit,
            photoLibraryDeleter: deleter
        )
        var plan = try await coordinator.makeDryRunPlan(from: [makeCandidate()])
        plan.dryRun = false
        plan.firstConfirmed = true
        plan.secondConfirmed = true
        plan.requestedFromForeground = true
        plan.systemRecentlyDeletedNoticeShown = true

        await XCTAssertThrowsErrorAsync {
            try await coordinator.executeDeletion(plan: plan)
        }
        XCTAssertTrue(deleter.deletedIDs.isEmpty)
    }

    private func makeCandidate(status: BackupVerificationStatus = .verified) -> DeletionCandidate {
        DeletionCandidate(
            asset: AssetMetadata(localIdentifier: "asset-1", creationDate: Date(), mediaType: "image", fileSizeEstimate: 1_000_000),
            reasons: ["完整流程測試"],
            backupStatus: status,
            informationValue: AssetInformationValueScore(
                assetID: "asset-1",
                novelty: 0.20,
                redundancy: 0.86,
                utility: 0.18,
                risk: 0.12,
                deleteCandidateScore: 0.72,
                confidence: 0.88,
                reasons: ["四軸通過"]
            ),
            userExplicitlyIncluded: true
        )
    }
}

private final class MockAuditLog: AuditLogStoring {
    var events: [AuditEvent] = []
    let failOnEventType: AuditEventType?

    init(failOnEventType: AuditEventType? = nil) {
        self.failOnEventType = failOnEventType
    }

    func append(_ event: AuditEvent) throws {
        if event.eventType == failOnEventType { throw DeleteGuardError.auditLogWriteFailed }
        events.append(event)
    }

    func fetchAll() throws -> [AuditEvent] { events }
    func fetch(batchID: UUID) throws -> [AuditEvent] { events.filter { $0.batchID == batchID } }
}

private final class MockPhotoDeleter: PhotoLibraryDeleting {
    var deletedIDs: [String] = []

    func deleteAssets(withLocalIdentifiers assetIDs: [String]) async throws {
        deletedIDs = assetIDs
    }
}

private func XCTAssertThrowsErrorAsync(
    _ operation: () async throws -> Void,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        try await operation()
        XCTFail("Expected error", file: file, line: line)
    } catch {}
}
