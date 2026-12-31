import SwiftUI

struct TorrentListView: View {
    /// 分段保活后隐藏时为 false，暂停轮询但保留状态
    var isActive: Bool = true
    @State private var torrents: [TorrentInfo] = []
    @State private var filter: TorrentFilter = .all
    @State private var globalDlSpeed: Int64 = 0
    @State private var globalUpSpeed: Int64 = 0
    @State private var showAddTorrent = false
    @State private var showED2K = false
    @State private var isLoading = true
    /// Completed hashes from the previous poll; nil until the first load seeds it.
    @State private var knownCompletedHashes: Set<String>?
    @State private var showSpeedPanel = false
    @State private var gDlLimitStr = ""
    @State private var gUlLimitStr = ""
    @State private var altSpeedEnabled = false
    @State private var selectedHash: String?
    @State private var editMode: EditMode = .inactive
    @State private var selectedHashes: Set<String> = []
    @State private var showBatchDeleteAlert = false
    @State private var processingAction: String?
    @State private var showErrorToast = false
    @State private var errorToastMessage = ""
    @State private var searchText = ""
    /// 待确认「删除任务及文件」的种子（全滑/长按都先确认，不直接删）
    @State private var pendingDeleteFiles: TorrentInfo?
    /// 最近一次列表加载失败原因；无数据时显示错误态，有数据时显示横幅
    @State private var loadError: String?
    @State private var isBatchProcessing = false
    @Environment(\.scenePhase) private var scenePhase

    enum TorrentFilter: CaseIterable {
        case all
        case downloading
        case seeding
        case active
        case paused
        case completed

        var displayName: String {
            switch self {
            case .all: return OrbixStrings.filterAll
            case .downloading: return OrbixStrings.statsDownloading
            case .seeding: return OrbixStrings.statsSeeding
            case .active: return OrbixStrings.filterActive
            case .paused: return OrbixStrings.statsPaused
            case .completed: return OrbixStrings.filterCompleted
            }
        }

        var icon: String {
            switch self {
            case .all:         return "square.stack"
            case .downloading: return "arrow.down.circle.fill"
            case .seeding:     return "arrow.up.circle.fill"
            case .active:      return "bolt.circle.fill"
            case .paused:      return "pause.circle.fill"
            case .completed:   return "checkmark.circle.fill"
            }
        }
    }

    private let timer = Timer.publish(every: RefreshInterval.torrentList, on: .main, in: .common).autoconnect()
    @State private var refreshSuppressed = false
    @State private var refreshInFlight = false
    @State private var lastRefreshDate: Date?
    @State private var lastPreferencesDate: Date?
    @State private var lastErrorMessage: String?
    @Namespace private var animationNamespace

