import SwiftUI

struct StatsView: View {
    /// 分段保活后隐藏时为 false，暂停轮询但保留状态
    var isActive: Bool = true
    @State private var transfer: TransferInfo?
    @State private var serverState: ServerState?
    @State private var torrents: [TorrentInfo] = []
    @State private var isLoading = true
    @State private var serverVersion: String = ""
    @State private var refreshSuppressed = false
    @State private var firstLoad = true
    @State private var refreshInFlight = false
    @State private var storageUpdatedAt: Date?
    @State private var storageRequestedAt = Date.distantPast
    /// 最近一次刷新失败原因；已有数据时保留旧数据并在顶部横幅提示
    @State private var loadError: String?
    @State private var hasLoadedOnce = false
    @Environment(\.scenePhase) private var scenePhase

    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                if firstLoad && loadError == nil {
                    ProgressView()
                        .controlSize(.large)
                } else if !hasLoadedOnce, let loadError {
                    EmptyStateView(
                        icon: "wifi.exclamationmark",
                        title: String(localized: "加载失败", bundle: .module, comment: "Load failed"),
                        subtitle: loadError,
                        actionTitle: OrbixStrings.btnRetry,
                        action: { retryLoad() }
                    )
                } else {
                    List {
                        if let loadError {
                            Section {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.orange)
                                    Text(loadError)
                                        .font(.footnote)
                                    Spacer(minLength: 0)
                                    Button(OrbixStrings.btnRetry) { refresh() }
                                        .font(.footnote.weight(.semibold))
                                }
                            }
                        }
                        speedSection
                        historySection
                        sessionSection
                        serverInfoSection
                        torrentStatusSection
                        serverSection
                    }
                    .listStyle(.insetGrouped)
                    .refreshable { refresh() }
                    .transaction { t in
                        if !firstLoad && !isLoading {
                            t.disablesAnimations = true
                        }
                    }
                }
            }
            .navigationTitle(OrbixStrings.navTransferStats)
            .onAppear { refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .orbixStorageUpdated)) { notification in
                guard let sample = notification.object as? StorageSample,
                      sample.requestedAt >= storageRequestedAt else { return }
                serverState = sample.state
                storageRequestedAt = sample.requestedAt
                storageUpdatedAt = Date()
            }
            .onReceive(timer) { _ in
                guard isActive, !refreshSuppressed else { return }
                refresh()
            }
            .onChange(of: isActive) { _, active in
                if active { refresh() }
            }
            .onChange(of: scenePhase) { _, phase in
                refreshSuppressed = phase != .active
            }
        }
    }

    // MARK: - Speed

    private var speedSection: some View {
        Section(String(localized: "当前速度", bundle: .module, comment: "Current speed")) {
            statRow(icon: "arrow.down", color: .blue,
                    label: String(localized: "下载速度", bundle: .module, comment: "Download speed"),
                    value: transfer.flatMap { formatSpeed($0.dlInfoSpeed) } ?? "0 B/s")
            statRow(icon: "arrow.up", color: .green,
                    label: String(localized: "上传速度", bundle: .module, comment: "Upload speed"),
                    value: transfer.flatMap { formatSpeed($0.upInfoSpeed) } ?? "0 B/s")
        }
    }

    // MARK: - Server
    private var serverSection: some View {
        Section(String(localized: "服务器", bundle: .module, comment: "Server")) {
            statRow(icon: "server.rack", color: .blue,
                    label: "qBittorrent",
                    value: serverVersion.isEmpty ? "—" : serverVersion)
        }
    }

    // MARK: - History Stats
    @ViewBuilder
    private var historySection: some View {
        if let s = serverState {
            Section(String(localized: "历史统计", bundle: .module, comment: "History stats")) {
                statRow(icon: "arrow.down.circle.fill", color: .blue,
                        label: String(localized: "总下载量", bundle: .module, comment: "Total downloaded"),
                        value: formatBytes(s.alltimeDl))
                statRow(icon: "arrow.up.circle.fill", color: .green,
                        label: String(localized: "总上传量", bundle: .module, comment: "Total uploaded"),
                        value: formatBytes(s.alltimeUl))
                statRow(icon: "chart.line.uptrend.xyaxis", color: .orange,
                        label: String(localized: "分享率", bundle: .module, comment: "Ratio"),
                        value: s.globalRatio ?? "—")
            }
        }
    }

    // MARK: - Current Session
    private var sessionSection: some View {
        let t = transfer
        return Section(String(localized: "当前会话", bundle: .module, comment: "Current session")) {
            statRow(icon: "tray.and.arrow.down", color: .blue,
                    label: String(localized: "已下载", bundle: .module, comment: "Downloaded"),
                    value: t.flatMap { formatBytes($0.dlInfoData) } ?? "—")
            statRow(icon: "tray.and.arrow.up", color: .green,
                    label: String(localized: "已上传", bundle: .module, comment: "Uploaded"),
                    value: t.flatMap { formatBytes($0.upInfoData) } ?? "—")
        }
    }

    // MARK: - Server Info
    private var serverInfoSection: some View {
        Section(String(localized: "服务器信息", bundle: .module, comment: "Server info")) {
            statRow(icon: "internaldrive", color: .blue,
                    label: String(localized: "下载磁盘可用空间", bundle: .module, comment: "Free disk space"),
                    value: freeSpaceText)
            if let storageUpdatedAt {
                LabeledContent(String(localized: "空间更新时间", bundle: .module, comment: "Free space updated")) {
                    Text(storageUpdatedAt, style: .relative).foregroundStyle(.secondary)
                }
            }
            statRow(icon: "point.3.connected.trianglepath.dotted",
                    color: connectionColor(connectionStatus),
                    label: String(localized: "总连接数", bundle: .module, comment: "Total connections"),
                    value: serverState.map { "\($0.totalPeerConnections)" } ?? "—")
            statRow(icon: "hourglass", color: .orange,
                    label: String(localized: "队列IO任务", bundle: .module, comment: "Queue IO jobs"),
                    value: serverState.map { "\($0.queuedIoJobs)" } ?? "—")
            statRow(icon: "network", color: .blue,
                    label: String(localized: "DHT 节点", bundle: .module, comment: "DHT nodes"),
                    value: dhtNodesText)
            statRow(icon: "antenna.radiowaves.left.and.right",
                    color: connectionColor(connectionStatus),
                    label: String(localized: "连接状态", bundle: .module, comment: "Connection status"),
                    value: connectionStatus.isEmpty ? "—" : connectionStatusText(connectionStatus))
        }
    }

    // MARK: - Torrent Status
    private var torrentStatusSection: some View {
        let dl = torrents.filter { $0.statusBadge == .downloading || $0.statusBadge == .metaDL }.count
        let up = torrents.filter { $0.statusBadge == .uploading || $0.statusBadge == .stalledUP }.count
        let paused = torrents.filter { $0.statusBadge.isPaused }.count
        let errored = torrents.filter { $0.statusBadge.isError }.count

        return Section(String(localized: "种子状态", bundle: .module, comment: "Torrent status")) {
            statRow(icon: "square.stack", color: .primary,
                    label: String(localized: "种子总数", bundle: .module, comment: "Total torrents"),
                    value: "\(torrents.count)")
            statRow(icon: "arrow.down.circle", color: .blue,
                    label: OrbixStrings.statsDownloading,
                    value: "\(dl)")
            statRow(icon: "arrow.up.circle", color: .green,
                    label: OrbixStrings.statsSeeding,
                    value: "\(up)")
            statRow(icon: "pause.circle", color: .secondary,
                    label: OrbixStrings.statsPaused,
                    value: "\(paused)")
            statRow(icon: "exclamationmark.circle", color: .red,
                    label: OrbixStrings.statsError,
                    value: "\(errored)")
        }
    }

    // MARK: - Computed Values
    private var freeSpaceText: String {
        if let s = serverState { return s.freeSpaceOnDisk >= 0 ? formatBytes(s.freeSpaceOnDisk) : "—" }
        if let t = transfer, let v = t.freeSpaceOnDisk { return formatBytes(v) }
        return "—"
    }

    private var dhtNodesText: String {
        if let s = serverState { return "\(s.dhtNodes)" }
        if let t = transfer, let v = t.dhtNodes { return "\(v)" }
        return "—"
    }

    private var connectionStatus: String {
        if let s = serverState, !s.connectionStatus.isEmpty { return s.connectionStatus }
        if let t = transfer, let v = t.connectionStatus, !v.isEmpty { return v }
        return ""
    }

    // MARK: - Helpers

    private func statRow(icon: String, color: Color, label: String, value: String) -> some View {
        LabeledContent {
            Text(value)
                .monospacedDigit()
        } label: {
            Label {
                Text(label)
            } icon: {
                Image(systemName: icon)
                    .foregroundStyle(color)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    private func connectionColor(_ status: String) -> Color {
        switch status.lowercased() {
        case "connected": return .green
        case "firewalled": return .orange
        default: return .red
        }
    }

    private func connectionStatusText(_ status: String) -> String {
        switch status.lowercased() {
        case "connected": return String(localized: "已连接", bundle: .module, comment: "Connected")
        case "firewalled": return String(localized: "防火墙", bundle: .module, comment: "Firewalled")
        default: return String(localized: "未连接", bundle: .module, comment: "Disconnected")
        }
    }

    private func retryLoad() {
        firstLoad = true
        loadError = nil
        refresh()
    }

    // MARK: - Data
    private func refresh() {
        guard !refreshInFlight else { return }
        refreshInFlight = true
        let requestedAt = Date()
        Task {
            defer { refreshInFlight = false }
            do {
                async let tTask = QBitApi.shared.getTransferInfo()
                async let sTask = QBitApi.shared.syncMainData(rid: 0)
                async let lTask = QBitApi.shared.getTorrents()
                async let vTask = QBitApi.shared.getAppVersion()

                let t = try await tTask
                let sync = try? await sTask
                let list = try await lTask
                let ver = try? await vTask

                await MainActor.run {
                    transfer = t
                    if requestedAt >= storageRequestedAt, let state = sync?.serverState ?? t?.serverState {
                        serverState = state
                        storageRequestedAt = requestedAt
                        storageUpdatedAt = Date()
                    }
                    torrents = list
                    serverVersion = ver ?? ""
                    isLoading = false
                    firstLoad = false
                    hasLoadedOnce = true
                    loadError = nil
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    firstLoad = false
                    // 保留旧数据，只更新错误横幅
                    loadError = String(format: String(localized: "刷新统计失败：%@", bundle: .module, comment: "Stats refresh failed"),
                                       FriendlyError.message(for: error))
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    StatsView()
}
#endif
