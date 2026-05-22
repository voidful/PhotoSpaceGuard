import SwiftUI

public struct PermissionUpgradeView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var accessState: LibraryAccessState = .notDetermined
    @State private var isRequesting = false

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("允許完整相簿權限")
                .font(.largeTitle.bold())
            Text("用來找出重複、相似和佔空間的照片影片。")
                .font(.body)
                .foregroundStyle(.secondary)
            Text("你確認前，不會刪除任何內容。")
                .font(.body.weight(.semibold))
                .foregroundStyle(.green)

            Button {
                Task {
                    isRequesting = true
                    accessState = await environment.photoAccessManager.requestLibraryAccess()
                    isRequesting = false
                    dismiss()
                }
            } label: {
                Label(isRequesting ? "正在開啟權限" : "允許完整相簿權限", systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isRequesting)

            Button("回到首頁") {
                dismiss()
            }
            .frame(maxWidth: .infinity)
            .buttonStyle(.bordered)
            .controlSize(.large)

            Spacer()
        }
        .padding(24)
        .background(Color(.systemGroupedBackground))
        .task {
            accessState = environment.photoAccessManager.currentAccessState()
        }
    }
}
