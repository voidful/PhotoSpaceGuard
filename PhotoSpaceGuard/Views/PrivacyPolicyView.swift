import SwiftUI

/// In-app privacy summary for App Review and users.
public struct PrivacyPolicyView: View {
    public init() {}

    public var body: some View {
        List {
            Section("我們做什麼") {
                Text("整理相簿會在本機分析照片與影片的中繼資料、縮圖特徵、影片摘要與整理建議，幫你找出可能可清理的項目。")
                Text("App 不會自動刪除任何內容。刪除必須由你在前景畫面中手動選擇並按下刪除。")
            }

            Section("照片與影片") {
                Text("預設不把原始照片、影片、縮圖或聲音上傳到第三方伺服器。")
                Text("刪除使用 Apple Photos 的系統刪除流程；項目會進入照片 App 的「最近刪除」。")
            }

            Section("本機資料") {
                Text("App 會在裝置本機保存掃描索引、資訊價值分數、快速檢查保留記錄與操作紀錄，用於讓下次整理更快、更少重複打擾。")
                Text("這些資料保存在你的裝置上，不用於追蹤，也不出售。")
            }

            Section("未啟用的功能") {
                Text("目前版本不使用第三方 AI、不做廣告追蹤、不建立 App 自己的回收站，也不預設同步到 CloudKit 或外部備份服務。")
                Text("若未來加入雲端模型、外部備份或資料同步，會另外顯示清楚的同意流程。")
            }
        }
        .navigationTitle("隱私政策")
        .navigationBarTitleDisplayMode(.inline)
    }
}
