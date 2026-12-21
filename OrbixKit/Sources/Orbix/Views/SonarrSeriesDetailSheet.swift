import SwiftUI

/// 剧集详情：添加监控（质量/目录/监控范围）、季集列表、单集与整季包资源搜索抓取。
struct SonarrSeriesDetailSheet: View {
    let series: SonarrSeries
    @Environment(\.dismiss) private var dismiss

    @State private var registered: SonarrSeries?
    @State private var qualityProfiles: [RadarrQualityProfile] = []
    @State private var rootFolders: [RadarrRootFolder] = []
    @State private var selectedQuality = 0
    @State private var selectedFolder = ""
    @State private var monitorMode: SonarrMonitorMode = .all
    @State private var isLoadingDefaults = true
    @State private var isAdding = false
    @State private var episodes: [SonarrEpisode] = []
    @State private var isLoadingEpisodes = false
    @State private var releaseTarget: ReleaseTarget?
    @State private var showAddedToast = false
    @State private var errorMessage: String?
    @State private var showErrorToast = false

    enum ReleaseTarget: Identifiable {
        case episode(SonarrEpisode)
        case season(Int)

        var id: String {
            switch self {
            case .episode(let episode): return "episode-\(episode.id)"
            case .season(let season): return "season-\(season)"
            }
        }

        var title: String {
            switch self {
            case .episode(let episode): return episode.displayTitle
            case .season(let season):
                return String(format: String(localized: "第 %d 季整季包", bundle: .module, comment: "Season pack"), season)
            }
        }
    }

