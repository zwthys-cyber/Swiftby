import SwiftUI

struct TorrentDetailAdvancedSheet: View {
    let hash: String
    @Binding var newLocation: String
    @Binding var newName: String
    @Binding var dlLimitStr: String
    @Binding var ulLimitStr: String
    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @State private var showErrorToast = false

    var body: some View {
        NavigationStack {
            List {
                Section(OrbixStrings.sectionLocation) {
                    TextField(OrbixStrings.phNewSavePath, text: $newLocation)
                        .font(.system(.subheadline, design: .monospaced))

                    Button(OrbixStrings.btnApplyPath) {
                        AppHaptics.medium()
                        Task {
                            do {
                                try await QBitApi.shared.setTorrentLocation(hash, location: newLocation)
                                AppHaptics.success()
                            } catch {
                                await MainActor.run { showError(error) }
                            }
                        }
                    }
                    .disabled(newLocation.isEmpty)
                }

                Section(OrbixStrings.sectionRename) {
                    TextField(OrbixStrings.phRename, text: $newName)

                    Button(OrbixStrings.btnApplyName) {
                        Task {
                            do {
                                try await QBitApi.shared.renameTorrent(hash, name: newName)
                                AppHaptics.success()
                                await MainActor.run { dismiss() }
                            } catch {
                                await MainActor.run { showError(error) }
                            }
                        }
                    }
                    .disabled(newName.isEmpty)
                }

                SpeedLimitSection(
                    sectionTitle: OrbixStrings.sectionSpeedLimit,
                    footerText: OrbixStrings.infoEmptyZeroHint,
                    dlLimitStr: $dlLimitStr,
                    ulLimitStr: $ulLimitStr,
                    onApply: {
                        Task {
                            do {
                                let dl = (Int64(dlLimitStr) ?? -1)
                                let ul = (Int64(ulLimitStr) ?? -1)
                                if dl >= 0 {
                                    guard let bytes = speedLimitBytesPerSecond(kilobytesPerSecond: dl) else {
                                        throw URLError(.badURL)
                                    }
                                    try await QBitApi.shared.setTorrentDownloadLimit(hash, limit: bytes)
                                }
                                if ul >= 0 {
                                    guard let bytes = speedLimitBytesPerSecond(kilobytesPerSecond: ul) else {
                                        throw URLError(.badURL)
                                    }
                                    try await QBitApi.shared.setTorrentUploadLimit(hash, limit: bytes)
                                }
                                AppHaptics.success()
                            } catch {
                                await MainActor.run { showError(error) }
                            }
                        }
                    }
                )

                Section {
                    Button {
                        AppHaptics.medium()
                        Task {
                            do {
                                try await QBitApi.shared.toggleSequentialDownload(hash)
                                AppHaptics.success()
                            } catch {
                                await MainActor.run { showError(error) }
                            }
                        }
                    } label: {
                        Label(OrbixStrings.btnToggleSequential, systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    }
                } header: {
                    Text(OrbixStrings.sectionDownloadMode)
                } footer: {
                    Text(OrbixStrings.infoSequentialHint)
                }
            }
            .listStyle(.insetGrouped)
            .toast(isPresented: $showErrorToast, type: .error, message: errorMessage ?? "")
            .navigationTitle(OrbixStrings.navAdvancedControl)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(OrbixStrings.btnDone) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func showError(_ error: Error) {
        errorMessage = String(format: String(localized: "操作失败：%@", bundle: .module, comment: "Operation failed"), FriendlyError.message(for: error))
        showErrorToast = true
        AppHaptics.error()
    }
}

#if DEBUG
struct AdvancedSheetPreview: View {
    @State private var loc = "/downloads"
    @State private var name = "test"
    @State private var dl = ""
    @State private var ul = ""
    var body: some View {
        TorrentDetailAdvancedSheet(hash: "abc", newLocation: $loc, newName: $name, dlLimitStr: $dl, ulLimitStr: $ul)
    }
}
#Preview { AdvancedSheetPreview() }
#endif
