import SwiftUI

public struct SecondConfirmDialog: View {
    let candidateCount: Int
    let estimatedBytes: Int64
    let backupStatusText: String
    let canConfirm: Bool
    let isWorking: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    public init(
        candidateCount: Int,
        estimatedBytes: Int64,
        backupStatusText: String,
        canConfirm: Bool,
        isWorking: Bool = false,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping () -> Void
    ) {
        self.candidateCount = candidateCount
        self.estimatedBytes = estimatedBytes
        self.backupStatusText = backupStatusText
        self.canConfirm = canConfirm
        self.isWorking = isWorking
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("刪除選取項目", systemImage: "trash.fill")
                .font(.title.bold())
                .foregroundStyle(.red)
            Text("這會向系統照片圖庫送出刪除請求，項目會進入 Apple 照片的「最近刪除」。")
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Text("準備刪除：\(candidateCount) 項")
                Text("預估釋放容量：\(SizeFormatter.string(from: estimatedBytes))")
                Text("保護狀態：\(backupStatusText)")
                Text("還原方式：到照片 App > 最近刪除")
            }
            .font(.subheadline)

            Label("不需要輸入文字。", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PSGPalette.mint)

            HStack {
                Button("取消", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
                Spacer()
                Button(role: .destructive) {
                    onConfirm()
                } label: {
                    Label(isWorking ? "正在執行" : "執行刪除", systemImage: "trash")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canConfirm || isWorking)
            }
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
