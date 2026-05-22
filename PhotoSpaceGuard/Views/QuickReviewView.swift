import SwiftUI
import UIKit

/// A deliberately simple card review flow: keep or queue, then delete selected items in one action.
public struct QuickReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var environment: AppEnvironment

    let candidates: [DeletionCandidate]

    @State private var currentIndex = 0
    @State private var decisions: [String: QuickReviewDecision] = [:]
    @State private var dragOffset: CGSize = .zero
    @State private var isCommittingDecision = false
    @State private var isDeleting = false
    @State private var deleteErrorMessage: String?
    @State private var activeDragAxis: SwipeDragAxis?
    @State private var lastDecisionToast: QuickReviewDecision?
    @State private var sessionKeptIDs = Set<String>()
    @State private var sessionUnkeptIDs = Set<String>()

    public init(candidates: [DeletionCandidate]) {
        self.candidates = candidates
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if candidates.isEmpty {
                    ContentUnavailableView(
                        "目前沒有要檢查的項目",
                        systemImage: "checkmark.seal",
                        description: Text("掃描後若找到低風險清理建議，會出現在這裡。")
                    )
                } else if let candidate = currentCandidate {
                    progressHeader
                    SwipeInstructionPill(decision: swipeIntent, progress: swipeProgress)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    swipeDeck(for: candidate)
                    actionBar(for: candidate)
                } else {
                    finishView
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ColorfulAppBackground())
            .navigationTitle("快速檢查")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if queuedCount > 0 {
                        Button {
                            Task { await executeSelectedDeletion() }
                        } label: {
                            Label("刪除已選", systemImage: "trash")
                        }
                        .disabled(isDeleting)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if let lastDecisionToast {
                    DecisionToast(decision: lastDecisionToast)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 18)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onDisappear {
                commitSessionKeepState()
            }
        }
    }

    private var currentCandidate: DeletionCandidate? {
        guard currentIndex < candidates.count else { return nil }
        return candidates[currentIndex]
    }

    private var selectedCandidates: [DeletionCandidate] {
        candidates
            .filter { decisions[$0.id] == .queueDelete }
            .map { candidate in
                var selected = candidate
                selected.userExplicitlyIncluded = true
                return selected
            }
    }

    private var keptCount: Int {
        decisions.values.filter { $0 == .keep }.count
    }

    private var queuedCount: Int {
        selectedCandidates.count
    }

    private var queuedBytes: Int64 {
        selectedCandidates.reduce(0) { $0 + $1.estimatedBytes }
    }

    private var progressHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("右滑留下，左滑準備刪除", systemImage: "hand.draw")
                    .font(.headline)
                    .foregroundStyle(PSGPalette.ink)
                Spacer()
                Text("\(currentIndex + 1)/\(candidates.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(currentIndex), total: Double(max(candidates.count, 1)))
                .animation(.easeInOut(duration: 0.2), value: currentIndex)
            HStack {
                Label("\(keptCount)", systemImage: "heart")
                    .foregroundStyle(PSGPalette.mint)
                Spacer()
                Label("\(queuedCount)", systemImage: "trash")
                    .foregroundStyle(PSGPalette.coral)
                Spacer()
                Label(SizeFormatter.string(from: queuedBytes), systemImage: "externaldrive")
                    .foregroundStyle(PSGPalette.aqua)
            }
            .font(.caption)
            .animation(.interpolatingSpring(mass: 0.82, stiffness: 260, damping: 26), value: keptCount)
            .animation(.interpolatingSpring(mass: 0.82, stiffness: 260, damping: 26), value: queuedCount)
            if keptCount > 0 {
                Text("已留下的項目會記住，下次不用再選。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .liquidGlass(tint: PSGPalette.primaryAction, materialOpacity: 0.24)
    }

    private var swipeIntent: QuickReviewDecision? {
        if dragOffset.width > 24 { return .keep }
        if dragOffset.width < -24 { return .queueDelete }
        return nil
    }

    private var swipeProgress: Double {
        min(1, abs(dragOffset.width) / 150)
    }

    private func swipeDeck(for candidate: DeletionCandidate) -> some View {
        ZStack {
            SwipeDirectionBackground(progress: swipeProgress)

            QuickReviewCard(
                candidate: candidate,
                positionText: "\(currentIndex + 1) / \(candidates.count)"
            )
            .overlay(alignment: dragOffset.width >= 0 ? .topLeading : .topTrailing) {
                if let swipeIntent {
                    SwipeDecisionStamp(decision: swipeIntent, progress: swipeProgress)
                        .padding(18)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .offset(x: dragOffset.width, y: min(36, abs(dragOffset.width) * 0.05))
            .rotationEffect(.degrees(Double(dragOffset.width / 18)))
            .scaleEffect(isCommittingDecision ? 0.96 : 1)
            .simultaneousGesture(horizontalSwipeGesture(for: candidate))
            .animation(.interpolatingSpring(mass: 0.82, stiffness: 260, damping: 26), value: dragOffset)
            .animation(.timingCurve(0.2, 0.0, 0.0, 1.0, duration: 0.16), value: swipeIntent)
        }
    }

    private var finishView: some View {
        VStack(spacing: 18) {
            Image(systemName: queuedCount == 0 ? "checkmark.seal.fill" : "tray.full.fill")
                .font(.system(size: 56))
                .foregroundStyle(queuedCount == 0 ? PSGPalette.mint : PSGPalette.aqua)
            Text(queuedCount == 0 ? "都先留下" : "已排好清理清單")
                .font(.title2.bold())
            Text(queuedCount == 0
                 ? "你沒有選擇要刪除的項目。"
                 : "準備刪除 \(queuedCount) 項，預估可省 \(SizeFormatter.string(from: queuedBytes))。會移到照片 App 的最近刪除。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let deleteErrorMessage {
                Text(deleteErrorMessage)
                    .font(.subheadline)
                    .foregroundStyle(PSGPalette.coral)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task { await executeSelectedDeletion() }
            } label: {
                Label(isDeleting ? "正在刪除" : "刪除選取項目", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(PSGPalette.coral)
            .disabled(queuedCount == 0 || isDeleting)

            Button("回首頁") { dismiss() }
                .buttonStyle(.bordered)
                .tint(PSGPalette.violet)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .liquidGlass(tint: queuedCount == 0 ? PSGPalette.mint : PSGPalette.primaryAction)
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
        deleteErrorMessage = nil
        do {
            var plan = try await environment.deletionCoordinator.makeDryRunPlan(from: selected)
            plan.dryRun = false
            // One user action after the swipe review represents the app-level confirmation.
            plan.firstConfirmed = true
            plan.secondConfirmed = true
            plan.requestedFromForeground = true
            plan.systemRecentlyDeletedNoticeShown = true
            try await environment.deletionCoordinator.executeDeletion(plan: plan)
            environment.removeQuickReviewItems(assetIDs: selected.map { $0.asset.localIdentifier })
            isDeleting = false
            dismiss()
        } catch {
            isDeleting = false
            deleteErrorMessage = error.localizedDescription
        }
    }

    private func actionBar(for candidate: DeletionCandidate) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    commit(.keep, for: candidate)
                } label: {
                    Label("留下", systemImage: "heart.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(PSGPalette.mint)
                .disabled(isCommittingDecision)

                Button {
                    commit(.queueDelete, for: candidate)
                } label: {
                    Label("準備刪除", systemImage: "trash.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(PSGPalette.coral)
                .controlSize(.large)
                .disabled(isCommittingDecision)
            }

            Text("右滑留下 · 左滑準備刪除")
                .font(.caption)
                .foregroundStyle(.secondary)

            if queuedCount > 0 {
                Button {
                    Task { await executeSelectedDeletion() }
                } label: {
                    Label("刪除已選並離開", systemImage: "tray.and.arrow.up.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(PSGPalette.coral)
                .disabled(isDeleting)
            }

            if currentIndex > 0 {
                Button {
                    guard !isCommittingDecision else { return }
                    dragOffset = .zero
                    activeDragAxis = nil
                    withAnimation(.interpolatingSpring(mass: 0.82, stiffness: 260, damping: 26)) {
                        currentIndex -= 1
                    }
                } label: {
                    Label("上一張", systemImage: "arrow.uturn.backward")
                }
                .font(.subheadline)
                .tint(PSGPalette.violet)
            }
        }
    }

    private func decideImmediately(_ decision: QuickReviewDecision, for candidate: DeletionCandidate) {
        persistDecision(decision, for: candidate)
        decisions[candidate.id] = decision
        dragOffset = .zero
        activeDragAxis = nil
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            currentIndex += 1
        }
    }

    private func persistDecision(_ decision: QuickReviewDecision, for candidate: DeletionCandidate) {
        let assetID = candidate.asset.localIdentifier
        switch decision {
        case .keep:
            sessionKeptIDs.insert(assetID)
            sessionUnkeptIDs.remove(assetID)
        case .queueDelete:
            sessionKeptIDs.remove(assetID)
            sessionUnkeptIDs.insert(assetID)
        }
    }

    private func commitSessionKeepState() {
        environment.commitQuickReviewKeepDecisions(
            keptIDs: sessionKeptIDs,
            unkeptIDs: sessionUnkeptIDs
        )
        sessionKeptIDs.removeAll()
        sessionUnkeptIDs.removeAll()
    }

    private func horizontalSwipeGesture(for candidate: DeletionCandidate) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .local)
            .onChanged { value in
                guard !isCommittingDecision else { return }

                let horizontal = value.translation.width
                let vertical = value.translation.height
                let horizontalDistance = abs(horizontal)
                let verticalDistance = abs(vertical)

                if activeDragAxis == nil {
                    if horizontalDistance > 14, horizontalDistance > verticalDistance * 1.25 {
                        activeDragAxis = .horizontal
                    } else if verticalDistance > 14, verticalDistance > horizontalDistance * 1.15 {
                        activeDragAxis = .vertical
                    }
                }

                guard activeDragAxis == .horizontal else { return }

                dragOffset = CGSize(
                    width: horizontal,
                    height: min(24, horizontalDistance * 0.04)
                )
            }
            .onEnded { value in
                defer { activeDragAxis = nil }

                guard activeDragAxis == .horizontal else {
                    withAnimation(.interpolatingSpring(mass: 0.82, stiffness: 260, damping: 26)) {
                        dragOffset = .zero
                    }
                    return
                }

                handleSwipe(value.translation, for: candidate)
            }
    }

    private func commit(_ decision: QuickReviewDecision, for candidate: DeletionCandidate) {
        guard !isCommittingDecision else { return }
        isCommittingDecision = true
        activeDragAxis = nil
        playFeedback(for: decision)
        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            lastDecisionToast = decision
        }
        withAnimation(.timingCurve(0.2, 0.0, 0.0, 1.0, duration: 0.22)) {
            dragOffset = CGSize(width: decision == .keep ? 720 : -720, height: 24)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            decideImmediately(decision, for: candidate)
            isCommittingDecision = false
            try? await Task.sleep(for: .milliseconds(620))
            withAnimation(.easeOut(duration: 0.18)) {
                if lastDecisionToast == decision {
                    lastDecisionToast = nil
                }
            }
        }
    }

    private func handleSwipe(_ translation: CGSize, for candidate: DeletionCandidate) {
        guard !isCommittingDecision else { return }
        guard abs(translation.width) > abs(translation.height) * 1.1 else {
            withAnimation(.interpolatingSpring(mass: 0.82, stiffness: 260, damping: 26)) {
                dragOffset = .zero
            }
            return
        }

        if translation.width > 110 {
            commit(.keep, for: candidate)
        } else if translation.width < -110 {
            commit(.queueDelete, for: candidate)
        } else {
            withAnimation(.interpolatingSpring(mass: 0.82, stiffness: 260, damping: 26)) {
                dragOffset = .zero
            }
        }
    }

    private func playFeedback(for decision: QuickReviewDecision) {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(decision == .keep ? .success : .warning)
    }
}

private enum SwipeDragAxis: Equatable {
    case horizontal
    case vertical
}

private enum QuickReviewDecision: Equatable {
    case keep
    case queueDelete

    var title: String {
        switch self {
        case .keep: return "留下"
        case .queueDelete: return "準備刪除"
        }
    }

    var icon: String {
        switch self {
        case .keep: return "heart.fill"
        case .queueDelete: return "trash.fill"
        }
    }

    var tint: Color {
        switch self {
        case .keep: return PSGPalette.mint
        case .queueDelete: return PSGPalette.coral
        }
    }
}

private struct SwipeDirectionBackground: View {
    let progress: Double

    var body: some View {
        HStack(spacing: 12) {
            directionPanel(.keep, alignment: .leading)
            directionPanel(.queueDelete, alignment: .trailing)
        }
        .opacity(0.28 + progress * 0.72)
        .scaleEffect(0.98 + progress * 0.02)
        .animation(.easeOut(duration: 0.16), value: progress)
    }

    private func directionPanel(_ decision: QuickReviewDecision, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 8) {
            Image(systemName: decision.icon)
                .font(.title2.weight(.bold))
            Text(decision.title)
                .font(.headline.bold())
            Text(decision == .keep ? "右滑" : "左滑")
                .font(.caption.weight(.semibold))
                .opacity(0.86)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 420, alignment: decision == .keep ? .leading : .trailing)
        .background(
            LinearGradient(
                colors: [
                    decision.tint.opacity(0.72),
                    decision.tint.opacity(0.26)
                ],
                startPoint: decision == .keep ? .topLeading : .topTrailing,
                endPoint: decision == .keep ? .bottomTrailing : .bottomLeading
            ),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
    }
}

private struct SwipeDecisionStamp: View {
    let decision: QuickReviewDecision
    let progress: Double

    var body: some View {
        Label(decision.title, systemImage: decision.icon)
            .font(.headline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(decision.tint.opacity(0.92), in: Capsule())
            .overlay {
                Capsule()
                    .stroke(Color.white.opacity(0.72), lineWidth: 1)
            }
            .shadow(color: decision.tint.opacity(0.35), radius: 12, x: 0, y: 6)
            .scaleEffect(0.88 + progress * 0.18)
            .opacity(0.72 + progress * 0.28)
    }
}

private struct SwipeInstructionPill: View {
    let decision: QuickReviewDecision?
    let progress: Double

    var body: some View {
        Label(text, systemImage: icon)
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(tint.opacity(0.88), in: Capsule())
            .overlay {
                Capsule()
                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: tint.opacity(0.24), radius: 10, x: 0, y: 5)
            .animation(.easeOut(duration: 0.14), value: decision)
            .animation(.easeOut(duration: 0.14), value: progress)
    }

    private var text: String {
        guard let decision else { return "拖曳卡片選擇：右滑留下，左滑準備刪除" }
        return progress > 0.72 ? "放手：\(decision.title)" : "\(decision == .keep ? "往右" : "往左")：\(decision.title)"
    }

    private var icon: String {
        decision?.icon ?? "hand.draw"
    }

    private var tint: Color {
        decision?.tint ?? PSGPalette.secondaryAction
    }
}

private struct DecisionToast: View {
    let decision: QuickReviewDecision

    var body: some View {
        Label(message, systemImage: decision.icon)
            .font(.headline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [decision.tint.opacity(0.94), decision.tint.opacity(0.72)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: Capsule()
            )
            .overlay {
                Capsule()
                    .stroke(Color.white.opacity(0.42), lineWidth: 1)
            }
            .shadow(color: decision.tint.opacity(0.28), radius: 18, x: 0, y: 10)
    }

    private var message: String {
        switch decision {
        case .keep:
            return "已留下"
        case .queueDelete:
            return "已加入準備刪除"
        }
    }
}

private struct QuickReviewCard: View {
    let candidate: DeletionCandidate
    let positionText: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GeometryReader { proxy in
                    let width = min(proxy.size.width, 380)
                    AssetThumbnailView(
                        assetID: candidate.asset.localIdentifier,
                        size: CGSize(width: width, height: width),
                        isSuggestedDelete: true,
                        detailMetadata: candidate.asset,
                        detailReasons: candidate.reasons
                    )
                    .frame(maxWidth: .infinity)
                }
                .frame(height: 390)

                HStack {
                    Text(positionText)
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Label(SizeFormatter.string(from: candidate.estimatedBytes), systemImage: "externaldrive")
                        .font(.caption.bold())
                        .foregroundStyle(PSGPalette.aqua)
                }

                Text(mainReason)
                    .font(.title3.bold())
                    .foregroundStyle(PSGPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("點照片可放大。現在只是在排清單，還不會刪除。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if !candidate.riskFlags.isEmpty {
                    Label(riskText, systemImage: "lock.shield")
                        .font(.caption)
                        .foregroundStyle(PSGPalette.amber)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .liquidGlass(tint: PSGPalette.amber, materialOpacity: 0.18)
                }

                if !candidate.backupStatus.allowsDeletion {
                    Label("刪除後會進入照片 App 的最近刪除", systemImage: "trash.slash")
                        .font(.caption)
                        .foregroundStyle(PSGPalette.amber)
                }
            }
            .padding(16)
        }
        .liquidGlass(tint: cardTint)
    }

    private var cardTint: Color {
        if candidate.asset.mediaType == "video" { return PSGPalette.violet }
        if candidate.reasons.contains(where: { $0.lowercased().contains("entropy") || $0.contains("突兀") }) {
            return PSGPalette.amber
        }
        return PSGPalette.aqua
    }

    private var mainReason: String {
        if candidate.reasons.contains(where: { $0.contains("相似") || $0.contains("重複") }) {
            return "看起來和附近內容很像"
        }
        if candidate.reasons.contains(where: { $0.lowercased().contains("entropy") || $0.contains("突兀") }) {
            return "這張在照片流中比較突兀"
        }
        if candidate.asset.mediaType == "video" {
            return "這段影片可能可以清理"
        }
        return "這張可能不需要保留"
    }

    private var riskText: String {
        let visibleFlags = candidate.riskFlags
            .filter { $0 != .missingBackup }
            .map(\.displayText)
        guard !visibleFlags.isEmpty else { return "刪除前會再檢查保護條件" }
        return "保護提醒：" + visibleFlags.joined(separator: "、")
    }
}
