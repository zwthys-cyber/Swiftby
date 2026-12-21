import SwiftUI

/// 种子搜索：走 Prowlarr 搜索 API，复用服务器上已配置的全部索引器。
/// （旧版单站 HTML 抓取已移除。）
struct SearchView: View {
    /// 分段保活后重新可见时刷新配置状态
    var isActive: Bool = true
    @State private var query = ""
    @State private var category: ProwlarrSearchCategory = .all
    @State private var results: [ProwlarrRelease] = []
    @State private var isLoading = false
    @State private var state: SearchState = .idle
    @State private var bookmarks: Set<String> = []
    @State private var showingBookmarks = false
    @State private var selectedRelease: ProwlarrRelease?
    @State private var isConfigured = ArrInstanceConfig.load(.prowlarr).isConfigured
    @State private var showAddedToast = false
    @State private var showAddFailedToast = false
    @State private var addFailedMessage = ""
    @State private var searchTask: Task<Void, Never>?
    /// Only the latest search may publish results/error/loading state.
    @State private var searchToken = UUID()

    enum SearchState { case idle, loading, results, empty, error(String) }

    var body: some View {
        NavigationStack {
            Group {
                if !isConfigured {
                    notConfiguredView
                } else {
                    switch state {
                    case .idle: idleView
                    case .loading: loadingView
                    case .results: resultsView
                    case .empty:
                        ContentUnavailableView.search(text: query)
                    case .error(let message):
                        ContentUnavailableView {
                            Label(String(localized: "搜索失败", bundle: .module, comment: "Search failed"),
                                  systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(message)
                        } actions: {
                            Button(String(localized: "重试", bundle: .module, comment: "Retry")) { debounceSearch(immediate: true) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .navigationTitle("Prowlarr")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    SearchSourceMenu()
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button {
                            AppHaptics.light()
                            showingBookmarks.toggle()
                        } label: {
                            Image(systemName: showingBookmarks ? "heart.fill" : "heart")
                        }
                        .accessibilityLabel(String(localized: "只看收藏", bundle: .module, comment: "Bookmarks only"))
                        NavigationLink { ProwlarrSettingsView() } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel(String(localized: "Prowlarr 设置", bundle: .module, comment: "Prowlarr settings"))
                    }
                }
            }
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(String(localized: "种子名称", bundle: .module, comment: "Torrent name"))
            )
            .onChange(of: query) { _, _ in debounceSearch() }
            .onChange(of: category) { _, _ in
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    debounceSearch(immediate: true)
                }
            }
            .onAppear { refreshConfig() }
            .onChange(of: isActive) { _, active in
                if active { refreshConfig() }
            }
            .sheet(item: $selectedRelease) { release in
                ProwlarrReleaseSheet(release: release,
                                     isBookmarked: bookmarks.contains(release.id)) {
                    toggleBookmark(release)
                }
            }
            .toast(isPresented: $showAddedToast, type: .success,
                   message: String(localized: "已添加到下载队列", bundle: .module, comment: "Added to download queue"))
            .toast(isPresented: $showAddFailedToast, type: .error,
                   message: addFailedMessage.isEmpty
                       ? String(localized: "添加失败", bundle: .module, comment: "Add failed")
                       : addFailedMessage)
        }
    }

    private var notConfiguredView: some View {
        ContentUnavailableView {
            Label(String(localized: "先连接 Prowlarr", bundle: .module, comment: "Connect Prowlarr first"),
                  systemImage: "magnifyingglass.circle")
        } description: {
            Text(String(localized: "填写 Prowlarr 地址和 API Key，即可通过它已配置的全部索引器搜索种子，结果可直接添加到 qBittorrent。", bundle: .module,
                        comment: "Prowlarr not configured hint"))
        } actions: {
            NavigationLink(String(localized: "配置 Prowlarr", bundle: .module, comment: "Configure Prowlarr")) {
                ProwlarrSettingsView()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var categoryPicker: some View {
        Picker(String(localized: "分类", bundle: .module, comment: "Category"), selection: $category) {
            ForEach(ProwlarrSearchCategory.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var idleView: some View {
        List {
            Section {
                categoryPicker
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                ContentUnavailableView {
                    Label(String(localized: "搜索种子", bundle: .module, comment: "Search torrents"),
                          systemImage: "magnifyingglass")
                } description: {
                    Text(String(localized: "输入名称，通过 Prowlarr 的索引器搜索；结果按做种数排序。", bundle: .module,
                                comment: "Prowlarr search hint"))
                }
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
    }

    private var loadingView: some View {
        List {
            Section {
                categoryPicker
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                HStack(spacing: 10) {
                    ProgressView()
                    Text(String(localized: "正在通过索引器搜索，可能需要几十秒…", bundle: .module,
                                comment: "Searching indexers"))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var displayResults: [ProwlarrRelease] {
        showingBookmarks ? results.filter { bookmarks.contains($0.id) } : results
    }

    private var resultsView: some View {
        List {
            Section {
                categoryPicker
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            if showingBookmarks && displayResults.isEmpty {
                ContentUnavailableView(OrbixStrings.msgNoBookmarked, systemImage: "heart.slash")
                    .listRowBackground(Color.clear)
            }
            Section {
                ForEach(displayResults) { release in
                    ProwlarrReleaseRow(release: release, isBookmarked: bookmarks.contains(release.id))
                        .contentShape(Rectangle())
                        .onTapGesture { selectedRelease = release }
                        .contextMenu { contextMenu(release) }
                }
            } header: {
                Text(String(format: OrbixStrings.miscCountResults, displayResults.count))
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { debounceSearch(immediate: true) }
    }

    @ViewBuilder
    private func contextMenu(_ release: ProwlarrRelease) -> some View {
        Button { addToQueue(release) } label: {
            Label(OrbixStrings.btnAddToQueue, systemImage: "square.and.arrow.down")
        }
        Button { toggleBookmark(release) } label: {
            Label(bookmarks.contains(release.id) ? OrbixStrings.miscUnbookmark : OrbixStrings.miscBookmark,
                  systemImage: bookmarks.contains(release.id) ? "heart.fill" : "heart")
        }
        if let link = release.downloadLink {
            Button { UIPasteboard.general.string = link } label: {
                Label(OrbixStrings.btnCopyMagnet, systemImage: "doc.on.doc")
            }
        }
    }

    // MARK: - Data

    private func refreshConfig() {
        isConfigured = ArrInstanceConfig.load(.prowlarr).isConfigured
        bookmarks = Set(PersistenceService.shared.loadBookmarks())
    }

    private func debounceSearch(immediate: Bool = false) {
        searchTask?.cancel()
        let token = UUID()
        searchToken = token
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            results = []
            state = .idle
            isLoading = false
            return
        }
        guard isConfigured else { return }
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            guard !Task.isCancelled else { return }
            await runSearch(token: token)
        }
    }

    @Sendable private func runSearch(token: UUID) async {
        let q = await MainActor.run { query.trimmingCharacters(in: .whitespaces) }
        guard !q.isEmpty else { return }
        let category = await MainActor.run { self.category }
        await MainActor.run {
            guard searchToken == token else { return }
            isLoading = true
            state = .loading
        }
        do {
            let items = try await ProwlarrApi.shared.search(query: q, category: category)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard searchToken == token else { return }
                results = items
                isLoading = false
                state = items.isEmpty ? .empty : .results
            }
        } catch {
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard searchToken == token else { return }
                isLoading = false
                state = .error(FriendlyError.message(for: error))
            }
        }
    }

    private func addToQueue(_ release: ProwlarrRelease) {
        guard let link = release.downloadLink else { return }
        Task {
            do {
                _ = try await QBitApi.shared.addMagnet([link])
                await MainActor.run {
                    AppHaptics.success()
                    showAddedToast = true
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await MainActor.run { showAddedToast = false }
            } catch {
                await MainActor.run {
                    AppHaptics.error()
                    addFailedMessage = String(format: String(localized: "添加失败：%@", bundle: .module, comment: "Add failed with reason"),
                                              FriendlyError.message(for: error))
                    showAddFailedToast = true
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await MainActor.run { showAddFailedToast = false }
            }
        }
    }

    private func toggleBookmark(_ release: ProwlarrRelease) {
        if bookmarks.contains(release.id) { bookmarks.remove(release.id) }
        else { bookmarks.insert(release.id) }
        PersistenceService.shared.saveBookmarks(Array(bookmarks))
    }
}

private struct ProwlarrReleaseRow: View {
    let release: ProwlarrRelease
    let isBookmarked: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle")
                .font(.title3)
                .foregroundStyle(.purple)
                .frame(width: 32, height: 32)
                .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topLeading) {
                    if isBookmarked {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.red)
                            .offset(x: -4, y: -4)
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(release.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                HStack(spacing: 10) {
                    if let size = release.size, size > 0 {
                        Text(formatBytes(size))
                    }
                    if let seeders = release.seeders {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.up")
                            Text("\(seeders)")
                        }
                        .foregroundStyle(seeders > 0 ? Color.green : Color.secondary)
                    }
                    if let leechers = release.leechers {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.down")
                            Text("\(leechers)")
                        }
                    }
                    if let indexer = release.indexer, !indexer.isEmpty {
                        Text(indexer).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").accessibilityHidden(true)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(release.title)
    }
}

private struct ProwlarrReleaseSheet: View {
    let release: ProwlarrRelease
    let isBookmarked: Bool
    let onToggleBookmark: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showAddedToast = false
    @State private var showAddFailedToast = false
    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(release.title)
                        .font(.headline)
                    if let size = release.size, size > 0 {
                        LabeledContent(String(localized: "大小", bundle: .module, comment: "Size"), value: formatBytes(size))
                    }
                    if let seeders = release.seeders {
                        LabeledContent(String(localized: "做种 / 下载", bundle: .module, comment: "Seeders / leechers"),
                                       value: "\(seeders) / \(release.leechers ?? 0)")
                    }
                    if let indexer = release.indexer, !indexer.isEmpty {
                        LabeledContent(String(localized: "索引器", bundle: .module, comment: "Indexer"), value: indexer)
                    }
                    if let date = release.publishDateValue {
                        LabeledContent(String(localized: "发布日期", bundle: .module, comment: "Publish date"),
                                       value: date.formatted(date: .abbreviated, time: .omitted))
                    }
                    if let infoHash = release.infoHash, !infoHash.isEmpty {
                        LabeledContent("Info Hash") {
                            Text(infoHash)
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
                Section {
                    Button {
                        addToQueue()
                    } label: {
                        HStack {
                            Label(OrbixStrings.btnAddToQueue, systemImage: "square.and.arrow.down")
                                .fontWeight(.semibold)
                            Spacer()
                            if isAdding { ProgressView().controlSize(.small) }
                        }
                    }
                    .disabled(isAdding || release.downloadLink == nil)
                    if let link = release.downloadLink {
                        Button {
                            UIPasteboard.general.string = link
                            AppHaptics.success()
                        } label: {
                            Label(OrbixStrings.btnCopyMagnet, systemImage: "doc.on.doc")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(String(localized: "种子详情", bundle: .module, comment: "Torrent detail"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(OrbixStrings.btnClose) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { onToggleBookmark() } label: {
                        Image(systemName: isBookmarked ? "heart.fill" : "heart")
                            .foregroundStyle(isBookmarked ? Color.red : Color.secondary)
                    }
                    .accessibilityLabel(OrbixStrings.miscBookmark)
                }
            }
        }
        .toast(isPresented: $showAddedToast, type: .success,
               message: String(localized: "已添加到下载队列", bundle: .module, comment: "Added to download queue"))
        .toast(isPresented: $showAddFailedToast, type: .error,
               message: String(localized: "添加失败", bundle: .module, comment: "Add failed"))
    }

    private func addToQueue() {
        guard let link = release.downloadLink else { return }
        isAdding = true
        Task {
            do {
                _ = try await QBitApi.shared.addMagnet([link])
                await MainActor.run {
                    isAdding = false
                    AppHaptics.success()
                    showAddedToast = true
                }
                try? await Task.sleep(nanoseconds: 900_000_000)
                await MainActor.run { dismiss() }
            } catch {
                await MainActor.run {
                    isAdding = false
                    AppHaptics.error()
                    showAddFailedToast = true
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await MainActor.run { showAddFailedToast = false }
            }
        }
    }
}

#if DEBUG
#Preview {
    SearchView()
}
#endif
