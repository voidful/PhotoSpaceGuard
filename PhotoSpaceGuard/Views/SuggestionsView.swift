import SwiftUI

public struct SuggestionsView: View {
    let groups: [SimilarGroup]
    let candidates: [DeletionCandidate]
    @State private var showQuickReview = false

    public init(groups: [SimilarGroup], candidates: [DeletionCandidate]) {
        self.groups = groups
        self.candidates = candidates
    }

    public var body: some View {
        List {
            Section {
                if groups.isEmpty {
                    ContentUnavailableView(
                        "目前沒有整理建議",
                        systemImage: "checkmark.shield",
                        description: Text("掃描後若找到可能不需要的照片或影片，會出現在這裡。")
                    )
                } else {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            ThumbnailStripView(members: group.members)
                            HStack(spacing: 10) {
                                ColorfulIconBadge(icon: group.iconName, tint: group.tint)
                                Text(group.simpleTitle)
                                    .font(.headline)
                            }
                            HStack {
                                Label("\(group.members.count) 項", systemImage: "square.grid.2x2")
                                Label("建議檢查 \(group.suggestedDeleteCount)", systemImage: "checklist")
                                if group.lockedFourAxisCount > 0 {
                                    Label("鎖住 \(group.lockedFourAxisCount)", systemImage: "lock")
                                }
                                Label(SizeFormatter.string(from: group.estimatedReclaimableBytes), systemImage: "externaldrive")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            Text(group.simpleReasonText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            NavigationLink {
                                GroupDetailView(group: group, candidates: candidates)
                            } label: {
                                Label("整理整組", systemImage: "checklist")
                            }
                            .font(.subheadline.weight(.semibold))
                            .tint(group.tint)
                        }
                        .padding(.vertical, 8)
                        .liquidGlass(tint: group.tint, materialOpacity: 0.20)
                        .listRowBackground(Color.clear)
                    }
                }
            } header: {
                Text("整理建議")
            }

            Section {
                Button {
                    showQuickReview = true
                } label: {
                    Label(candidates.isEmpty ? "尚無可檢查項目" : "開始快速檢查", systemImage: candidates.isEmpty ? "lock" : "rectangle.stack")
                }
                .tint(PSGPalette.primaryAction)
                .disabled(candidates.isEmpty)
            } footer: {
                Text(candidates.isEmpty
                     ? "目前沒有可快速檢查的低風險項目。"
                     : "快速檢查後可直接刪除，系統會寫入操作紀錄。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ColorfulAppBackground())
        .navigationTitle("整理建議")
        .sheet(isPresented: $showQuickReview) {
            QuickReviewView(candidates: candidates)
        }
    }
}

private extension SimilarGroup {
    var lockedFourAxisCount: Int {
        members.filter { member in
            member.suggestedAction == .ignore &&
            member.reasons.contains { $0.contains("通過四軸") } &&
            member.reasons.contains { $0.contains("未外部備份") }
        }.count
    }

    var simpleTitle: String {
        switch groupType {
        case .exactDuplicate:
            return "可能不需要的相近項目"
        case .visuallySimilar:
            return "內容很像的一組"
        case .videoSimilar:
            return "可能可清理的影片"
        case .flowOutlier:
            return "需要看一下的項目"
        }
    }

    var iconName: String {
        switch groupType {
        case .exactDuplicate: return "rectangle.stack"
        case .visuallySimilar: return "photo.on.rectangle.angled"
        case .videoSimilar: return "video"
        case .flowOutlier: return "waveform.path.ecg"
        }
    }

    var tint: Color {
        switch groupType {
        case .exactDuplicate: return PSGPalette.aqua
        case .visuallySimilar: return PSGPalette.mint
        case .videoSimilar: return PSGPalette.violet
        case .flowOutlier: return PSGPalette.amber
        }
    }

    var simpleReasonText: String {
        switch groupType {
        case .exactDuplicate:
            return "系統先挑出看起來較不重要的項目，你再決定留或刪。"
        case .visuallySimilar:
            return "畫面很接近，適合快速挑出要留下的版本。"
        case .videoSimilar:
            return "先看影片大小與內容摘要，再決定是否清理。"
        case .flowOutlier:
            return "它和前後照片不太一樣，所以提醒你看一眼。"
        }
    }
}
