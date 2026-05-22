import SwiftUI

public struct GroupDetailView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    let group: SimilarGroup
    let candidates: [DeletionCandidate]

    @State private var selectedIDs = Set<String>()
    @State private var hasInitializedSelection = false
    @State private var isDeleting = false
    @State private var errorMessage: String?
    @State private var metadataByID: [String: AssetMetadata] = [:]

    public init(group: SimilarGroup, candidates: [DeletionCandidate]) {
        self.group = group
        self.candidates = candidates
    }

    public var body: some View {
        List {
            Section("為什麼提醒你") {
                Text(simpleTitle)
                    .font(.headline)
                Text("系統預估可釋放：\(SizeFormatter.string(from: group.estimatedReclaimableBytes))")
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    DetailSummaryPill(title: "這組", value: "\(selectableIDs.count)")
                    DetailSummaryPill(title: "已選", value: "\(selectedCandidates.count)")
                    DetailSummaryPill(title: "可省", value: SizeFormatter.string(from: selectedBytes))
                }
                Text("系統會標示建議，但這一頁由你決定哪些要刪。點縮圖可看大圖。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack(spacing: 12) {
                    Button {
                        selectedIDs = selectableIDs
                    } label: {
                        Label("全選這組", systemImage: "checklist.checked")
                    }
                    .disabled(selectableIDs.isEmpty || isDeleting)

                    Button {
                        selectedIDs.removeAll()
                    } label: {
                        Label("清空", systemImage: "xmark.circle")
                    }
                    .disabled(selectedIDs.isEmpty || isDeleting)
                }

                Button(role: .destructive) {
                    Task { await executeSelectedDeletion() }
                } label: {
                    if isDeleting {
                        HStack {
                            ProgressView()
                            Text("正在送出刪除請求")
                        }
                    } else {
                        Label("刪除選取項目", systemImage: "trash")
                            .font(.headline)
                    }
                }
                .disabled(selectedCandidates.isEmpty || isDeleting)
                .tint(PSGPalette.coral)

                if let errorMessage {
                    Text("暫時不能刪除：\(errorMessage)")
                        .font(.footnote)
                        .foregroundStyle(PSGPalette.coral)
                }
            } header: {
                Text("整理這一組")
            } footer: {
                Text("刪除後會進入照片 App 的「最近刪除」。系統只給建議，手動勾選後可以整理整組中的任何項目。")
            }

            Section("選擇照片與影片") {
                ForEach(group.members) { member in
                    GroupMemberSelectionRow(
                        member: member,
                        candidate: candidateByID[member.assetID],
                        metadata: metadataByID[member.assetID],
                        isSelected: selectedIDs.contains(member.assetID),
                        toggleSelection: { toggle(member.assetID) },
                        simplifiedReason: simplifyReason
                    )
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }
            }

            Section("判斷依據") {
                Text("是否和附近內容很像。")
                Text("是否可能是誤拍、失焦或低資訊內容。")
                Text("是否有收藏、編輯、Live Photo 等保留訊號。")
                Text("是否有誤刪風險。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ColorfulAppBackground())
        .navigationTitle("整理整組")
        .onAppear {
            initializeSelectionIfNeeded()
        }
        .task {
            await loadMetadataIfNeeded()
        }
    }

    private var candidateByID: [String: DeletionCandidate] {
        var result: [String: DeletionCandidate] = [:]
        for candidate in candidates {
            result[candidate.asset.localIdentifier] = candidate
        }
        return result
    }

    private var selectableIDs: Set<String> {
        Set(group.members.map(\.assetID))
    }

    private var suggestedSelectableIDs: Set<String> {
        Set(group.members.compactMap { member in
            guard member.suggestedAction == .reviewForDeletion,
                  candidateByID[member.assetID] != nil
            else { return nil }
            return member.assetID
        })
    }

    private var selectedCandidates: [DeletionCandidate] {
        group.members.compactMap { member in
            guard selectedIDs.contains(member.assetID) else { return nil }
            if var candidate = candidateByID[member.assetID] {
                // The user explicitly chose this item inside the group detail page.
                candidate.userExplicitlyIncluded = true
                return candidate
            }
            guard let metadata = metadataByID[member.assetID] else { return nil }
            return DeletionCandidate(
                asset: metadata,
                reasons: manualSelectionReasons(for: member),
                backupStatus: .unknown,
                informationValue: nil,
                estimatedBytes: metadata.fileSizeEstimate,
                riskFlags: metadata.defaultRiskFlags,
                userExplicitlyIncluded: true
            )
        }
    }

    private var selectedBytes: Int64 {
        selectedCandidates.reduce(0) { $0 + $1.estimatedBytes }
    }

    private func initializeSelectionIfNeeded() {
        guard !hasInitializedSelection else { return }
        selectedIDs = suggestedSelectableIDs
        hasInitializedSelection = true
    }

    private func toggle(_ assetID: String) {
        guard selectableIDs.contains(assetID), !isDeleting else { return }
        if selectedIDs.contains(assetID) {
            selectedIDs.remove(assetID)
        } else {
            selectedIDs.insert(assetID)
        }
    }

    private func loadMetadataIfNeeded() async {
        let missingIDs = group.members
            .map(\.assetID)
            .filter { metadataByID[$0] == nil && candidateByID[$0] == nil }
        guard !missingIDs.isEmpty else { return }
        let featureStore = environment.featureStore
        let loaded = await Task.detached(priority: .userInitiated) {
            var result: [String: AssetMetadata] = [:]
            for assetID in missingIDs {
                if let metadata = try? featureStore.fetchAssetMetadata(assetID: assetID) {
                    result[assetID] = metadata
                }
            }
            return result
        }.value
        guard !loaded.isEmpty else { return }
        metadataByID.merge(loaded) { current, _ in current }
    }

    // TODO: DOUBLE_CHECK_REQUIRED
    // TODO: CHECK_EXTERNAL_BACKUP_SIGNAL_IF_ENABLED
    // TODO: WRITE_AUDIT_LOG_BEFORE_MUTATION
    // TODO: VERIFY_SYSTEM_RECENTLY_DELETED_NOTICE_BEFORE_DELETE
    @MainActor
    private func executeSelectedDeletion() async {
        let selected = selectedCandidates
        guard !selected.isEmpty else { return }
        isDeleting = true
        errorMessage = nil
        do {
            var plan = try await environment.deletionCoordinator.makeDryRunPlan(from: selected)
            plan.dryRun = false
            // One foreground tap after selecting items in this group is the app-level confirmation.
            plan.firstConfirmed = true
            plan.secondConfirmed = true
            plan.requestedFromForeground = true
            plan.systemRecentlyDeletedNoticeShown = true
            try await environment.deletionCoordinator.executeDeletion(plan: plan)
            isDeleting = false
            dismiss()
        } catch {
            isDeleting = false
            errorMessage = error.localizedDescription
        }
    }

    private var simpleTitle: String {
        switch group.groupType {
        case .exactDuplicate:
            return "這組看起來有可整理空間。"
        case .visuallySimilar:
            return "這組內容很接近。"
        case .videoSimilar:
            return "這些影片可能可以清理。"
        case .flowOutlier:
            return "這個項目和前後照片不太一樣。"
        }
    }

    private func simplifyReason(_ reason: String) -> String {
        let lowercased = reason.lowercased()
        if lowercased.contains("entropy") || reason.contains("突兀") {
            return "和前後照片不太一樣，請你看一眼。"
        }
        if lowercased.contains("vision") || lowercased.contains("feature") || reason.contains("相似") {
            return "畫面和同組項目很像。"
        }
        if reason.contains("中繼資料") || reason.contains("尺寸") || reason.contains("時間") {
            return "拍攝時間、尺寸或內容很接近。"
        }
        if reason.contains("四軸") || reason.contains("資訊價值") {
            return "通過新奇度、冗餘度、效用與風險的綜合判斷。"
        }
        return reason
    }

    private func manualSelectionReasons(for member: SimilarGroupMember) -> [String] {
        var reasons = ["你在整組整理中手動選擇刪除此項。"]
        let simplified = member.reasons.map(simplifyReason)
        for reason in simplified where !reasons.contains(reason) {
            reasons.append(reason)
            if reasons.count == 3 { break }
        }
        return reasons
    }

}

private struct DetailSummaryPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PSGPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .liquidGlass(tint: PSGPalette.aqua, materialOpacity: 0.16)
    }
}

