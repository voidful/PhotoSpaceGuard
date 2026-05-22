import SwiftUI

public struct AuditLogView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var events: [AuditEvent] = []

    public init() {}

    public var body: some View {
        List {
            if events.isEmpty {
                ContentUnavailableView("尚無操作紀錄", systemImage: "doc.text.magnifyingglass", description: Text("檢查、確認與刪除紀錄會顯示在這裡。"))
            } else {
                ForEach(events) { event in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(statusText(event.eventType))
                            .font(.headline)
                        Text(event.result)
                        Text(event.createdAt.formatted())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .task {
            events = (try? environment.auditLogStore.fetchAll()) ?? []
        }
    }

    private func statusText(_ type: AuditEventType) -> String {
        switch type {
        case .dryRunCreated: return "已 dry-run"
        case .firstConfirmed: return "已確認"
        case .secondConfirmed: return "已確認刪除"
        case .preparedForSystemDeletion: return "已準備刪除"
        case .deleted: return "已刪除"
        case .failed: return "失敗"
        }
    }
}
