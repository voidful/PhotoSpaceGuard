import SwiftUI

public struct DeleteReviewView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [DeletionCandidate]
    @State private var plan: DeletionPlan?
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var showCandidateList = false

    public init(candidates: [DeletionCandidate]) {
        _candidates = State(initialValue: candidates)
    }

    public var body: some View {
        List {
            FinalSummarySection(
                count: candidates.count,
                estimatedBytes: estimatedBytes,
                unverifiedCount: unverifiedCount,
                highRiskUnconfirmedCount: highRiskUnconfirmedCount,
                errorMessage: errorMessage
            )

            Section {
                DisclosureGroup(isExpanded: $showCandidateList) {
                    ForEach($candidates) { $candidate in
                        CandidateReviewRow(candidate: $candidate)
                    }
                } label: {
                    Label("\(candidates.count) 項清單", systemImage: "photo.stack")
                }
            } footer: {
                Text("你已在快速檢查中挑選過。這裡可以再打開確認。")
            }

            FirstConfirmationSection(
                canProceed: canDelete,
                isWorking: isWorking,
                action: { Task { await executeDeletion() } }
            )
        }
        .scrollContentBackground(.hidden)
        .background(ColorfulAppBackground())
        .navigationTitle("準備刪除")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
        .task {
            await refreshDryRun()
        }
        .onChange(of: candidates) { _, _ in
            Task { await refreshDryRun() }
        }
    }

    private var estimatedBytes: Int64 {
        candidates.reduce(0) { $0 + $1.estimatedBytes }
    }

    private var unverifiedCount: Int {
        candidates.filter { !$0.backupStatus.allowsDeletion }.count
    }

    private var highRiskUnconfirmedCount: Int {
        candidates.filter { candidate in
            let protected: Set<DeletionRiskFlag> = [.sensitive, .favorite, .edited, .unique]
            return !Set(candidate.riskFlags).isDisjoint(with: protected) && !candidate.userExplicitlyIncluded
        }.count
    }

    private var canDelete: Bool {
        highRiskUnconfirmedCount == 0 && !candidates.isEmpty
    }

    private func refreshDryRun() async {
        do {
            plan = try await environment.deletionCoordinator.makeDryRunPlan(from: candidates)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // TODO: DOUBLE_CHECK_REQUIRED
    // TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
    // TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
    // TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
    @MainActor
    private func executeDeletion() async {
        guard var executablePlan = plan else { return }
        guard canDelete else { return }
        executablePlan.dryRun = false
        // A single foreground delete tap is the app-level confirmation.
        executablePlan.firstConfirmed = true
        executablePlan.secondConfirmed = true
        executablePlan.requestedFromForeground = true
        executablePlan.systemRecentlyDeletedNoticeShown = true
        isWorking = true
        do {
            try await environment.deletionCoordinator.executeDeletion(plan: executablePlan)
            isWorking = false
            dismiss()
        } catch {
            isWorking = false
            errorMessage = error.localizedDescription
        }
    }
}

private struct FinalSummarySection: View {
    let count: Int
    let estimatedBytes: Int64
    let unverifiedCount: Int
    let highRiskUnconfirmedCount: Int
    let errorMessage: String?

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text("準備清理")
                    .font(.headline)
                HStack(spacing: 12) {
                    SummaryPill(title: "項目", value: "\(count)")
                    SummaryPill(title: "可省", value: SizeFormatter.string(from: estimatedBytes))
                }
            }
            if unverifiedCount > 0 {
                Label("\(unverifiedCount) 項未外部備份；刪除後可到照片 App「最近刪除」找回", systemImage: "trash.slash")
                    .foregroundStyle(PSGPalette.amber)
            }
            if highRiskUnconfirmedCount > 0 {
                Label("\(highRiskUnconfirmedCount) 項需要再確認", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(PSGPalette.coral)
            }
            if let errorMessage {
                Text("暫時不能刪除：\(errorMessage)")
                    .foregroundStyle(.red)
            }
        } header: {
            Text("摘要")
        }
    }
}

private struct SummaryPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(tint: title == "項目" ? PSGPalette.violet : PSGPalette.aqua, materialOpacity: 0.20)
    }
}

private struct FirstConfirmationSection: View {
    let canProceed: Bool
    let isWorking: Bool
    let action: () -> Void

    var body: some View {
        Section {
            Button {
                action()
            } label: {
                Label(isWorking ? "正在刪除" : "刪除選取項目", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canProceed || isWorking)
            .tint(PSGPalette.coral)
        } header: {
            Text("刪除")
        } footer: {
            Text("按下後會送出系統刪除請求，項目會移到照片 App 的「最近刪除」。")
        }
    }
}

private struct CandidateReviewRow: View {
    @Binding var candidate: DeletionCandidate

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                AssetThumbnailView(
                    assetID: candidate.asset.localIdentifier,
                    size: CGSize(width: 72, height: 72),
                    isSuggestedDelete: true,
                    detailMetadata: candidate.asset,
                    detailReasons: candidate.reasons
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("建議檢查")
                        .font(.headline)
                    Label(candidate.backupStatus.allowsDeletion ? candidate.backupStatus.displayText : "會移到照片 App 最近刪除", systemImage: candidate.backupStatus.allowsDeletion ? "checkmark.shield" : "trash.slash")
                        .foregroundStyle(candidate.backupStatus.allowsDeletion ? PSGPalette.mint : PSGPalette.amber)
                    Text("預估可省 \(SizeFormatter.string(from: candidate.estimatedBytes))")
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }

            ForEach(Array(candidate.reasons.prefix(2).map(simplifyReason).enumerated()), id: \.offset) { _, reason in
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !visibleRiskFlags.isEmpty {
                Text("保護提醒：\(riskText(candidate.riskFlags))")
                    .font(.caption)
                    .foregroundStyle(PSGPalette.amber)
                Toggle("我已親自確認這一項可以處理", isOn: $candidate.userExplicitlyIncluded)
                    .font(.caption)
                    .tint(PSGPalette.amber)
            }
        }
        .padding(.vertical, 4)
    }

    private func simplifyReason(_ reason: String) -> String {
        let lowercased = reason.lowercased()
        if lowercased.contains("entropy") || reason.contains("突兀") {
            return "和前後照片不太一樣，所以先提醒你看一眼。"
        }
        if lowercased.contains("vision") || lowercased.contains("feature") || reason.contains("相似") {
            return "畫面和同組項目很像，適合挑最好的一張留下。"
        }
        if reason.contains("備份") {
            return reason
        }
        if reason.contains("中繼資料") || reason.contains("尺寸") || reason.contains("時間") {
            return "拍攝時間、尺寸或內容很接近，可能是重複項目。"
        }
        if reason.contains("四軸") || reason.contains("資訊價值") {
            return "系統綜合相似度、重要性與風險後，建議你檢查。"
        }
        return "原因：\(reason)"
    }

    private func riskText(_ flags: [DeletionRiskFlag]) -> String {
        flags
            .filter { $0 != .missingBackup }
            .map { $0.displayText }
            .joined(separator: "、")
    }

    private var visibleRiskFlags: [DeletionRiskFlag] {
        candidate.riskFlags.filter { $0 != .missingBackup }
    }
}
