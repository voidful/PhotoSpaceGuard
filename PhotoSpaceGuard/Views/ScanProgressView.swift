import SwiftUI

public struct ScanProgressView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var isAnimating = false

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(PSGPalette.primaryAction.opacity(isAnimating ? 0.10 : 0.22))
                        .frame(width: isAnimating ? 72 : 58, height: isAnimating ? 72 : 58)
                    Image(systemName: environment.scanActivity.iconName)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(PSGPalette.primaryAction)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(environment.scanActivity.title)
                        .font(.title2.bold())
                    Text(environment.scanActivity.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            ProgressView(value: environment.scanActivity.progress)
                .progressViewStyle(.linear)
                .animation(.easeInOut(duration: 0.25), value: environment.scanActivity.progress)

            Text("\(Int((environment.scanActivity.progress * 100).rounded()))%")
                .font(.headline.monospacedDigit())

            VStack(alignment: .leading, spacing: 12) {
                ScanStageRow(title: "正在讀取相簿中繼資料", isDone: environment.scanActivity.stageIndex > 1, isCurrent: environment.scanActivity.stageIndex == 1)
                ScanStageRow(title: "正在分析重複與相似度", isDone: environment.scanActivity.stageIndex > 2, isCurrent: environment.scanActivity.stageIndex == 2 || environment.scanActivity.stageIndex == 5)
                ScanStageRow(title: "正在理解照片流與資訊價值", isDone: environment.scanActivity.stageIndex > 4, isCurrent: environment.scanActivity.stageIndex == 3 || environment.scanActivity.stageIndex == 4)
                ScanStageRow(title: "正在檢查刪除保護並整理結果", isDone: environment.scanActivity.stageIndex >= 6, isCurrent: environment.scanActivity.stageIndex == 6)
            }

            Text("背景任務與掃描流程只會分析與建立建議，不會刪除任何照片或影片。")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding()
        .navigationTitle("掃描進度")
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isAnimating = true
            }
        }
    }
}

private struct ScanStageRow: View {
    let title: String
    let isDone: Bool
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if isCurrent {
                ProgressView()
                    .scaleEffect(0.72)
                    .frame(width: 18, height: 18)
            } else {
                Image(systemName: "circle")
                    .foregroundStyle(.secondary)
            }
            Text(title)
                .foregroundStyle(isDone || isCurrent ? .primary : .secondary)
        }
    }
}
