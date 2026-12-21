import SwiftUI

struct TorrentDetailFileSheet: View {
    let hash: String
    let files: [TorrentFile]
    @Binding var selectedFileIndices: Set<Int>
    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @State private var showErrorToast = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(files.indices, id: \.self) { index in
                    let file = files[index]
                    HStack(spacing: 10) {
                        Image(systemName: selectedFileIndices.contains(index) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selectedFileIndices.contains(index) ? Color.accentColor : Color(.tertiaryLabel))
                            .onTapGesture {
                                if selectedFileIndices.contains(index) {
                                    selectedFileIndices.remove(index)
                                } else {
                                    selectedFileIndices.insert(index)
                                }
                            }
                            .accessibilityLabel(selectedFileIndices.contains(index)
                                ? String(localized: "取消选择文件", bundle: .module, comment: "Deselect file")
                                : String(localized: "选择文件", bundle: .module, comment: "Select file"))
                            .accessibilityAddTraits(.isButton)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(file.name)
                                .font(.subheadline)
                                .lineLimit(2)
                            Text(formatBytes(file.size))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        priorityBadge(file.priority)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .toast(isPresented: $showErrorToast, type: .error, message: errorMessage ?? "")
            .navigationTitle(OrbixStrings.navFilePriority)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(OrbixStrings.btnCancel) { dismiss(); selectedFileIndices = [] }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    if !selectedFileIndices.isEmpty {
                        Menu {
                            Button { setPrio(0) } label: { Label(OrbixStrings.btnIgnore, systemImage: "nosign") }
                            Button { setPrio(1) } label: { Label(OrbixStrings.btnNormal, systemImage: "minus") }
                            Button { setPrio(6) } label: { Label(OrbixStrings.btnHigh, systemImage: "arrow.up") }
                            Button { setPrio(7) } label: { Label(OrbixStrings.btnMax, systemImage: "arrow.up.to.line") }
                        } label: {
                            Text("\(OrbixStrings.miscBatch) (\(selectedFileIndices.count))")
                        }
                    }
                    Button(OrbixStrings.btnDone) { dismiss(); selectedFileIndices = [] }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func priorityBadge(_ priority: Int) -> some View {
        let (label, color): (String, Color) = {
            switch priority {
            case 0: return (OrbixStrings.btnIgnore, .secondary)
            case 6: return (OrbixStrings.btnHigh, .blue)
            case 7: return (OrbixStrings.btnMax, .green)
            default: return (OrbixStrings.btnNormal, Color(.tertiaryLabel))
            }
        }()
        return Text(label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }

    private func setPrio(_ priority: Int) {
        let indices = Array(selectedFileIndices)
        Task {
            do {
                try await QBitApi.shared.setFilePriorities(hash, indices: indices, priority: priority)
                AppHaptics.success()
                _ = try? await QBitApi.shared.getTorrentFiles(hash)
                await MainActor.run {
                    selectedFileIndices = []
                }
            } catch {
                await MainActor.run {
                    errorMessage = String(format: String(localized: "操作失败：%@", bundle: .module, comment: "Operation failed"), FriendlyError.message(for: error))
                    showErrorToast = true
                    AppHaptics.error()
                }
            }
        }
    }
}

#if DEBUG
struct FileSheetPreview: View {
    @State private var indices = Set([0])
    var body: some View {
        TorrentDetailFileSheet(
            hash: "abc",
            files: [
                TorrentFile(index: 0, name: "example.mp4", size: 1_073_741_824, progress: 0.8, priority: 1, isSeed: false),
                TorrentFile(index: 1, name: "example.nfo", size: 4096, progress: 1.0, priority: 1, isSeed: false)
            ],
            selectedFileIndices: $indices
        )
    }
}
#Preview { FileSheetPreview() }
#endif
