import SwiftUI

struct RadarrDeleteMovieSheet: View {
    let title: String
    let onConfirm: (Bool, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var deleteFiles = false
    @State private var addImportExclusion = false
    @State private var confirmFileDeletion = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(title).font(.headline)
                    Toggle(String(localized: "同时删除视频文件和电影目录", bundle: .module, comment: "Also delete video files and movie folder"), isOn: $deleteFiles)
                    Text(deleteFiles
                         ? String(localized: "视频文件将从服务器删除，Emby / Infuse 将无法继续播放这些文件。", bundle: .module, comment: "Delete files warning")
                         : String(localized: "仅从 Radarr 移除记录，服务器上的视频文件会保留。", bundle: .module, comment: "Remove record only hint"))
                        .font(.footnote).foregroundStyle(deleteFiles ? Color.red : Color.secondary)
                }
                Section {
                    Toggle(String(localized: "防止导入列表重新添加", bundle: .module, comment: "Prevent re-adding from import lists"), isOn: $addImportExclusion)
                    Text(String(localized: "只影响 Radarr 导入列表。qBittorrent 的种子任务需要在种子列表中单独管理。", bundle: .module, comment: "Import exclusion hint"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(String(localized: "移除电影", bundle: .module, comment: "Remove movie"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消", bundle: .module, comment: "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "移除", bundle: .module, comment: "Remove"), role: .destructive) {
                        if deleteFiles { confirmFileDeletion = true } else { finish() }
                    }
                }
            }
            .alert(Text(String(localized: "确认删除服务器上的视频？", bundle: .module, comment: "Confirm deleting video on server")), isPresented: $confirmFileDeletion) {
                Button(String(localized: "取消", bundle: .module, comment: "Cancel"), role: .cancel) {}
                Button(String(localized: "删除记录和视频文件", bundle: .module, comment: "Delete record and video files"), role: .destructive) { finish() }
            } message: {
                Text(String(format: String(localized: "将删除《%@》的电影目录和视频文件。此操作无法通过 Orbix 撤销。", bundle: .module, comment: "Delete movie files message"), title))
            }
        }
    }

    private func finish() {
        onConfirm(deleteFiles, addImportExclusion)
        dismiss()
    }
}
