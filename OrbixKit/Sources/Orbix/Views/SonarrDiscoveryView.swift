import SwiftUI

struct SonarrSettingsView: View {
    var body: some View {
        ArrInstanceSettingsView(
            service: .sonarr,
            systemImage: "tv.fill",
            gradientColors: [.blue, .cyan],
            urlPlaceholder: "http://192.168.1.10:8989",
            apiKeyHint: String(localized: "在 Sonarr 网页端「设置 → 通用 → 安全」中查看。尚未安装 Sonarr 时可先跳过，剧集功能在配置后可用。", bundle: .module,
                               comment: "Where to find Sonarr API key")
        ) { config in
            try await SonarrApi.shared.systemStatus(config: config)
        }
    }
}

/// 发现页「剧集」分段：Sonarr 剧集搜索。未配置时引导去设置，不报错。
struct SonarrDiscoveryView: View {
    @State private var query = ""
    @State private var results: [SonarrSeries] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedSeries: SonarrSeries?
    @State private var searchTask: Task<Void, Never>?
    @State private var isConfigured = ArrInstanceConfig.load(.sonarr).isConfigured

    var body: some View {
        Group {
            if !isConfigured {
                ContentUnavailableView {
                    Label(String(localized: "先连接 Sonarr", bundle: .module, comment: "Connect Sonarr first"),
                          systemImage: "tv")
                } description: {
                    Text(String(localized: "填写 Sonarr 地址和 API Key，即可搜索剧集、添加监控并抓取单集或整季资源。尚未安装 Sonarr 时，电影功能不受影响。", bundle: .module,
                                comment: "Sonarr not configured hint"))
                } actions: {
                    NavigationLink(String(localized: "配置 Sonarr", bundle: .module, comment: "Configure Sonarr")) {
                        SonarrSettingsView()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if isLoading && results.isEmpty {
                ProgressView(String(localized: "正在搜索剧集…", bundle: .module, comment: "Searching series"))
            } else if let errorMessage, results.isEmpty {
                ContentUnavailableView {
                    Label(String(localized: "搜索失败", bundle: .module, comment: "Search failed"),
                          systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button(String(localized: "重试", bundle: .module, comment: "Retry")) { debounceSearch() }
                        .buttonStyle(.borderedProminent)
                }
            } else if query.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView {
                    Label(String(localized: "搜索剧集", bundle: .module, comment: "Search series"),
                          systemImage: "tv")
                } description: {
                    Text(String(localized: "输入剧名，通过 Sonarr 搜索并添加监控。", bundle: .module,
                                comment: "Sonarr search hint"))
                }
            } else if results.isEmpty && !isLoading {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    Section(String(format: OrbixStrings.miscCountResults, results.count)) {
                        ForEach(results) { series in
                            Button {
                                AppHaptics.light()
                                selectedSeries = series
                            } label: {
                                SonarrSeriesRow(series: series)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text(String(localized: "剧集名称", bundle: .module, comment: "Series name"))
        )
        .onChange(of: query) { _, _ in debounceSearch() }
        .onAppear { isConfigured = ArrInstanceConfig.load(.sonarr).isConfigured }
        .fullScreenCover(item: $selectedSeries) { SonarrSeriesDetailSheet(series: $0) }
    }

    private func debounceSearch() {
        searchTask?.cancel()
        let term = query.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty, isConfigured else {
            results = []
            errorMessage = nil
            isLoading = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                isLoading = true
                errorMessage = nil
            }
            do {
                let found = try await SonarrApi.shared.lookup(term)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    results = found
                    isLoading = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    errorMessage = FriendlyError.message(for: error)
                    isLoading = false
                }
            }
        }
    }
}

private struct SonarrSeriesRow: View {
    let series: SonarrSeries

    var body: some View {
        HStack(spacing: 12) {
            MoviePosterThumbnail(url: series.posterURL.flatMap { URL(string: $0) },
                                 width: 46, height: 69)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 3) {
                Text(series.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let year = series.year, year > 0 { Text(String(year)) }
                    if !series.statusLabel.isEmpty { Text(series.statusLabel) }
                    if let network = series.network, !network.isEmpty { Text(network).lineLimit(1) }
                    if let rating = series.ratings?.value, rating > 0 {
                        Text(String(format: String(localized: "%.1f 分", bundle: .module, comment: "Rating"), rating)).foregroundStyle(.orange)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if series.isInLibrary {
                    Text(String(localized: "已在 Sonarr", bundle: .module, comment: "Already in Sonarr"))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Color.blue.opacity(0.14), in: Capsule())
                        .foregroundStyle(.blue)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").accessibilityHidden(true)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
}

/// Sonarr 下载队列（基础版）
struct SonarrQueueView: View {
    @State private var records: [SonarrQueueRecord] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isConfigured = ArrInstanceConfig.load(.sonarr).isConfigured

    var body: some View {
        Group {
            if !isConfigured {
                ContentUnavailableView {
                    Label(String(localized: "未配置 Sonarr", bundle: .module, comment: "Sonarr not configured"),
                          systemImage: "tv")
                } description: {
                    Text(String(localized: "请先在设置中连接 Sonarr。", bundle: .module, comment: "Configure Sonarr first"))
                } actions: {
                    NavigationLink(String(localized: "配置 Sonarr", bundle: .module, comment: "Configure Sonarr")) {
                        SonarrSettingsView()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    if let errorMessage {
                        Section {
                            Label(errorMessage, systemImage: "exclamationmark.triangle")
                                .font(.footnote).foregroundStyle(.red)
                        }
                    }
                    if records.isEmpty {
                        Section {
                            if isLoading {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text(String(localized: "正在加载队列…", bundle: .module, comment: "Loading queue"))
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                ContentUnavailableView {
                                    Label(String(localized: "队列为空", bundle: .module, comment: "Queue is empty"),
                                          systemImage: "tray")
                                }
                                .listRowBackground(Color.clear)
                            }
                        }
                    } else {
                        Section(String(format: String(localized: "%d 个任务", bundle: .module, comment: "N tasks"), records.count)) {
                            ForEach(records) { record in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(record.displayTitle)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(2)
                                    ProgressView(value: record.progress)
                                    HStack(spacing: 10) {
                                        Text("\(Int(record.progress * 100))%").monospacedDigit()
                                        if let state = record.trackedDownloadState ?? record.status {
                                            Text(state).lineLimit(1)
                                        }
                                        Spacer()
                                        if let size = record.size, size > 0 { Text(formatBytes(size)) }
                                        if let timeleft = record.timeleft, !timeleft.isEmpty {
                                            Label(RadarrQueueHistoryView.formatTimeLeft(timeleft),
                                                  systemImage: "clock")
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .refreshable { await load() }
            }
        }
        .navigationTitle(String(localized: "Sonarr 队列", bundle: .module, comment: "Sonarr queue"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        isConfigured = ArrInstanceConfig.load(.sonarr).isConfigured
        guard isConfigured else { return }
        isLoading = true
        do {
            records = try await SonarrApi.shared.queue().records
            errorMessage = nil
        } catch {
            errorMessage = FriendlyError.message(for: error)
        }
        isLoading = false
    }
}