    private var currentSeries: SonarrSeries { registered ?? series }
    private var isInLibrary: Bool { currentSeries.isInLibrary }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    coverSection
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                headerSection
                SeriesLibraryMatchSection(series: currentSeries)
                if isInLibrary {
                    seasonsSection
                } else {
                    addSection
                }
                if let overview = series.overview, !overview.isEmpty {
                    Section(String(localized: "简介", bundle: .module, comment: "Overview")) {
                        Text(overview)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                infoSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle(series.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(OrbixStrings.btnClose) { dismiss() }
                }
            }
        }
        .task { await loadDefaults() }
        .sheet(item: $releaseTarget) { target in
            SonarrReleaseSheet(series: currentSeries, target: target)
        }
        .toast(isPresented: $showAddedToast, type: .success,
               message: String(localized: "已添加到 Sonarr", bundle: .module, comment: "Added to Sonarr"))
        .toast(isPresented: $showErrorToast, type: .error,
               message: errorMessage ?? String(localized: "操作失败", bundle: .module, comment: "Operation failed"))
    }

    @ViewBuilder
    private var coverSection: some View {
        if let poster = series.posterURL, let url = URL(string: poster) {
            CachedRemoteImage(url: url, targetWidth: 500, contentMode: .fit)
                .frame(maxWidth: .infinity)
        } else {
            ZStack {
                Color(.secondarySystemGroupedBackground)
                Image(systemName: "tv")
                    .font(.largeTitle)
                    .foregroundStyle(.tertiary)
            }
            .frame(height: 200)
        }
    }

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(series.title).font(.title3.bold())
                HStack(spacing: 16) {
                    if let year = series.year, year > 0 {
                        Label(String(year), systemImage: "calendar")
                    }
                    if !series.statusLabel.isEmpty {
                        Label(series.statusLabel, systemImage: "dot.radiowaves.left.and.right")
                    }
                    if let rating = series.ratings?.value, rating > 0 {
                        Label(String(format: "%.1f", rating), systemImage: "star.fill")
                    }
                    if let network = series.network, !network.isEmpty {
                        Label(network, systemImage: "antenna.radiowaves.left.and.right")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.tertiary)
                if let genres = series.genres, !genres.isEmpty {
                    Text(genres.map(MovieGenre.localizedName).joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if isInLibrary {
                    Label(String(localized: "已在 Sonarr 中监控", bundle: .module, comment: "Monitored in Sonarr"),
                          systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.green)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var addSection: some View {
        Section(String(localized: "添加剧集设置", bundle: .module, comment: "Add series settings")) {
            Picker(String(localized: "质量配置", bundle: .module, comment: "Quality profile"), selection: $selectedQuality) {
                Text(String(localized: "请选择", bundle: .module, comment: "Please select")).tag(0)
                ForEach(qualityProfiles) { Text($0.name).tag($0.id) }
            }
            Picker(String(localized: "剧集目录", bundle: .module, comment: "Series folder"), selection: $selectedFolder) {
                Text(String(localized: "请选择", bundle: .module, comment: "Please select")).tag("")
                ForEach(rootFolders) { Text($0.path).tag($0.path) }
            }
            Picker(String(localized: "监控范围", bundle: .module, comment: "Monitor scope"), selection: $monitorMode) {
                ForEach(SonarrMonitorMode.allCases) { Text($0.title).tag($0) }
            }
            Button {
                addSeries()
            } label: {
                HStack {
                    Label(isLoadingDefaults
                          ? String(localized: "正在读取 Sonarr 配置…", bundle: .module, comment: "Loading Sonarr config")
                          : String(localized: "添加到 Sonarr", bundle: .module, comment: "Add to Sonarr"),
                          systemImage: "plus.circle.fill")
                        .fontWeight(.semibold)
                    Spacer()
                    if isAdding || isLoadingDefaults { ProgressView().controlSize(.small) }
                }
            }
            .disabled(isAdding || isLoadingDefaults || selectedQuality == 0 || selectedFolder.isEmpty)
            Text(String(localized: "添加后不会自动下载；在下方季集列表中按集或整季手动搜索资源。", bundle: .module,
                        comment: "Add series hint"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var seasonsSection: some View {
        if isLoadingEpisodes && episodes.isEmpty {
            Section(String(localized: "季与集", bundle: .module, comment: "Seasons and episodes")) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(String(localized: "正在加载集列表…", bundle: .module, comment: "Loading episodes"))
                        .foregroundStyle(.secondary)
                }
            }
        } else if episodes.isEmpty {
            Section(String(localized: "季与集", bundle: .module, comment: "Seasons and episodes")) {
                Text(String(localized: "暂无集信息，可稍后下拉重试或在 Sonarr 网页端查看。", bundle: .module,
                            comment: "No episodes hint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button(String(localized: "重新加载", bundle: .module, comment: "Reload")) {
                    Task { await loadEpisodes() }
                }
            }
        } else {
            ForEach(SonarrEpisode.groupedBySeason(episodes), id: \.season) { group in
                Section {
                    Button {
                        releaseTarget = .season(group.season)
                    } label: {
                        Label(String(format: String(localized: "搜索第 %d 季整季包", bundle: .module, comment: "Search season pack"),
                                     group.season),
                              systemImage: "magnifyingglass")
                            .fontWeight(.medium)
                    }
                    ForEach(group.episodes) { episode in
                        Button {
                            releaseTarget = .episode(episode)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: episode.hasFile == true
                                      ? "checkmark.circle.fill" : "circle.dashed")
                                    .foregroundStyle(episode.hasFile == true ? Color.green : Color.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(episode.displayTitle)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if let date = episode.airDate {
                                        Text(date.formatted(date: .abbreviated, time: .omitted))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(episode.hasFile == true
                                     ? String(localized: "已入库", bundle: .module, comment: "In library")
                                     : String(localized: "搜资源", bundle: .module, comment: "Find releases"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text(seasonHeader(group.season, episodes: group.episodes))
                }
            }
        }
    }

    private func seasonHeader(_ season: Int, episodes: [SonarrEpisode]) -> String {
        let have = episodes.filter { $0.hasFile == true }.count
        let name = season == 0
            ? String(localized: "特别篇", bundle: .module, comment: "Specials")
            : String(format: String(localized: "第 %d 季", bundle: .module, comment: "Season N"), season)
        return String(format: String(localized: "%@ · 已入库 %d/%d 集", bundle: .module, comment: "Season progress"),
                      name, have, episodes.count)
    }

    private var infoSection: some View {
        Section {
            LabeledContent("TVDB ID") {
                Text(String(series.tvdbId)).monospacedDigit()
            }
            if let tmdbId = series.tmdbId, tmdbId > 0 {
                LabeledContent("TMDB ID") {
                    Text(String(tmdbId)).monospacedDigit()
                }
            }
        }
    }

    // MARK: - Data

    private func loadDefaults() async {
        isLoadingDefaults = true
        defer { isLoadingDefaults = false }
        do {
            async let existing = SonarrApi.shared.existingSeries(tvdbId: series.tvdbId)
            async let profiles = SonarrApi.shared.qualityProfiles()
            async let folders = SonarrApi.shared.rootFolders()
            let (p, f) = try await (profiles, folders)
            registered = (try? await existing) ?? (series.isInLibrary ? series : nil)
            qualityProfiles = p
            rootFolders = f
            let defaults = UserDefaults.standard
            let savedID = defaults.integer(forKey: "sonarr_quality_profile")
            let savedFolder = defaults.string(forKey: "sonarr_root_folder") ?? ""
            selectedQuality = p.contains { $0.id == savedID } ? savedID : (p.count == 1 ? p[0].id : 0)
            selectedFolder = f.contains { $0.path == savedFolder } ? savedFolder : (f.count == 1 ? f[0].path : "")
            if isInLibrary { await loadEpisodes() }
        } catch {
            errorMessage = FriendlyError.message(for: error)
            showErrorToast = true
        }
    }

    private func loadEpisodes() async {
        guard let id = currentSeries.libraryId, id > 0 else { return }
        isLoadingEpisodes = true
        defer { isLoadingEpisodes = false }
        do {
            episodes = try await SonarrApi.shared.episodes(seriesId: id)
        } catch {
            errorMessage = FriendlyError.message(for: error)
            showErrorToast = true
        }
    }

    private func addSeries() {
        isAdding = true
        AppHaptics.light()
        Task {
            do {
                let added = try await SonarrApi.shared.addSeries(
                    series, qualityProfileId: selectedQuality,
                    rootFolderPath: selectedFolder, monitorMode: monitorMode
                )
                await MainActor.run {
                    registered = added
                    isAdding = false
                    AppHaptics.success()
                    showAddedToast = true
                }
                await loadEpisodes()
            } catch {
                await MainActor.run {
                    isAdding = false
                    errorMessage = FriendlyError.message(for: error)
                    AppHaptics.error()
                    showErrorToast = true
                }
            }
        }
    }
}

/// 单集 / 整季包资源搜索与抓取（经 Sonarr 抓取，保留分类与自动导入）
private struct SonarrReleaseSheet: View {
    let series: SonarrSeries
    let target: SonarrSeriesDetailSheet.ReleaseTarget
    @Environment(\.dismiss) private var dismiss
    @State private var releases: [RadarrRelease]?
    @State private var errorMessage: String?
    @State private var addingGuid: String?
    @State private var addedGuids: Set<String> = []
    @State private var showAddedToast = false
    @State private var showErrorToast = false

    var body: some View {
        NavigationStack {
            List {
                if let releases {
                    if releases.isEmpty {
                        ContentUnavailableView {
                            Label(String(localized: "未找到可下载资源", bundle: .module, comment: "No releases found"),
                                  systemImage: "magnifyingglass")
                        } description: {
                            Text(String(localized: "本次搜索未返回可用资源，可稍后重新搜索。", bundle: .module,
                                        comment: "No releases description"))
                        }
                        .listRowBackground(Color.clear)
                    } else {
                        Section(String(format: OrbixStrings.miscCountResults, releases.count)) {
                            ForEach(releases) { release in
                                releaseRow(release)
                            }
                        }
                    }
                } else if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "xmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button(String(localized: "重新搜索", bundle: .module, comment: "Search again")) {
                            Task { await search() }
                        }
                    }
                } else {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(String(localized: "正在通过索引器搜索，可能需要几十秒…", bundle: .module,
                                        comment: "Searching indexers"))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(OrbixStrings.btnClose) { dismiss() }
                }
            }
        }
        .task { await search() }
        .toast(isPresented: $showAddedToast, type: .success,
               message: String(localized: "已添加到下载队列", bundle: .module, comment: "Added to download queue"))
        .toast(isPresented: $showErrorToast, type: .error,
               message: errorMessage ?? String(localized: "操作失败", bundle: .module, comment: "Operation failed"))
    }

    private func releaseRow(_ release: RadarrRelease) -> some View {
        Button {
            grab(release)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let reason = release.rejectionReason {
                        Label(reason, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2).foregroundStyle(.orange)
                    }
                    Text(release.title)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    HStack(spacing: 10) {
                        if let quality = release.qualityName, !quality.isEmpty {
                            Text(quality).fontWeight(.semibold).foregroundStyle(.blue)
                        }
                        if let size = release.size, size > 0 { Text(formatBytes(size)) }
                        if let seeders = release.seeders {
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.up")
                                Text("\(seeders)")
                            }
                            .foregroundStyle(seeders > 0 ? Color.green : Color.secondary)
                        }
                        if let indexer = release.indexer, !indexer.isEmpty {
                            Text(indexer).foregroundStyle(.tertiary).lineLimit(1)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if addingGuid == release.guid {
                    ProgressView().controlSize(.small)
                } else if addedGuids.contains(release.guid) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Image(systemName: "icloud.and.arrow.down").foregroundStyle(.blue)
                }
            }
        }
        .disabled(addingGuid != nil || addedGuids.contains(release.guid))
    }

    private func search() async {
        errorMessage = nil
        releases = nil
        do {
            let found: [RadarrRelease]
            switch target {
            case .episode(let episode):
                found = try await SonarrApi.shared.releases(episodeId: episode.id)
            case .season(let season):
                guard let seriesId = series.libraryId, seriesId > 0 else {
                    throw ArrError.notConfigured("Sonarr")
                }
                found = try await SonarrApi.shared.releases(seriesId: seriesId, seasonNumber: season)
            }
            releases = found
                .filter { $0.isTorrent && $0.indexerId != nil }
                .sorted {
                    let lhsRejected = $0.rejected == true
                    let rhsRejected = $1.rejected == true
                    if lhsRejected != rhsRejected { return !lhsRejected }
                    return ($0.seeders ?? 0) > ($1.seeders ?? 0)
                }
        } catch {
            errorMessage = FriendlyError.message(for: error)
        }
    }

    private func grab(_ release: RadarrRelease) {
        guard let indexerId = release.indexerId else { return }
        addingGuid = release.guid
        AppHaptics.medium()
        Task {
            do {
                try await SonarrApi.shared.grabRelease(guid: release.guid, indexerId: indexerId)
                await MainActor.run {
                    addingGuid = nil
                    addedGuids.insert(release.guid)
                    AppHaptics.success()
                    showAddedToast = true
                }
            } catch {
                await MainActor.run {
                    addingGuid = nil
                    errorMessage = FriendlyError.message(for: error)
                    AppHaptics.error()
                    showErrorToast = true
                }
            }
        }
    }
}
