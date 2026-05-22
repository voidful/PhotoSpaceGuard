import SwiftUI

/// Home screen intentionally shaped like a point-and-shoot camera: one clear action, one clear result.
public struct DashboardView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme
    @State private var showUpgrade = false
    @State private var showQuickReview = false
    @State private var shouldAutoOpenReviewAfterScan = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero

                if environment.isScanning {
                    scanningCard
                } else {
                    resultCard
                }

                safetyStrip
            }
            .padding(20)
        }
        .background(ColorfulAppBackground())
        .navigationTitle("整理相簿")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                        .accessibilityLabel("設定")
                }
            }
        }
        .navigationDestination(isPresented: $showUpgrade) {
            PermissionUpgradeView()
        }
        .sheet(isPresented: $showQuickReview) {
            QuickReviewView(candidates: environment.deletionCandidates)
        }
        .onChange(of: environment.isScanning) { oldValue, newValue in
            guard oldValue, !newValue, shouldAutoOpenReviewAfterScan else { return }
            shouldAutoOpenReviewAfterScan = false
            openQuickReviewIfPossible()
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("清出空間")
                .font(.largeTitle.bold())
                .foregroundStyle(
                    LinearGradient(
                        colors: titleGradientColors,
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )

            Text(heroSubtitle)
                .font(.body)
                .foregroundStyle(colorScheme == .dark ? PSGPalette.ice.opacity(0.82) : .primary.opacity(0.70))

            Button {
                primaryAction()
            } label: {
                HStack {
                    Image(systemName: primaryButtonIcon)
                    Text(primaryButtonTitle)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(PSGPalette.primaryAction)
            .disabled(environment.isScanning)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(tint: PSGPalette.primaryAction)
    }

    private var titleGradientColors: [Color] {
        colorScheme == .dark
            ? [Color.white, PSGPalette.mint, PSGPalette.amber.opacity(0.88)]
            : [PSGPalette.ink, PSGPalette.aqua]
    }

    private var primaryButtonTitle: String {
        if environment.isScanning { return "正在掃描" }
        if hasExistingScanResult { return "重新掃描" }
        return "掃描並開始檢查"
    }

    private var primaryButtonIcon: String {
        if environment.isScanning { return "hourglass" }
        if hasExistingScanResult { return "arrow.clockwise" }
        return "sparkles"
    }

    private var heroSubtitle: String {
        if hasExistingScanResult {
            return "更新相簿分析結果。你確認前什麼都不會刪。"
        }
        return "按一下，掃描後直接開始檢查。你確認前什麼都不會刪。"
    }

    private var hasExistingScanResult: Bool {
        environment.dashboardSummary.lastScanDate != nil ||
            !environment.deletionCandidates.isEmpty ||
            !environment.suggestedGroups.isEmpty
    }

    private var scanningCard: some View {
        ScanActivityCard(activity: environment.scanActivity)
            .transition(.opacity.combined(with: .move(edge: .top)))
    }

    @ViewBuilder
    private var resultCard: some View {
        let candidates = environment.deletionCandidates

        if let errorMessage = environment.scanErrorMessage {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ColorfulIconBadge(icon: "exclamationmark.triangle", tint: PSGPalette.amber)
                    Text("掃描沒有完成")
                        .font(.headline)
                }
                Text(errorMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    startSimpleScan()
                } label: {
                    Label("再試一次", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .tint(PSGPalette.amber)
                .disabled(environment.isScanning)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlass(tint: PSGPalette.amber)
        } else if environment.dashboardSummary.lastScanDate == nil {
            ContentUnavailableView(
                "還沒掃描",
                systemImage: "camera.metering.center.weighted",
                description: Text("按一下開始，我們會先找出可以安全檢查的照片與影片。")
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
        } else if candidates.isEmpty && environment.suggestedGroups.isEmpty {
            ContentUnavailableView(
                "目前看起來很乾淨",
                systemImage: "checkmark.seal",
                description: Text("沒有需要你確認的清理建議。")
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    ColorfulIconBadge(
                        icon: candidates.isEmpty ? "sparkles" : "rectangle.stack.fill",
                        tint: candidates.isEmpty ? PSGPalette.violet : PSGPalette.mint
                    )
                    Text(candidates.isEmpty ? "找到一些線索" : "可以開始檢查")
                        .font(.title2.bold())
                }

                HStack(spacing: 12) {
                    BigMetricBox(
                        title: "可省",
                        value: ByteCountFormatter.string(fromByteCount: environment.dashboardSummary.reclaimableBytes, countStyle: .file),
                        icon: "externaldrive",
                        tint: PSGPalette.aqua
                    )
                    BigMetricBox(
                        title: "待看",
                        value: "\(candidates.count)",
                        icon: "checklist",
                        tint: PSGPalette.mint
                    )
                }

                if candidates.isEmpty {
                    Text("目前沒有可快速檢查的低風險項目。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Button {
                    showQuickReview = true
                } label: {
                    HStack {
                        Image(systemName: "rectangle.stack.fill")
                        Text(candidates.isEmpty ? "沒有可檢查項目" : "開始快速檢查")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(PSGPalette.mint)
                .disabled(candidates.isEmpty)

                NavigationLink {
                    SuggestionsView(
                        groups: environment.suggestedGroups,
                        candidates: candidates
                    )
                } label: {
                    Label("看詳細建議", systemImage: "list.bullet.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(colorScheme == .dark ? PSGPalette.secondaryAction : PSGPalette.aqua)
            }
            .padding(16)
            .liquidGlass(tint: PSGPalette.mint)
        }
    }

    private var safetyStrip: some View {
        HStack(spacing: 8) {
            SafetyChip(icon: "hand.raised", title: "不自動刪", tint: PSGPalette.mint)
            SafetyChip(icon: "trash.slash", title: "最近刪除", tint: PSGPalette.secondaryAction)
            SafetyChip(icon: "list.clipboard", title: "有紀錄", tint: PSGPalette.violet)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .liquidGlass(tint: PSGPalette.secondaryAction, materialOpacity: 0.24)
    }

    private func startSimpleScan() {
        Task {
            let state = environment.photoAccessManager.currentAccessState()
            switch state {
            case .full, .limited:
                await environment.refreshLibrarySuggestions()
            case .notDetermined:
                let requestedState = await environment.photoAccessManager.requestLibraryAccess()
                if requestedState == .full || requestedState == .limited {
                    await environment.refreshLibrarySuggestions()
                } else {
                    await MainActor.run { showUpgrade = true }
                }
            case .denied, .restricted:
                await MainActor.run { showUpgrade = true }
            }
        }
    }

    private func primaryAction() {
        shouldAutoOpenReviewAfterScan = !hasExistingScanResult
        startSimpleScan()
    }

    private func openQuickReviewIfPossible() {
        guard environment.scanErrorMessage == nil, !environment.deletionCandidates.isEmpty else { return }
        showQuickReview = true
    }
}

private struct BigMetricBox: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ColorfulIconBadge(icon: icon, tint: tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(tint: tint, materialOpacity: 0.22)
    }
}

private struct SafetyChip: View {
    let icon: String
    let title: String
    let tint: Color

    var body: some View {
        Label {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        } icon: {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
    }
}

private struct ScanActivityCard: View {
    let activity: ScanActivity
    @State private var isAnimating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(PSGPalette.primaryAction.opacity(isAnimating ? 0.10 : 0.22))
                        .frame(width: isAnimating ? 64 : 52, height: isAnimating ? 64 : 52)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(PSGPalette.mint.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: activity.iconName)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(PSGPalette.primaryAction)
                        .scaleEffect(isAnimating ? 1.08 : 0.94)
                }
                .frame(width: 68, height: 68)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Text(activity.title)
                            .font(.headline)
                        LoadingDots()
                    }
                    Text(activity.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ProgressView(value: activity.progress)
                .progressViewStyle(.linear)
                .animation(.easeInOut(duration: 0.25), value: activity.progress)

            HStack {
                Text("\(Int((activity.progress * 100).rounded()))%")
                    .font(.caption.bold())
                Spacer()
                Text("只分析，不刪除")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScanStageChecklist(currentStage: activity.stageIndex)

            Text("掃描大量照片時可能需要一點時間。你可以先停在這個畫面，完成後會自動顯示結果。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(tint: PSGPalette.primaryAction)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isAnimating = true
            }
        }
    }
}

private struct ScanStageChecklist: View {
    let currentStage: Int

    private let stages = [
        "準備",
        "讀取資料",
        "找重複",
        "照片流",
        "排序",
        "比對",
        "整理"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(stages.enumerated()), id: \.offset) { index, title in
                HStack(spacing: 10) {
                    if index < currentStage {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else if index == currentStage {
                        ProgressView()
                            .controlSize(.mini)
                            .frame(width: 16, height: 16)
                    } else {
                        Image(systemName: "circle")
                            .foregroundStyle(.secondary)
                    }
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(index <= currentStage ? .primary : .secondary)
                    if index < stages.count - 1 {
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(12)
        .liquidGlass(tint: PSGPalette.mint, materialOpacity: 0.20)
    }
}

private struct LoadingDots: View {
    @State private var dotCount = 1

    var body: some View {
        Text(String(repeating: ".", count: dotCount))
            .font(.headline.monospacedDigit())
            .foregroundStyle(.secondary)
            .frame(width: 24, alignment: .leading)
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(360))
                    dotCount = dotCount == 3 ? 1 : dotCount + 1
                }
            }
    }
}

private struct SimpleSuggestionPreview: View {
    let group: SimilarGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ThumbnailStripView(members: group.members, maxCount: 4)
            Text(simpleTitle)
                .font(.headline)
            Text("先保留看起來最重要的項目，其餘只列為建議，最後仍由你決定。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .liquidGlass(tint: PSGPalette.violet, materialOpacity: 0.20)
    }

    private var simpleTitle: String {
        switch group.groupType {
        case .exactDuplicate:
            return "找到一組低資訊價值項目"
        case .visuallySimilar:
            return "找到一組低效用相似項目"
        case .videoSimilar:
            return "找到一組內容接近的影片"
        case .flowOutlier:
            return "找到一個需要你看一下的突兀項目"
        }
    }
}
