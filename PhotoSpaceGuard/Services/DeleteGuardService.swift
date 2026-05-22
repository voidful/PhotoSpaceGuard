import Foundation

public enum DeleteGuardError: Error, Equatable, LocalizedError {
    case dryRunOnly
    case firstConfirmationMissing
    case secondConfirmationMissing
    case systemRecentlyDeletedNoticeMissing
    case auditLogWriteFailed
    case emptySelection
    case foregroundOnlyRequired
    case fourAxisGateFailed(assetID: String)
    case protectedCandidateRequiresPerItemConfirmation(assetID: String)

    public var errorDescription: String? {
        switch self {
        case .dryRunOnly: return "dryRun=true，不可執行刪除"
        case .firstConfirmationMissing: return "缺少第一次人工確認"
        case .secondConfirmationMissing: return "缺少第二次人工確認"
        case .systemRecentlyDeletedNoticeMissing: return "尚未提示系統最近刪除還原方式"
        case .auditLogWriteFailed: return "操作日誌寫入未完成"
        case .emptySelection: return "沒有可刪除項目"
        case .foregroundOnlyRequired: return "刪除只能從前景 UI 流程啟動"
        case .fourAxisGateFailed(let assetID): return "項目 \(assetID) 未通過四軸決策，不可刪除"
        case .protectedCandidateRequiresPerItemConfirmation(let assetID):
            return "高風險項目 \(assetID) 尚未逐項確認"
        }
    }
}

public protocol DeleteGuardServicing {
    func validate(plan: DeletionPlan, candidates: [DeletionCandidate]) throws
}

/// Backend guard for every deletion attempt.
public final class DeleteGuardService: DeleteGuardServicing {
    public init() {}

    // TODO: DOUBLE_CHECK_REQUIRED
    // TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
    // TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
    // TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
    public func validate(plan: DeletionPlan, candidates: [DeletionCandidate]) throws {
        guard !candidates.isEmpty else { throw DeleteGuardError.emptySelection }
        guard plan.dryRun == false else { throw DeleteGuardError.dryRunOnly }
        guard plan.firstConfirmed else { throw DeleteGuardError.firstConfirmationMissing }
        guard plan.secondConfirmed else { throw DeleteGuardError.secondConfirmationMissing }
        guard plan.requestedFromForeground else { throw DeleteGuardError.foregroundOnlyRequired }
        // External backup verification is now an optional signal. The app only moves items to
        // Apple Photos' Recently Deleted area; it does not permanently delete assets.
        for candidate in candidates {
            let passesFourAxis = candidate.informationValue?.passesFourAxisGate == true
            guard passesFourAxis || candidate.userExplicitlyIncluded else {
                throw DeleteGuardError.fourAxisGateFailed(assetID: candidate.asset.localIdentifier)
            }
        }
        for candidate in candidates {
            let protectedFlags: Set<DeletionRiskFlag> = [.sensitive, .favorite, .edited, .unique]
            if !Set(candidate.riskFlags).isDisjoint(with: protectedFlags),
               candidate.userExplicitlyIncluded == false {
                throw DeleteGuardError.protectedCandidateRequiresPerItemConfirmation(assetID: candidate.asset.localIdentifier)
            }
        }
        guard plan.systemRecentlyDeletedNoticeShown else {
            throw DeleteGuardError.systemRecentlyDeletedNoticeMissing
        }
        guard plan.auditLogWritten else { throw DeleteGuardError.auditLogWriteFailed }
    }
}
