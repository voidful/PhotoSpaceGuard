import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject private var environment: AppEnvironment

    public init() {}

    public var body: some View {
        Form {
            Section("隱私") {
                SettingsInfoRow(
                    icon: "iphone",
                    tint: PSGPalette.aqua,
                    title: "只在本機分析",
                    subtitle: "照片和影片不會因為掃描而上傳。"
                )
                SettingsInfoRow(
                    icon: "hand.raised",
                    tint: PSGPalette.mint,
                    title: "你確認前不會刪",
                    subtitle: "每次清理都要先快速檢查，再由你按下刪除。"
                )
                SettingsInfoRow(
                    icon: "trash.slash",
                    tint: PSGPalette.violet,
                    title: "使用系統最近刪除",
                    subtitle: "刪除後可到照片 App 的「最近刪除」找回。"
                )
            }

            Section("刪除方式") {
                Text("你可以一次選很多項目。刪除後會進入照片 App 的「最近刪除」，PhotoSpaceGuard 不建立自己的回收站，也不永久清除照片。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("資料管理") {
                NavigationLink {
                    AuditLogView()
                } label: {
                    Label("操作紀錄", systemImage: "list.clipboard")
                }
                NavigationLink {
                    PrivacyPolicyView()
                } label: {
                    Label("隱私政策與資料說明", systemImage: "lock.shield")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ColorfulAppBackground())
        .tint(PSGPalette.primaryAction)
        .navigationTitle("設定")
    }
}

private struct SettingsInfoRow: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            ColorfulIconBadge(icon: icon, tint: tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}
