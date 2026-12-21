import JellyfinAPI
import Orbix
import SwiftUI

struct SubtitleSearchSheet: View {
    let session: MediaSession
    let item: MediaPlayerItem
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var retry = 0
    @State private var jellyfinStatus: String?
    @State private var bazarrStatus: String?
    @State private var webRequested = false
    @State private var webStatus: String?
    @State private var listings: [SubHDListing] = []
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
        }.sorted { $0.chineseSubtitleLabel.contains("中文") && !$1.chineseSubtitleLabel.contains("中文") }
    }

    private var subHDSearch: URL? {
        let movie = item.baseItem
        guard movie.type == .movie, let name = movie.originalTitle?.nilIfBlank ?? movie.name?.nilIfBlank else { return nil }
        return SubHDListing.searchURL(title: name, year: movie.productionYear)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(item.baseItem.name ?? L10n.unknown).font(.headline)
                    DisclosureGroup("已有字幕（\(item.subtitleStreams.filter { ($0.index ?? -1) >= 0 }.count)）") {
                        existing
                    }
                    .disabled(operation != nil)
                }
                online
                if let url = subHDSearch { webResults(url) }
            }
            .task(id: "\(retry)-\(language)") { await searchJellyfin() }
            .task(id: retry) { await searchBazarr() }
            .navigationTitle("搜索字幕")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("重新搜索", systemImage: "arrow.clockwise") { retry += 1 }
                        .disabled(operation != nil)
                    if item.baseItem.type == .movie {
                        Button("Bazarr 设置", systemImage: "gearshape") { showSettings = true }
                            .disabled(operation != nil)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.close) { dismiss() }
                }
            }
            .sheet(isPresented: $showSettings) {
                BazarrSettingsSheet(client: $client)
            }
            .onChange(of: showSettings) { _, shown in
                if !shown { retry += 1 }
            }
            .onDisappear { operation?.cancel() }
        }
    }

    @ViewBuilder private var existing: some View {
        TextField("输入语言、地区或格式", text: $query)
            .autocorrectionDisabled()
        if tracks.isEmpty { Text("没有匹配的已有字幕。").foregroundStyle(.secondary) }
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
        Section("Jellyfin") {
            if item.baseItem.canEditSubtitles {
                Picker("字幕语言", selection: $language) {
                    Text("中文").tag("chi")
                    Text("英语").tag("eng")
                    Text("日语").tag("jpn")
                    Text("韩语").tag("kor")
                    Text("法语").tag("fre")
                    Text("西班牙语").tag("spa")
                }.disabled(operation != nil)
                if let jellyfinStatus { Text(jellyfinStatus).foregroundStyle(.secondary) }
                else if remote.isEmpty { ProgressView("正在搜索…") }
                ForEach(remote, id: \.id) { result in
                    if let id = result.id, let itemID = item.baseItem.id {
                        downloadRow(result.name ?? L10n.unknown, detail: result.providerName) {
                            try await session.userSession.send(Paths.downloadRemoteSubtitles(itemID: itemID, subtitleID: id))
                        }
                    }
                }
            } else {
                Text("当前账号没有管理字幕的权限。")
            }
        }
        if item.baseItem.type == .movie, client != nil {
            Section("Bazarr · 按服务器语言配置搜索") {
                if let bazarrStatus { Text(bazarrStatus).foregroundStyle(.secondary) }
                else if let matches {
                    let indices = matches.matches.indices.sorted {
                        isChinese(matches.matches[$0].language) && !isChinese(matches.matches[$1].language)
                    }
                    ForEach(indices, id: \.self) { index in
                        let result = matches.matches[index]
                        let name = SubtitleLanguageName.chinese(code: result.language, title: nil, fallback: result.language)
                        let title = [name, result.provider, result.score.map { "匹配分 \($0)" }].compactMap { $0 }.joined(separator: " · ")
                        downloadRow(title, detail: result.release_info?.joined(separator: " / ")) {
                            try await matches.download(at: index)
                        }
                    }
                } else { ProgressView("正在搜索…") }
            }
        }
    }

    private func isChinese(_ code: String?) -> Bool {
        SubtitleLanguageName.chinese(code: code, title: nil, fallback: code).contains("中文")
    }

    private func webResults(_ url: URL) -> some View {
        Section("SubHD · 网页下载") {
            if !webRequested {
                Button("用片名和年份在 SubHD 搜索中文字幕") { webRequested = true }
            } else {
                if let webStatus { Text(webStatus) }
                else if listings.isEmpty { ProgressView("正在搜索…") }
                ForEach(listings) { listing in
                    Link(destination: listing.url) {
                        VStack(alignment: .leading) {
                            Text(listing.release)
                            Label(listing.tags.joined(separator: " · ") + " · 打开网页", systemImage: "arrow.up.right.square")
                                .font(.caption)
                        }
                    }
                }
                Link("打开 SubHD 搜索网页", destination: url)
            }
        }
        .task(id: "\(webRequested)-\(retry)") {
            guard webRequested else { return }
            webStatus = nil
            listings = []
            do {
                let results = try await SubHDListing.fetch(url)
                try Task.checkCancellation()
                listings = results
                if results.isEmpty { webStatus = "未识别到中文结果，可打开网页查看。" }
            } catch {
                if !Task.isCancelled { webStatus = "无法读取列表，可打开网页查看。" }
            }
        }
    }

    private func searchJellyfin() async {
        remote = []
        jellyfinStatus = nil
        guard item.baseItem.canEditSubtitles else { return }
        guard let id = item.baseItem.id else { jellyfinStatus = "缺少媒体编号。"; return }
        do {
            let request = Paths.searchRemoteSubtitles(itemID: id, language: language, isPerfectMatch: false)
            let results = try await session.userSession.send(request).value.filter { $0.id != nil }
            try Task.checkCancellation()
            remote = results
            if results.isEmpty { jellyfinStatus = "未找到字幕，请检查字幕插件或更换语言。" }
        } catch {
            if !Task.isCancelled { jellyfinStatus = error.localizedDescription }
        }
    }

    private func searchBazarr() async {
        matches = nil
        bazarrStatus = nil
        guard item.baseItem.type == .movie, let client else { return }
        let imdb = item.baseItem.providerIDs?.first { $0.key.lowercased() == "imdb" }?.value ?? ""
        do {
            let results = try await client.search(imdb: imdb)
            try Task.checkCancellation()
            matches = results
            if results.matches.isEmpty { bazarrStatus = "未找到匹配字幕。" }
        } catch {
            if !Task.isCancelled { bazarrStatus = error.localizedDescription }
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
