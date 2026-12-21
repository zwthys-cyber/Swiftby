import SwiftUI
import UniformTypeIdentifiers

struct AddTorrentView: View {
    @Environment(\.dismiss) private var dismiss

    enum AddMode: CaseIterable {
        case link
        case file

        var displayName: String {
            switch self {
            case .link: return OrbixStrings.miscAddModeLink
            case .file: return OrbixStrings.miscAddModeFile
            }
        }
    }

    @State private var mode: AddMode = .link
    @State private var linkText = ""
    @State private var selectedFileURL: URL?
    @State private var selectedFileData: Data?
    // 记住上次填写的分类/标签/保存路径，下次打开自动带出
    @AppStorage("orbix.addTorrent.category") private var category = ""
    @AppStorage("orbix.addTorrent.tags") private var tags = ""
    @AppStorage("orbix.addTorrent.savePath") private var savePath = ""
    @State private var addPaused = false
    @State private var isSubmitting = false
    @State private var showFilePicker = false
    @State private var showError = false
    @State private var lastError = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    modePicker
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                if mode == .link {
                    linkInputSection
                } else {
                    fileInputSection
                }

                optionsSection
            }
            .formStyle(.grouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(OrbixStrings.navAddTorrent)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showFilePicker) {
                DocumentPickerView { url in
                    do {
                        let data = try Data(contentsOf: url)
                        withAnimation(.default) {
                            selectedFileURL = url
                            selectedFileData = data
                        }
                        AppHaptics.success()
                    } catch {
                        AppHaptics.error()
                        lastError = String(format: String(localized: "读取种子文件失败：%@", bundle: .module, comment: "Torrent file read failed"),
                                           FriendlyError.message(for: error))
                        showError = true
                    }
                    showFilePicker = false
                } onDismiss: {
                    showFilePicker = false
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(OrbixStrings.btnCancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submit) {
                        if isSubmitting {
                            ProgressView()
                        } else {
                            Text(OrbixStrings.btnAdd)
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(!canSubmit || isSubmitting)
                }
            }
            .overlay {
                if isSubmitting {
                    ConnectingDialog(message: OrbixStrings.msgAdding)
                }
            }
            .toast(isPresented: $showError, type: .error, message: lastError)
        }
    }

    private var modePicker: some View {
        Picker(OrbixStrings.sectionAddMethod, selection: $mode.animation(.default)) {
            ForEach(AddMode.allCases, id: \.self) { m in
                Text(m.displayName).tag(m)
            }
        }
        .pickerStyle(.segmented)
    }

    private var linkInputSection: some View {
        Section {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $linkText)
                    .font(.system(.subheadline, design: .monospaced))
                    .frame(minHeight: 160)

                if linkText.isEmpty {
                    Text(OrbixStrings.phMagnet)
                        .font(.subheadline)
                        .foregroundStyle(Color(.placeholderText))
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
            if !invalidLinkLines.isEmpty {
                Label(String(localized: "有行不是 magnet 或 http(s) 链接，请检查后重试（每行一个链接）。", bundle: .module, comment: "Invalid magnet line hint"),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text(OrbixStrings.labelMagnetURL)
        } footer: {
            Text(String(localized: "粘贴 magnet:?xt=… 磁力链接或 .torrent 的 http(s) 链接，每行一个，可一次添加多个。", bundle: .module, comment: "Magnet format hint"))
        }
    }

    private var fileInputSection: some View {
        Section(OrbixStrings.sectionTorrentFile) {
            if let url = selectedFileURL {
                HStack(spacing: 16) {
                    Image(systemName: "doc.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(url.lastPathComponent)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text(OrbixStrings.msgReadyToUpload)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }

                    Spacer()

                    Button {
                        AppHaptics.light()
                        withAnimation(.default) {
                            selectedFileURL = nil
                            selectedFileData = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                Button {
                    pickFile()
                } label: {
                    Label(OrbixStrings.msgClickSelectTorrent, systemImage: "doc.badge.plus")
                }
            }
        }
    }

    private var optionsSection: some View {
        Section {
            LabeledContent(OrbixStrings.phCategoryPlaceholder) {
                TextField(String(localized: "可选", bundle: .module, comment: "Optional"), text: $category)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent(OrbixStrings.phTagsPlaceholder) {
                TextField(String(localized: "可选", bundle: .module, comment: "Optional"), text: $tags)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
            }
            LabeledContent(OrbixStrings.phSavePathPlaceholder) {
                TextField(String(localized: "默认路径", bundle: .module, comment: "Default path"), text: $savePath)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
            }
            Toggle(String(localized: "添加后暂停", bundle: .module, comment: "Add paused"), isOn: $addPaused)
        } header: {
            Text(OrbixStrings.sectionAdvancedOptions)
        } footer: {
            Text(String(localized: "分类、标签和保存路径会记住上次填写的内容，下次添加时自动带出；清空即可恢复默认。", bundle: .module, comment: "Remember add options hint"))
        }
    }

    private var linkLines: [String] {
        linkText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// 每行须是 magnet 链接或 http(s) 种子链接
    private var invalidLinkLines: [String] {
        linkLines.filter { line in
            let lower = line.lowercased()
            return !(lower.hasPrefix("magnet:?") || lower.hasPrefix("http://") || lower.hasPrefix("https://"))
        }
    }

    private var canSubmit: Bool {
        switch mode {
        case .link: return !linkLines.isEmpty && invalidLinkLines.isEmpty
        case .file: return selectedFileData != nil
        }
    }

    private func submit() {
        AppHaptics.medium()
        isSubmitting = true

        Task {
            do {
                switch mode {
                case .link:
                    let _ = try await QBitApi.shared.addMagnet(
                        linkLines,
                        category: category.isEmpty ? nil : category,
                        tags: tags.isEmpty ? nil : tags,
                        savePath: savePath.isEmpty ? nil : savePath,
                        paused: addPaused
                    )
                case .file:
                    if let data = selectedFileData, let url = selectedFileURL {
                        let _ = try await QBitApi.shared.addTorrent(
                            bytes: data,
                            filename: url.lastPathComponent,
                            category: category.isEmpty ? nil : category,
                            tags: tags.isEmpty ? nil : tags,
                            savePath: savePath.isEmpty ? nil : savePath,
                            paused: addPaused
                        )
                    }
                }

                AppHaptics.success()

                await MainActor.run { dismiss() }
            } catch {
                AppHaptics.error()

                await MainActor.run {
                    isSubmitting = false
                    lastError = FriendlyError.message(for: error)
                    showError = true
                }
            }
        }
    }

    private func pickFile() {
        AppHaptics.light()
        showFilePicker = true
    }
}

#if DEBUG
#Preview {
    AddTorrentView()
}
#endif

import UIKit

struct DocumentPickerView: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    let onDismiss: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let torrentType = UTType(filenameExtension: "torrent") ?? .data
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [torrentType], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick, onDismiss: onDismiss) }

    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        let onDismiss: () -> Void

        init(onPick: @escaping (URL) -> Void, onDismiss: @escaping () -> Void) {
            self.onPick = onPick
            self.onDismiss = onDismiss
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            DispatchQueue.main.async { self.onPick(url) }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            DispatchQueue.main.async { self.onDismiss() }
        }
    }
}