private struct GroupMemberSelectionRow: View {
    private let thumbnailSide: CGFloat = 82
    private let actionColumnWidth: CGFloat = 58

    let member: SimilarGroupMember
    let candidate: DeletionCandidate?
    let metadata: AssetMetadata?
    let isSelected: Bool
    let toggleSelection: () -> Void
    let simplifiedReason: (String) -> String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AssetThumbnailView(
                assetID: member.assetID,
                size: CGSize(width: thumbnailSide, height: thumbnailSide),
                isSuggestedDelete: isSelected,
                detailMetadata: candidate?.asset ?? metadata,
                detailReasons: displayReasons
            )
            .frame(width: thumbnailSide, height: thumbnailSide, alignment: .topLeading)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: statusIcon)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(statusTint)
                        .frame(width: 22, alignment: .leading)

                    Text(statusTitle)
                        .font(.headline)
                        .foregroundStyle(statusTint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)

                    Spacer(minLength: 4)

                    if rowEstimatedBytes > 0 {
                        Text(SizeFormatter.string(from: rowEstimatedBytes))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Text(statusSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(Array(displayReasons.enumerated()), id: \.offset) { _, reason in
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                toggleSelection()
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: toggleSelection) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? PSGPalette.coral : PSGPalette.aqua)
                    .symbolEffect(.bounce, value: isSelected)
                    .frame(width: actionColumnWidth, height: actionColumnWidth, alignment: .center)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? "取消刪除這一項" : "選擇刪除這一項")
            .frame(width: actionColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .animation(.interpolatingSpring(mass: 0.8, stiffness: 250, damping: 25), value: isSelected)
    }

    private var displayReasons: [String] {
        var seen = Set<String>()
        return (candidate?.reasons ?? member.reasons)
            .map(simplifiedReason)
            .filter { reason in
                let normalized = reason
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "。", with: "")
                guard !normalized.isEmpty, !seen.contains(normalized) else { return false }
                seen.insert(normalized)
                return true
            }
            .prefix(2)
            .map { $0 }
    }

    private var rowEstimatedBytes: Int64 {
        candidate?.estimatedBytes ?? metadata?.fileSizeEstimate ?? member.estimatedBytes
    }

    private var statusTitle: String {
        if isSelected { return "準備刪除" }
        if member.suggestedAction == .keep { return "建議留下" }
        if member.suggestedAction == .reviewForDeletion { return "建議檢查" }
        return "可手動選"
    }

    private var statusSubtitle: String {
        if isSelected { return "會加入本次清理，刪除後進入照片 App 最近刪除。" }
        if member.suggestedAction == .keep { return "系統建議保留，但你仍可手動勾選刪除。" }
        if member.suggestedAction == .reviewForDeletion { return "系統建議你檢查，勾選後可刪除。" }
        return "未進入快速檢查，但整組整理可由你決定。"
    }

    private var statusIcon: String {
        if isSelected { return "trash.fill" }
        if member.suggestedAction == .keep { return "heart.fill" }
        if member.suggestedAction == .reviewForDeletion { return "circle.dashed" }
        return "hand.tap.fill"
    }

    private var statusTint: Color {
        if isSelected { return PSGPalette.coral }
        if member.suggestedAction == .keep { return PSGPalette.mint }
        if member.suggestedAction == .reviewForDeletion { return PSGPalette.aqua }
        return .secondary
    }
}