    var body: some View {
        NavigationStack {
            ZStack {
                if isLoading {
                    loadingContent
                } else if torrents.isEmpty, let loadError {
                    errorContent(loadError)
                } else if filteredTorrents.isEmpty {
                    emptyContent
                } else {
                    torrentList
                }
            }
            // 撑满屏幕，防止加载/空状态时容器收缩导致顶部过滤栏悬在屏幕中间
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom) {
                bottomInsetContent
            }
            .animation(.default, value: editMode)
            .navigationTitle(OrbixStrings.tabTorrents)
            .navigationBarTitleDisplayMode(.inline)
            // .always 固定搜索栏，避免下拉刷新时搜索栏被拉出、启动时布局跳动
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(String(localized: "搜索任务名称", bundle: .module, comment: "Search torrent name"))
            )
            .toolbar { toolbarContent }
            .onAppear { refresh() }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("orbix.radarrLibraryChanged"))) { _ in
                MoviePosterStore.shared.invalidate()
                Task { await MoviePosterStore.shared.refresh(for: torrents) }
            }
            .onReceive(timer) { _ in
                guard isActive, !refreshSuppressed else { return }
                // 没有活动种子时降到约 10 秒一次，避免空转请求
                if !torrents.contains(where: { $0.isActive }),
                   let lastRefreshDate, Date().timeIntervalSince(lastRefreshDate) < 10 {
                    return
                }
                refresh()
            }
            .onChange(of: isActive) { _, active in
                if active { refresh() }
            }
            .onChange(of: scenePhase) { _, newPhase in
                refreshSuppressed = newPhase != .active
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    if let loadError, !torrents.isEmpty {
                        errorBanner(loadError)
                    }
                    filterBar
                }
            }
        }
        .sheet(isPresented: $showED2K) { ED2KDownloadsView(movieID: nil) }
        .sheet(isPresented: $showAddTorrent) {
            AddTorrentView()
        }
        .sheet(isPresented: $showSpeedPanel) {
            speedPanel
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .alert(OrbixStrings.miscDeleteTorrentTitle, isPresented: $showBatchDeleteAlert) {
                Button(OrbixStrings.btnDeleteTaskFiles, role: .destructive) { executeBatchDelete(deleteFiles: true) }
                Button(OrbixStrings.btnDeleteTaskOnly, role: .destructive) { executeBatchDelete(deleteFiles: false) }
                Button(OrbixStrings.btnDeleteWithLibrary, role: .destructive) { executeBatchDelete(deleteFiles: true, library: true) }
                Button(OrbixStrings.btnCancel, role: .cancel) {}
            } message: {
                Text(String(format: OrbixStrings.infoBatchDeleteConfirm, selectedHashes.count)
                     + String(localized: "选择「删除任务及文件」将同时删除全部文件，此操作不可恢复。", bundle: .module, comment: "Batch delete files irreversible"))
        }
        .confirmationDialog(
            OrbixStrings.btnDeleteTaskFiles,
            isPresented: Binding(get: { pendingDeleteFiles != nil },
                                 set: { if !$0 { pendingDeleteFiles = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeleteFiles
        ) { torrent in
            Button(OrbixStrings.btnDeleteTaskFiles, role: .destructive) {
                pendingDeleteFiles = nil
                executeSingleAction(.deleteFiles, torrent)
            }
            Button(OrbixStrings.btnCancel, role: .cancel) { pendingDeleteFiles = nil }
        } message: { torrent in
            Text(String(format: String(localized: "将删除「%@」（%@）的任务和全部文件，此操作不可恢复。", bundle: .module, comment: "Delete task and files confirmation"),
                        torrent.name, formatBytes(torrent.size)))
        }
        .toast(isPresented: $showErrorToast, type: .error, message: errorToastMessage)
    }

    // MARK: - Torrent List
    private var torrentList: some View {
        List(selection: $selectedHashes) {
            if filter == .all {
                ForEach(statusGroups) { group in
                    Section {
                        ForEach(group.torrents) { torrent in
                            torrentRowView(torrent)
                        }
                    } header: {
                        HStack {
                            Text(group.title)
                            Spacer()
                            Text("\(group.torrents.count)")
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                Section {
                    ForEach(filteredTorrents) { torrent in
                        torrentRowView(torrent)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $editMode)
        .refreshable { await manualRefresh() }
        .navigationDestination(item: $selectedHash) { hash in
            // 相册式滑动 — 在详情页左右滑动即可切换相邻种子
            TorrentDetailPagerView(
                hashes: visibleHashes,
                initialHash: hash
            )
        }
    }

    /// 与列表可见顺序一致（全部过滤时按状态分组展开）
    private var visibleHashes: [String] {
        filter == .all
            ? statusGroups.flatMap { $0.torrents.map(\.hash) }
            : filteredTorrents.map(\.hash)
    }

    @ViewBuilder
    private func torrentRowView(_ torrent: TorrentInfo) -> some View {
        let isProcessing = processingAction == torrent.hash
        let row = TorrentRow(torrent: torrent)
            .overlay(alignment: .trailing) {
                if isProcessing {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.trailing, 4)
                }
            }
            .opacity(isProcessing ? 0.55 : 1)
            .disabled(isProcessing)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    pendingDeleteFiles = torrent
                } label: {
                    Label(OrbixStrings.btnDeleteTaskFiles, systemImage: "trash.fill")
                }
                Button(role: .destructive) {
                    executeSingleAction(.deleteTask, torrent)
                } label: {
                    Label(OrbixStrings.btnDeleteTaskOnly, systemImage: "trash")
                }
                .tint(.orange)
                deleteLibraryButton(torrent)
            }
            .swipeActions(edge: .leading) {
                Button {
                    executeSingleAction(torrent.statusBadge.isPaused ? .start : .stop, torrent)
                } label: {
                    Label(
                        torrent.statusBadge.isPaused ? OrbixStrings.btnStart : OrbixStrings.btnPause,
                        systemImage: torrent.statusBadge.isPaused ? "play.fill" : "pause.fill"
                    )
                }
                .tint(torrent.statusBadge.isPaused ? .green : .orange)
            }
            .contextMenu { contextMenuItems(for: torrent) }
            .accessibilityAction(named: Text(torrent.statusBadge.isPaused ? OrbixStrings.btnStart : OrbixStrings.btnPause)) {
                executeSingleAction(torrent.statusBadge.isPaused ? .start : .stop, torrent)
            }
            .tag(torrent.hash)

        // 编辑模式下由 List 原生处理选择，非编辑模式点按进入详情
        if editMode == .inactive {
            row
                .contentShape(Rectangle())
                .onTapGesture {
                    AppHaptics.light()
                    selectedHash = torrent.hash
                }
        } else {
            row
        }
    }

    // MARK: - Status Groups
    private struct StatusGroup: Identifiable {
        let id: String
        let title: String
        let torrents: [TorrentInfo]
    }

    private var statusGroups: [StatusGroup] {
        let list = filteredTorrents
        var buckets: [(id: String, title: String, items: [TorrentInfo])] = [
            ("error", OrbixStrings.statsError, []),
            ("downloading", OrbixStrings.statsDownloading, []),
            ("seeding", OrbixStrings.statsSeeding, []),
            ("paused", OrbixStrings.statsPaused, []),
            ("completed", OrbixStrings.filterCompleted, []),
            ("other", String(localized: "其他", bundle: .module, comment: "Other"), [])
        ]
        for t in list {
            let badge = t.statusBadge
            let index: Int
            if badge.isError {
                index = 0
            } else if badge.isDownloadRelated && !badge.isPaused {
                index = 1
            } else if badge.isUploadRelated && !badge.isPaused {
                index = 2
            } else if badge.isPaused && !t.isCompleted {
                index = 3
            } else if t.isCompleted {
                index = 4
            } else {
                index = 5
            }
            buckets[index].items.append(t)
        }
        return buckets
            .filter { !$0.items.isEmpty }
            .map { StatusGroup(id: $0.id, title: $0.title, torrents: $0.items) }
    }

    private var loadingContent: some View {
        ProgressView()
            .controlSize(.large)
            .transition(.opacity)
    }

    @ViewBuilder
    private var emptyContent: some View {
        if !searchText.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: String(format: String(localized: "没有找到「%@」", bundle: .module, comment: "No search results"), searchText),
                subtitle: String(localized: "换个关键词，或清除搜索查看全部任务。", bundle: .module, comment: "Clear search hint"),
                actionTitle: String(localized: "清除搜索", bundle: .module, comment: "Clear search"),
                action: { searchText = "" }
            )
        } else if filter != .all {
            EmptyStateView(
                icon: "line.3.horizontal.decrease.circle",
                title: OrbixStrings.msgNoMatchingTorrents,
                subtitle: String(localized: "当前筛选下没有任务，清除筛选查看全部。", bundle: .module, comment: "Clear filter hint"),
                actionTitle: String(localized: "清除筛选", bundle: .module, comment: "Clear filter"),
                action: { withAnimation(.snappy) { filter = .all } }
            )
        } else {
            EmptyStateView(
                icon: "tray",
                title: OrbixStrings.msgNoTorrents,
                subtitle: String(localized: "点击右上角 + 添加新任务，或去搜索发现资源。", bundle: .module, comment: "No torrents hint"),
                actionTitle: OrbixStrings.navAddTorrent,
                action: { showAddTorrent = true },
                secondaryActionTitle: String(localized: "去发现", bundle: .module, comment: "Go discover"),
                secondaryAction: {
                    NotificationCenter.default.post(name: Notification.Name("orbix.switchSegment"), object: 2)
                }
            )
        }
    }

    private func errorContent(_ message: String) -> some View {
        EmptyStateView(
            icon: "wifi.exclamationmark",
            title: String(localized: "加载失败", bundle: .module, comment: "Load failed"),
            subtitle: message,
            actionTitle: OrbixStrings.btnRetry,
            action: { isLoading = true; refresh() }
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button(OrbixStrings.btnRetry) { refresh() }
                .font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.14))
        .accessibilityElement(children: .combine)
    }

    private func showActionError(_ error: Error) {
        errorToastMessage = String(format: String(localized: "操作失败：%@", bundle: .module, comment: "Operation failed"),
                                   FriendlyError.message(for: error))
        showErrorToast = true
        AppHaptics.error()
    }

    private var isEditing: Bool { editMode == .active }

    private var bottomInsetContent: some View {
        VStack(spacing: 8) {
            if isEditing && !selectedHashes.isEmpty {
                batchActionBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if !isEditing && (globalDlSpeed > 0 || globalUpSpeed > 0) {
                GlobalSpeedPill(dl: globalDlSpeed, up: globalUpSpeed)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button {
                AppHaptics.medium()
                withAnimation {
                    if isEditing {
                        selectedHashes.removeAll()
                        editMode = .inactive
                    } else {
                        editMode = .active
                    }
                }
            } label: {
                Text(isEditing ? OrbixStrings.btnDone : OrbixStrings.btnEdit)
                    .fontWeight(.medium)
            }
        }
        ToolbarItem(placement: .navigationBarLeading) {
            if !isEditing {
                Button { showSpeedPanel = true } label: {
                    Image(systemName: altSpeedEnabled ? "tortoise.fill" : "speedometer")
                        .foregroundStyle(altSpeedEnabled ? Color.orange : Color.accentColor)
                }
                .accessibilityLabel(OrbixStrings.sectionGlobalSpeedLimit)
            } else {
                Button {
                    AppHaptics.selection()
                    if selectedHashes.count == filteredTorrents.count {
                        selectedHashes.removeAll()
                    } else {
                        selectedHashes = Set(filteredTorrents.map(\.hash))
                    }
                } label: {
                    Text(selectedHashes.count == filteredTorrents.count ? OrbixStrings.btnDeselectAll : OrbixStrings.btnSelectAll)
                        .fontWeight(.medium)
                }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            if !isEditing {
                Menu {
                    Button { showAddTorrent = true } label: {
                        Label { Text(OrbixStrings.navAddTorrent) } icon: { Image(systemName: "link") }
                    }
                    Button { showED2K = true } label: {
                        Label("ED2K 下载", systemImage: "arrow.down.circle")
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(OrbixStrings.navAddTorrent)
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TorrentFilter.allCases, id: \.self) { f in
                    filterChip(f)
                        // 一屏恰好并排 4 个，其余向右滑动查看
                        .containerRelativeFrame(.horizontal, count: 4, spacing: 8)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 8)
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func filterChip(_ f: TorrentFilter) -> some View {
        let isSelected = filter == f
        let itemCount = count(for: f)
        return Button {
            AppHaptics.selection()
            withAnimation(.snappy) { filter = f }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: f.icon)
                    .font(.caption)
                Text(f.displayName)
                if itemCount > 0 {
                    Text("\(itemCount)")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .lineLimit(1)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(
                ZStack {
                    if isSelected {
                        Capsule()
                            .fill(Color.accentColor)
                            .matchedGeometryEffect(id: "filterPill", in: animationNamespace)
                    } else {
                        Capsule()
                            .fill(Color(.secondarySystemFill))
                    }
                }
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(f.displayName)
        .accessibilityValue("\(itemCount)")
    }

    // MARK: - Context Menu
    @ViewBuilder
    private func contextMenuItems(for torrent: TorrentInfo) -> some View {
        if torrent.statusBadge.isPaused {
            Button {
                executeSingleAction(.start, torrent)
            } label: {
                Label(OrbixStrings.btnStart, systemImage: "play.fill")
            }
        } else if torrent.isActive {
            Button {
                executeSingleAction(.stop, torrent)
            } label: {
                Label(OrbixStrings.btnPause, systemImage: "pause.fill")
            }
        }

        if !torrent.statusBadge.isError {
            Button {
                executeSingleAction(.force, torrent)
            } label: {
                Label(OrbixStrings.btnForce, systemImage: "bolt.fill")
            }
        }

        Button {
            executeSingleAction(.recheck, torrent)
        } label: {
            Label(OrbixStrings.btnRecheck, systemImage: "checkmark.shield.fill")
        }

        Button {
            executeSingleAction(.announce, torrent)
        } label: {
            Label(OrbixStrings.btnAnnounce, systemImage: "antenna.radiowaves.left.and.right")
        }

        Divider()

        Button(role: .destructive) {
            executeSingleAction(.deleteTask, torrent)
        } label: {
            Label(OrbixStrings.btnDeleteTaskOnly, systemImage: "trash")
        }

        Button(role: .destructive) {
            pendingDeleteFiles = torrent
        } label: {
            Label(OrbixStrings.btnDeleteTaskFiles, systemImage: "trash.fill")
        }
        deleteLibraryButton(torrent)
    }

    private func deleteLibraryButton(_ torrent: TorrentInfo) -> some View {
        Button(role: .destructive) {
            executeSingleAction(.deleteLibrary, torrent)
        } label: {
            Label(OrbixStrings.btnDeleteWithLibrary, systemImage: "trash.circle.fill")
        }
        .tint(.purple)
    }

    // MARK: - Single Action
    private enum SingleActionType {
        case start, stop, force, recheck, announce, deleteTask, deleteFiles, deleteLibrary
    }

    private func executeSingleAction(_ type: SingleActionType, _ torrent: TorrentInfo) {
        AppHaptics.medium()
        processingAction = torrent.hash

        Task {
            do {
                switch type {
                case .start:
                    try await QBitApi.shared.startTorrent(torrent.hash)
                case .stop:
                    try await QBitApi.shared.stopTorrent(torrent.hash)
                case .force:
                    try await QBitApi.shared.forceStartTorrent(torrent.hash)
                case .recheck:
                    try await QBitApi.shared.recheckTorrent(torrent.hash)
                case .announce:
                    try await QBitApi.shared.reannounceTorrent(torrent.hash)
                case .deleteTask:
                    try await QBitApi.shared.deleteTorrent(torrent.hash, deleteFiles: false)
                    await MainActor.run {
                        withAnimation(.default) {
                            self.torrents.removeAll { $0.hash == torrent.hash }
                        }
                    }
                case .deleteLibrary:
                    try await QBitApi.shared.deleteWithLibrary([torrent.hash])
                    torrents.removeAll { $0.hash == torrent.hash }
                case .deleteFiles:
                    try await QBitApi.shared.deleteTorrent(torrent.hash, deleteFiles: true)
                    await MainActor.run {
                        withAnimation(.default) {
                            self.torrents.removeAll { $0.hash == torrent.hash }
                        }
                    }
                }
                await MainActor.run { processingAction = nil }
                if type != .deleteTask && type != .deleteFiles {
                    refresh()
                }
                AppHaptics.success()
            } catch {
                await MainActor.run {
                    processingAction = nil
                    showActionError(error)
                }
            }
        }
    }

    // MARK: - Batch Actions
    private var batchActionBar: some View {
        HStack(spacing: 12) {
            Text(String(format: OrbixStrings.miscSelectedCount, selectedHashes.count))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer()

            if isBatchProcessing {
                ProgressView().controlSize(.small)
            }

            Button {
                executeBatchAction(.stop)
            } label: {
                Label(OrbixStrings.btnBatchPause, systemImage: "pause.fill")
                    .font(.footnote.weight(.medium))
            }
            .tint(.orange)

            Button {
                executeBatchAction(.start)
            } label: {
                Label(OrbixStrings.btnBatchResume, systemImage: "play.fill")
                    .font(.footnote.weight(.medium))
            }
            .tint(.green)

            Button(role: .destructive) {
                showBatchDeleteAlert = true
            } label: {
                Label(OrbixStrings.btnBatchDelete, systemImage: "trash")
                    .font(.footnote.weight(.medium))
            }
            .tint(.red)
        }
        .disabled(isBatchProcessing)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func executeBatchAction(_ type: SingleActionType) {
        AppHaptics.medium()
        isBatchProcessing = true
        let hashes = selectedHashes.joined(separator: "|")

        Task {
            do {
                switch type {
                case .start:
                    try await QBitApi.shared.startTorrent(hashes)
                case .stop:
                    try await QBitApi.shared.stopTorrent(hashes)
                default:
                    break
                }
                await MainActor.run {
                    isBatchProcessing = false
                    selectedHashes.removeAll()
                }
                refresh()
                AppHaptics.success()
            } catch {
                await MainActor.run {
                    isBatchProcessing = false
                    showActionError(error)
                }
            }
        }
    }

    private func executeBatchDelete(deleteFiles: Bool, library: Bool = false) {
        AppHaptics.heavy()
        isBatchProcessing = true
        let selection = selectedHashes

        Task {
            do {
                if library {
                    try await QBitApi.shared.deleteWithLibrary(selection)
                } else {
                    try await QBitApi.shared.deleteTorrent(selection.joined(separator: "|"), deleteFiles: deleteFiles)
                }
                await MainActor.run {
                    isBatchProcessing = false
                    withAnimation(.default) {
                        torrents.removeAll { selection.contains($0.hash) }
                        selectedHashes.subtract(selection)
                    }
                }
                AppHaptics.success()
            } catch {
                await MainActor.run {
                    isBatchProcessing = false
                    refresh()
                    showActionError(error)
                }
            }
        }
    }

    // MARK: - Filter & Sort

    private func applyFilter(_ f: TorrentFilter, to list: [TorrentInfo]) -> [TorrentInfo] {
        switch f {
        case .all: list
        case .downloading: list.filter { $0.statusBadge.isDownloadRelated }
        case .seeding: list.filter { $0.statusBadge.isUploadRelated }
        case .active: list.filter { $0.isActive }
        case .paused: list.filter { $0.statusBadge.isPaused }
        case .completed: list.filter { $0.isCompleted }
        }
    }

    private var searchedTorrents: [TorrentInfo] {
        guard !searchText.isEmpty else { return torrents }
        return torrents.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private func count(for f: TorrentFilter) -> Int {
        applyFilter(f, to: searchedTorrents).count
    }

    private var filteredTorrents: [TorrentInfo] {
        applyFilter(filter, to: searchedTorrents)
            .sorted { $0.addedOn > $1.addedOn }
    }

    /// Posts orbix.downloadCompleted when a torrent newly reaches 100%
    /// while the list is polling, so the host app can scan Jellyfin.
    private func noteCompleted(in list: [TorrentInfo]) {
        let completed = Set(list.filter { $0.progress >= 1.0 }.map { $0.hash.lowercased() })
        let fresh = CompletionTracker.newlyCompleted(previous: knownCompletedHashes, current: completed)
        knownCompletedHashes = completed
        guard !fresh.isEmpty else { return }
        NotificationCenter.default.post(
            name: Notification.Name("orbix.downloadCompleted"),
            object: nil
        )
    }

    private func refresh() {
        // 防叠加：上一轮没回来时跳过，避免旧结果覆盖新结果
        guard !refreshInFlight else { return }
        refreshInFlight = true
        // 偏好设置变化很少，30 秒才拉一次
        let shouldFetchPreferences = lastPreferencesDate.map { Date().timeIntervalSince($0) >= 30 } ?? true
        Task {
            defer { Task { @MainActor in refreshInFlight = false } }
            do {
                let list = try await QBitApi.shared.getTorrents()
                let transfer = try? await QBitApi.shared.getTransferInfo()
                let prefs: [String: Any]? = shouldFetchPreferences
                    ? (try? await QBitApi.shared.getPreferences()) : nil

                await MainActor.run {
                    self.torrents = list
                    self.noteCompleted(in: list)
                    Task { await MoviePosterStore.shared.refresh(for: list) }
                    self.globalDlSpeed = transfer?.dlInfoSpeed ?? 0
                    self.globalUpSpeed = transfer?.upInfoSpeed ?? 0
                    if let p = prefs {
                        self.lastPreferencesDate = Date()
                        self.altSpeedEnabled = p["alt_speed_limit_enabled"] as? Bool ?? false
                        if gDlLimitStr.isEmpty, let dl = p["dl_limit"] as? Int64, dl > 0 {
                            gDlLimitStr = "\(dl / 1024)"
                        }
                        if gUlLimitStr.isEmpty, let ul = p["up_limit"] as? Int64, ul > 0 {
                            gUlLimitStr = "\(ul / 1024)"
                        }
                    }
                    self.isLoading = false
                    self.lastRefreshDate = Date()
                    self.lastErrorMessage = nil
                    self.loadError = nil
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.lastRefreshDate = Date()
                    let message = String(format: String(localized: "获取种子列表失败: %@", bundle: .module, comment: "Failed to fetch torrent list: error"), FriendlyError.message(for: error))
                    self.loadError = message
                    // 无数据时已有整页错误态，不再叠 toast；有数据时同一错误只弹一次
                    if !self.torrents.isEmpty, message != self.lastErrorMessage {
                        self.lastErrorMessage = message
                        self.errorToastMessage = message
                        self.showErrorToast = true
                    }
                }
            }
        }
    }
    
    @Sendable private func manualRefresh() async {
        let alreadyRefreshing = await MainActor.run { () -> Bool in
            if refreshInFlight { return true }
            refreshInFlight = true
            return false
        }
        guard !alreadyRefreshing else { return }
        defer { Task { @MainActor in refreshInFlight = false } }
        do {
            let list = try await QBitApi.shared.getTorrents()
            let transfer = try? await QBitApi.shared.getTransferInfo()
            await MainActor.run {
                self.torrents = list
                self.noteCompleted(in: list)
                self.loadError = nil
                self.lastErrorMessage = nil
                Task { await MoviePosterStore.shared.refresh(for: list) }
                self.globalDlSpeed = transfer?.dlInfoSpeed ?? 0
                self.globalUpSpeed = transfer?.upInfoSpeed ?? 0
            }
        } catch {
            await MainActor.run {
                let message = String(format: String(localized: "获取种子列表失败: %@", bundle: .module, comment: "Failed to fetch torrent list: error"), FriendlyError.message(for: error))
                self.loadError = message
                if !self.torrents.isEmpty {
                    self.errorToastMessage = message
                    self.showErrorToast = true
                }
            }
        }
    }

    // MARK: - Speed Control Panel
    private var speedPanel: some View {
        NavigationStack {
            List {
                Section {
                    // Custom binding: only a user toggle hits the server.
                    // refresh() writing the server's value back into
                    // altSpeedEnabled must not re-trigger a toggle.
                    Toggle(isOn: Binding(
                        get: { altSpeedEnabled },
                        set: { newValue in
                            guard newValue != altSpeedEnabled else { return }
                            altSpeedEnabled = newValue
                            Task {
                                do {
                                    try await QBitApi.shared.toggleSpeedLimitsMode()
                                    AppHaptics.success()
                                } catch {
                                    await MainActor.run {
                                        altSpeedEnabled = !newValue
                                        showActionError(error)
                                    }
                                }
                            }
                        }
                    )) {
                        Label(OrbixStrings.labelAltSpeedMode, systemImage: "tortoise")
                    }
                } header: {
                    Text(OrbixStrings.sectionMode)
                } footer: {
                    Text(OrbixStrings.infoAltSpeedHint)
                }

                SpeedLimitSection(
                    sectionTitle: OrbixStrings.sectionGlobalSpeedLimit,
                    footerText: OrbixStrings.infoEmptyZeroGlobalHint,
                    dlLimitStr: $gDlLimitStr,
                    ulLimitStr: $gUlLimitStr,
                    onApply: {
                        Task {
                            do {
                                let dl = Int64(gDlLimitStr) ?? -1
                                let ul = Int64(gUlLimitStr) ?? -1
                                if let bytes = speedLimitBytesPerSecond(kilobytesPerSecond: dl) {
                                    try await QBitApi.shared.setGlobalDownloadLimit(bytes)
                                }
                                if let bytes = speedLimitBytesPerSecond(kilobytesPerSecond: ul) {
                                    try await QBitApi.shared.setGlobalUploadLimit(bytes)
                                }
                                AppHaptics.success()
                            } catch {
                                await MainActor.run { showActionError(error) }
                            }
                        }
                    }
                )
            }
            .listStyle(.insetGrouped)
            .navigationTitle(OrbixStrings.navGlobalControl)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(OrbixStrings.btnDone) { showSpeedPanel = false }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    TorrentListView()
}
#endif

