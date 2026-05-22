import SwiftUI

public struct OnboardingView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var accessState: LibraryAccessState = .notDetermined
    @State private var showDashboard = false
    @State private var isRequesting = false

    public init() {}

    public var body: some View {
        NavigationStack {
            Group {
                if showDashboard {
                    DashboardView()
                } else {
                    permissionGate
                }
            }
            .task {
                accessState = environment.photoAccessManager.currentAccessState()
                if accessState == .full || accessState == .limited {
                    showDashboard = true
                }
            }
        }
    }

    private var permissionGate: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer(minLength: 40)

            Image(systemName: "photo.stack")
                .font(.system(size: 48, weight: .semibold))
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 10) {
                Text("允許完整相簿權限")
                    .font(.largeTitle.bold())
                Text("用來找出重複、相似和佔空間的照片影片。")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text("你確認前，不會刪除任何內容。")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.green)
            }

            Button {
                requestFullLibraryAndEnterHome()
            } label: {
                Label(isRequesting ? "正在開啟權限" : "允許完整相簿權限", systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isRequesting)

            Button("先進首頁") {
                showDashboard = true
            }
            .frame(maxWidth: .infinity)
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isRequesting)

            Spacer()
        }
        .padding(24)
        .background(Color(.systemGroupedBackground))
    }

    private func requestFullLibraryAndEnterHome() {
        Task {
            isRequesting = true
            accessState = await environment.photoAccessManager.requestLibraryAccess()
            isRequesting = false
            showDashboard = true
        }
    }
}
