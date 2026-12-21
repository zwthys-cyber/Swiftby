import JellyfinAPI
import Orbix
import SwiftUI

struct SubtitleSearchSheet: View {
    let session: MediaSession
    let item: MediaPlayerItem
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var source = 0
    @State private var language = "chi"
    @State private var client = BazarrSubtitles.load()
    @State private var matches: BazarrSubtitles.Search?
    @State private var remote: [RemoteSubtitleInfo] = []
    @State private var message: String?
    @State private var operation: Task<Void, Never>?
    @State private var downloaded = false
    @State private var showSettings = false

    private var tracks: [MediaStream] {
        item.subtitleStreams.filter { track in
            guard (track.index ?? -1) >= 0 else { return false }
            let text = [track.chineseSubtitleLabel, track.displayTitle, track.language].compactMap { $0 }.joined(separator: " ")
            return query.isEmpty || text.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("来源", selection: $source) {
                    Text("已有字幕").tag(0)
                    if item.baseItem.type == .movie { Text("Bazarr").tag(1) }
                    Text("Jellyfin").tag(2)
                }
                .pickerStyle(.segmented)
                .disabled(operation != nil)
                .onChange(of: source) { _, _ in resetResults() }
                if source == 0 {
                    existing
                } else {
                    online
                }
            }
            .navigationTitle("搜索字幕")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.close) { dismiss() }
                }
            }
            .sheet(isPresented: $showSettings) {
                BazarrSettingsSheet(client: $client)
            }
            .onChange(of: showSettings) { _, shown in
                if !shown { resetResults() }
            }
            .onDisappear { operation?.cancel() }
        }
    }

    @ViewBuilder private var existing: some View {
        TextField("输入语言、地区或格式", text: $query)
            .autocorrectionDisabled()
        if tracks.isEmpty { Text("没有匹配的字幕，可切换到在线搜索。").foregroundStyle(.secondary) }
        ForEach(tracks, id: \.index) { track in
            Button {
                guard let index = track.index, session.playbackItem === item else { return }
                let enabled = item.subtitlesEnabled
                item.setSubtitleTrack(index: index, secondary: false)
                if !enabled { item.setSubtitlesEnabled(true) }
                dismiss()
            } label: {
                HStack {
                    Text(track.chineseSubtitleLabel)
                    Spacer()
                    if track.index == item.subtitleTrackIndex(secondary: false), item.subtitlesEnabled {
                        Image(systemName: "checkmark")
                    }
                }
            }
            .disabled(!item.canSelectTracks)
        }
    }

    @ViewBuilder private var online: some View {
        Section {
            if source == 1 {
                Button { showSettings = true } label: {
                    Label(client == nil ? "连接 Bazarr" : "Bazarr 连接设置", systemImage: "gearshape")
                }
                Text("按当前电影的 IMDb 编号匹配。字幕语言由 Bazarr 的语言配置决定。")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Picker("字幕语言", selection: $language) {
                    Text("中文").tag("chi")
                    Text("英语").tag("eng")
                    Text("日语").tag("jpn")
                    Text("韩语").tag("kor")
                    Text("法语").tag("fre")
                    Text("西班牙语").tag("spa")
                }
                .onChange(of: language) { _, _ in resetResults() }
                if !item.baseItem.canEditSubtitles {
                    Text("当前 Jellyfin 账号没有管理字幕的权限。")
                }
            }
            Button("搜索在线字幕") { search() }
                .disabled(source == 1 ? client == nil : !item.baseItem.canEditSubtitles)
        }
        .disabled(operation != nil)
        if operation != nil { ProgressView("正在处理…") }
        if let message { Text(message) }
        if downloaded {
            Button("从当前进度重新加载字幕") {
                guard session.playbackItem === item else { return }
                dismiss()
                session.reload(item)
            }
            .disabled(!session.canSeek || session.isSeeking)
        }
        if let matches {
            ForEach(matches.matches.indices, id: \.self) { index in
                let result = matches.matches[index]
                let name = SubtitleLanguageName.chinese(code: result.language, title: nil, fallback: result.language)
                downloadRow([name, result.provider, result.score.map { "匹配分 \($0)" }].compactMap { $0 }.joined(separator: " · "),
                            detail: result.release_info?.joined(separator: " / ")) {
                    try await matches.download(at: index)
                }
            }
        }
        ForEach(remote, id: \.id) { result in
            if let id = result.id, let itemID = item.baseItem.id {
                downloadRow(result.name ?? result.providerName ?? L10n.unknown, detail: result.providerName) {
                    try await session.userSession.send(Paths.downloadRemoteSubtitles(itemID: itemID, subtitleID: id))
                }
            }
        }
    }

    private func resetResults() {
        matches = nil
        remote = []
        message = nil
        downloaded = false
    }

    private func search() {
        resetResults()
        perform {
            if source == 1, let client {
                let imdb = item.baseItem.providerIDs?.first { $0.key.lowercased() == "imdb" }?.value ?? ""
                matches = try await client.search(imdb: imdb)
                if matches?.matches.isEmpty == true { message = "Bazarr 没有找到匹配字幕。" }
            } else if source == 2, let id = item.baseItem.id {
                let request = Paths.searchRemoteSubtitles(itemID: id, language: language, isPerfectMatch: false)
                remote = try await session.userSession.send(request).value.filter { $0.id != nil }
                if remote.isEmpty { message = "没有找到字幕，请检查 Jellyfin 字幕插件或更换语言。" }
            }
        }
    }

    private func downloadRow(_ title: String, detail: String?, action: @escaping @MainActor () async throws -> Void) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Button("下载") {
                perform {
                    try await action()
                    downloaded = true
                    message = "已提交下载。待 Jellyfin 扫描到新字幕后，重新加载并在已有字幕中选择。"
                }
            }
            .buttonStyle(.bordered)
            .disabled(operation != nil || downloaded)
        }
    }

    private func perform(_ work: @escaping @MainActor () async throws -> Void) {
        guard operation == nil, session.playbackItem === item else { return }
        message = nil
        operation = Task { @MainActor in
            defer { operation = nil }
            do { try await work() }
            catch { if !Task.isCancelled { message = error.localizedDescription } }
        }
    }
}

private struct BazarrSettingsSheet: View {
    @Binding var client: BazarrSubtitles?
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var key = ""
    @State private var errorMessage: String?
    @State private var testing = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Bazarr 地址", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("API Key", text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("请使用手机可访问的受信任地址，优先使用 HTTPS。API Key 保存在本机钥匙串。")
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                if testing { ProgressView() }
                Button("测试并保存") { testing = true }
                    .disabled(testing || key.isEmpty || address.isEmpty)
                if client != nil {
                    Button("移除连接", role: .destructive) {
                        BazarrSubtitles.clear()
                        client = nil
                        dismiss()
                    }.disabled(testing)
                }
            }
            .navigationTitle("Bazarr")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.close) { dismiss() } } }
            .onAppear { address = client?.address ?? "" }
            .task(id: testing) {
                guard testing else { return }
                defer { testing = false }
                do {
                    let config = try BazarrSubtitles(address: address, key: key)
                    try await config.testAndSave()
                    client = config
                    dismiss()
                } catch { errorMessage = error.localizedDescription }
            }
        }
    }
}
