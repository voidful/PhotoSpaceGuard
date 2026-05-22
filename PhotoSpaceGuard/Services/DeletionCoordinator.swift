import Foundation
import Photos

public protocol DeletionCoordinating {
    func makeDryRunPlan(from candidates: [DeletionCandidate]) async throws -> DeletionPlan
    func executeDeletion(plan: DeletionPlan) async throws
}

public protocol PhotoLibraryDeleting {
    func deleteAssets(withLocalIdentifiers assetIDs: [String]) async throws
}

/// Production PhotoKit deleter. All true deletion calls are centralized here.
public final class PhotoKitPhotoLibraryDeleter: PhotoLibraryDeleting {
    public init() {}

    // TODO: DOUBLE_CHECK_REQUIRED
    // TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
    // TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
    // TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
    public func deleteAssets(withLocalIdentifiers assetIDs: [String]) async throws {
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
        let _: Void = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                // TODO: DOUBLE_CHECK_REQUIRED
                // TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
                // TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
                // TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
                // PhotoKit deleteAssets moves user assets into Apple Photos' Recently Deleted area.
                // The app does not create or manage its own recycle bin.
                PHAssetChangeRequest.deleteAssets(fetch)
            } completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(throwing: DeleteGuardError.emptySelection)
                }
            }
        }
    }
}

/// Coordinates dry-run, audit log, guard validation, and PhotoKit deletion.
public final class DeletionCoordinator: DeletionCoordinating {
    private let guardService: DeleteGuardServicing
    private let auditLogStore: AuditLogStoring
    private let photoLibraryDeleter: PhotoLibraryDeleting
    private var candidatesByPlan: [UUID: [DeletionCandidate]] = [:]
    private let lock = NSLock()

    public init(
        guardService: DeleteGuardServicing,
        auditLogStore: AuditLogStoring,
        photoLibraryDeleter: PhotoLibraryDeleting = PhotoKitPhotoLibraryDeleter()
    ) {
        self.guardService = guardService
        self.auditLogStore = auditLogStore
        self.photoLibraryDeleter = photoLibraryDeleter
    }

    public func makeDryRunPlan(from candidates: [DeletionCandidate]) async throws -> DeletionPlan {
        guard !candidates.isEmpty else { throw DeleteGuardError.emptySelection }
        let plan = DeletionPlan(
            dryRun: true,
            candidateIDs: candidates.map { $0.asset.localIdentifier },
            estimatedReclaimableBytes: candidates.reduce(0) { $0 + $1.estimatedBytes },
            requestedFromForeground: true
        )
        setCandidates(candidates, for: plan.id)
        try auditLogStore.append(makeAuditEvent(plan: plan, candidates: candidates, type: .dryRunCreated, result: "已 dry-run"))
        return plan
    }

    // TODO: DOUBLE_CHECK_REQUIRED
    // TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
    // TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
    // TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
    public func executeDeletion(plan: DeletionPlan) async throws {
        let candidates = getCandidates(for: plan.id)
        try preflightValidate(plan: plan, candidates: candidates)

        let assetIDs = candidates.map { $0.asset.localIdentifier }
        var executablePlan = plan

        do {
            try auditLogStore.append(makeAuditEvent(
                plan: executablePlan,
                candidates: candidates,
                type: .preparedForSystemDeletion,
                result: "已確認會移到 Apple 照片的最近刪除"
            ))
            executablePlan.auditLogWritten = true
        } catch {
            throw DeleteGuardError.auditLogWriteFailed
        }

        // Backend guard runs again immediately before PhotoKit deletion.
        try guardService.validate(plan: executablePlan, candidates: candidates)

        // TODO: DOUBLE_CHECK_REQUIRED
        // TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
        // TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
        // TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
        try await photoLibraryDeleter.deleteAssets(withLocalIdentifiers: assetIDs)

        try auditLogStore.append(makeAuditEvent(
            plan: executablePlan,
            candidates: candidates,
            type: .deleted,
            result: "已移到 Apple 照片的最近刪除"
        ))
    }

    private func preflightValidate(plan: DeletionPlan, candidates: [DeletionCandidate]) throws {
        guard !candidates.isEmpty else { throw DeleteGuardError.emptySelection }
        guard plan.dryRun == false else { throw DeleteGuardError.dryRunOnly }
        guard plan.firstConfirmed else { throw DeleteGuardError.firstConfirmationMissing }
        guard plan.secondConfirmed else { throw DeleteGuardError.secondConfirmationMissing }
        guard plan.requestedFromForeground else { throw DeleteGuardError.foregroundOnlyRequired }
        for candidate in candidates {
            let passesFourAxis = candidate.informationValue?.passesFourAxisGate == true
            guard passesFourAxis || candidate.userExplicitlyIncluded else {
                throw DeleteGuardError.fourAxisGateFailed(assetID: candidate.asset.localIdentifier)
            }
        }
    }

    private func makeAuditEvent(plan: DeletionPlan, candidates: [DeletionCandidate], type: AuditEventType, result: String) -> AuditEvent {
        let statuses = Dictionary(uniqueKeysWithValues: candidates.map { ($0.asset.localIdentifier, $0.backupStatus) })
        return AuditEvent(
            batchID: plan.id,
            eventType: type,
            candidateIDs: candidates.map { $0.asset.localIdentifier },
            reasonStrings: candidates.flatMap(\.reasons),
            backupStatuses: statuses,
            userConfirmState: "first=\(plan.firstConfirmed),second=\(plan.secondConfirmed),dryRun=\(plan.dryRun)",
            estimatedBytes: plan.estimatedReclaimableBytes,
            result: result
        )
    }

    private func setCandidates(_ candidates: [DeletionCandidate], for id: UUID) {
        lock.lock()
        candidatesByPlan[id] = candidates
        lock.unlock()
    }

    private func getCandidates(for id: UUID) -> [DeletionCandidate] {
        lock.lock()
        defer { lock.unlock() }
        return candidatesByPlan[id] ?? []
    }
}
