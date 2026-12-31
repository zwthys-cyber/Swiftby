import SwiftUI

struct RadarrMovieDetailSheet: View {
    let movie: RadarrMovie
    @Environment(\.dismiss) private var dismiss

    @State private var isSearchingReleases = false
    @State private var releases: [RadarrRelease]?
    @State private var releaseError: String?
    @State private var addingGuid: String?
    @State private var addedGuids: Set<String> = []
    @State private var showAddedToast = false
    @State private var errorMessage: String?
    @State private var showErrorToast = false
    @State private var pendingRelease: RadarrRelease?
    @State private var showRejectionConfirmation = false
    @State private var qualityProfiles: [RadarrQualityProfile] = []
    @State private var rootFolders: [RadarrRootFolder] = []
    @State private var selectedQuality = 0
    @State private var selectedFolder = ""
    @State private var monitorMovie = true
    @State private var registeredMovieID: Int?
    @State private var releaseSearchTask: Task<Void, Never>?
    @State private var searchPhase: MovieReleaseSearch.Phase = .registering
    @State private var isLoadingDefaults = true
    @State private var showED2K = false
    @State private var showDeleteMovie = false
    @State private var isDeletingMovie = false
    @State private var videoFiles: [RadarrApi.VideoFile] = []
    @State private var pendingVideoDeletion: RadarrApi.VideoFile?
    @State private var isConfirmingVideoDeletion = false
    @State private var releaseSearchToken: UUID?
    @State private var releaseSearchTimer: Task<Void, Never>?
    @State private var elapsedSearchSeconds = 0
    @State private var savedQuality = 0
    @State private var savedMonitored = true
    @State private var isSavingConfig = false
    @State private var showConfigSavedToast = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    coverSection
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                headerSection
                LibraryMatchSection(movie: movie)

                if registeredMovieID != nil {
                    registeredConfigSection
                } else if !movie.isInLibrary {
                    Section(String(localized: "添加电影设置", bundle: .module, comment: "Add movie settings")) {
                        Picker(String(localized: "质量配置", bundle: .module, comment: "Quality profile"), selection: $selectedQuality) {
                            Text(String(localized: "请选择", bundle: .module, comment: "Please select")).tag(0)
                            ForEach(qualityProfiles) { Text($0.name).tag($0.id) }
                        }
                        .disabled(isSearchingReleases || registeredMovieID != nil)
                        Picker(String(localized: "电影目录", bundle: .module, comment: "Movie folder"), selection: $selectedFolder) {
                            Text(String(localized: "请选择", bundle: .module, comment: "Please select")).tag("")
                            ForEach(rootFolders) { Text($0.path).tag($0.path) }
                        }
                        .disabled(isSearchingReleases || registeredMovieID != nil)
                        Toggle(String(localized: "监控后续画质升级", bundle: .module, comment: "Monitor for quality upgrades"), isOn: $monitorMovie)
                            .disabled(isSearchingReleases || registeredMovieID != nil)
                        Text(String(localized: "已在 Radarr 中的电影保留原有质量配置和目录。", bundle: .module, comment: "Existing movie settings hint"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if removableMovieID != nil {
                    Section {
                        Button { showED2K = true } label: {
                            Label("ED2K 下载", systemImage: "arrow.down.circle")
                        }
                    }
                }

                releasesSection

                if let overview = movie.overview, !overview.isEmpty {
                    Section(String(localized: "简介", bundle: .module, comment: "Overview")) {
                        Text(overview)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                infoSection
                if removableMovieID != nil {
                    Section {
                        ForEach(videoFiles, id: \.id) { file in
                            Button(role: .destructive) {
                                pendingVideoDeletion = file
                                isConfirmingVideoDeletion = true
                            } label: {
                                VStack(alignment: .leading) {
                                    Label("删除服务器视频", systemImage: "trash")
                                    Text(file.relativePath).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .disabled(isDeletingMovie)
                        }
                        Button(role: .destructive) { showDeleteMovie = true } label: {
                            Label(isDeletingMovie ? String(localized: "正在移除电影…", bundle: .module, comment: "Removing movie") : String(localized: "从 Radarr 移除电影", bundle: .module, comment: "Remove from Radarr"), systemImage: "trash")
                        }
                        .disabled(isDeletingMovie || isSearchingReleases)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(movie.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showED2K) {
            if let movieID = removableMovieID {
                ED2KDownloadsView(movieID: movieID, tmdbID: movie.tmdbId)
            }
        }
        .sheet(isPresented: $showDeleteMovie) {
            RadarrDeleteMovieSheet(title: movie.title) { deleteFiles, exclude in
                removeMovie(deleteFiles: deleteFiles, addImportExclusion: exclude)
            }
        }
        .task { await loadDefaults() }
        .task(id: removableMovieID) {
            guard let id = removableMovieID else { return }
            do {
                let files = try await RadarrApi.shared.videoFiles(movieId: id)
                guard !Task.isCancelled else { return }
                videoFiles = files
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = FriendlyError.message(for: error)
                showErrorToast = true
            }
        }
        .alert("删除服务器视频？", isPresented: $isConfirmingVideoDeletion, presenting: pendingVideoDeletion) { file in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { deleteVideo(file) }
        } message: { file in
            Text(file.relativePath)
        }
        .onDisappear { stopWaiting() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let horizontal = value.translation.width
                    let vertical = value.translation.height
                    if !isDeletingMovie, horizontal > 80, abs(horizontal) > abs(vertical) * 1.5 {
                        dismiss()
                    }
                }
        )
        .accessibilityAction(named: Text(String(localized: "返回电影列表", bundle: .module, comment: "Back to movie list"))) { dismiss() }
        .alert(Text(String(localized: "该资源被 Radarr 拒绝", bundle: .module, comment: "Release rejected by Radarr")), isPresented: $showRejectionConfirmation) {
            Button(String(localized: "取消", bundle: .module, comment: "Cancel"), role: .cancel) { pendingRelease = nil }
            Button(String(localized: "确认尝试下载", bundle: .module, comment: "Try download anyway")) {
                if let release = pendingRelease { addToQueue(release) }
                pendingRelease = nil
            }
        } message: {
            Text(pendingRelease?.rejectionReason ?? String(localized: "请先确认片名、年份、画质和做种数。", bundle: .module, comment: "Confirm release hint"))
        }
        .toast(isPresented: $showConfigSavedToast, type: .success, message: String(localized: "配置已保存", bundle: .module, comment: "Configuration saved"))
        .toast(isPresented: $showAddedToast, type: .success, message: String(localized: "已添加到下载队列", bundle: .module, comment: "Added to download queue"))
        .toast(isPresented: $showErrorToast, type: .error, message: errorMessage ?? String(localized: "操作失败", bundle: .module, comment: "Operation failed"))
    }

    // MARK: - Cover

    @ViewBuilder
    private var coverSection: some View {
        if let poster = movie.posterURL, let url = URL(string: poster) {
            CachedRemoteImage(url: url, targetWidth: 500, contentMode: .fit)
                .frame(maxWidth: .infinity)
        } else {
            placeholderCover
        }
    }

    private var placeholderCover: some View {
        ZStack {
            Color(.secondarySystemGroupedBackground)
            Image(systemName: "film")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
        }
        .frame(height: 200)
    }

    // MARK: - Header

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(movie.title)
                    .font(.title3.bold())

                if let original = movie.originalTitle, original != movie.title {
                    Text(original)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 16) {
                    Label(String(movie.year), systemImage: "calendar")
                    if let rating = movie.ratingValue, rating > 0 {
                        Label(String(format: "%.1f", rating), systemImage: "star.fill")
                    }
                    if let runtime = movie.runtime, runtime > 0 {
                        Label(String(format: String(localized: "%d 分钟", bundle: .module, comment: "Runtime minutes"), runtime), systemImage: "clock")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.tertiary)

                if let genres = movie.genres, !genres.isEmpty {
                    Text(genres.map(MovieGenre.localizedName).joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - 已登记电影配置

    private var configChanged: Bool {
        selectedQuality != savedQuality || monitorMovie != savedMonitored
    }

    private var registeredConfigSection: some View {
        Section(String(localized: "电影配置", bundle: .module, comment: "Movie settings")) {
            Picker(String(localized: "质量配置", bundle: .module, comment: "Quality profile"), selection: $selectedQuality) {
                Text(String(localized: "请选择", bundle: .module, comment: "Please select")).tag(0)
                ForEach(qualityProfiles) { Text($0.name).tag($0.id) }
            }
            .disabled(isSavingConfig)
            Toggle(String(localized: "监控后续画质升级", bundle: .module, comment: "Monitor for quality upgrades"), isOn: $monitorMovie)
                .disabled(isSavingConfig)
            if configChanged {
                Button {
                    saveConfig()
                } label: {
                    HStack {
                        Label(String(localized: "保存配置", bundle: .module, comment: "Save settings"), systemImage: "checkmark.circle.fill")
                            .fontWeight(.semibold)
                        Spacer()
                        if isSavingConfig { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(isSavingConfig || selectedQuality == 0)
            }
            Text(String(localized: "修改质量配置后，Radarr 会按新配置判断是否需要升级已入库文件；关闭监控后不再自动升级。", bundle: .module, comment: "Quality profile change hint"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func saveConfig() {
        guard let id = registeredMovieID, selectedQuality != 0 else { return }
        isSavingConfig = true
        let quality = selectedQuality
        let monitored = monitorMovie
        Task {
            do {
                try await RadarrApi.shared.updateMovie(id: id, qualityProfileId: quality,
                                                       monitored: monitored)
                await MainActor.run {
                    savedQuality = quality
                    savedMonitored = monitored
                    isSavingConfig = false
                    AppHaptics.success()
                    showConfigSavedToast = true
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        showConfigSavedToast = false
                    }
                }
            } catch {
                await MainActor.run {
                    isSavingConfig = false
                    errorMessage = FriendlyError.message(for: error)
                    AppHaptics.error()
                    showErrorToast = true
                }
            }
        }
    }

    // MARK: - Releases

    private var releasesSection: some View {
        Section {
            if let releases {
                if releases.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "未找到可下载资源", bundle: .module, comment: "No releases found"), systemImage: "magnifyingglass")
                    } description: {
                        Text(String(localized: "本次搜索未返回可用资源，可稍后重新搜索。", bundle: .module, comment: "No releases description"))
                    }
                } else {
                    ForEach(releases) { release in
                        releaseRow(release)
                    }
                }
                Button(String(localized: "重新搜索资源", bundle: .module, comment: "Search releases again")) {
                    self.releases = nil
                    searchReleases()
                }
                .disabled(isSearchingReleases || isDeletingMovie)
            } else {
                Button {
                    searchReleases()
                } label: {
                    HStack {
                        Label(resourceSearchButtonTitle, systemImage: "magnifyingglass")
                            .fontWeight(.semibold)
                        Spacer()
                        if isSearchingReleases || isLoadingDefaults {
                            ProgressView()
                        }
                    }
                }
                .disabled(isSearchingReleases || isLoadingDefaults || isDeletingMovie || isBackgroundSearching)

                if isSearchingReleases {
                    HStack {
                        Text(String(format: String(localized: "已等待 %d 秒 · 最多等待 90 秒", bundle: .module, comment: "Search elapsed"), elapsedSearchSeconds))
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(String(localized: "取消等待", bundle: .module, comment: "Stop waiting"), role: .cancel) {
                            stopWaiting(message: String(localized: "已停止转圈并转入后台等待，结果返回后会自动显示；您可以继续浏览或返回。", bundle: .module, comment: "Background search hint"), keepResultUpdates: true)
                        }
                        .buttonStyle(.borderless)
                    }
                }
                if let releaseError {
                    Label(releaseError, systemImage: isBackgroundSearching ? "clock" : "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(isBackgroundSearching ? Color.secondary : Color.red)
                }
            }
        } header: {
            if let releases, !releases.isEmpty {
                Text(String(format: OrbixStrings.miscCountResults, releases.count))
            }
        } footer: {
            if releases == nil {
                Text(isSearchingReleases
                     ? String(localized: "正在等待索引器返回；同一电影的进行中查询会复用，不会反复发起搜索。", bundle: .module, comment: "Waiting for indexers hint")
                     : String(localized: "通过 Radarr 搜索并下载，完成后由 Radarr 自动导入电影目录", bundle: .module, comment: "Release search footer"))
            }
        }
    }

    private func releaseRow(_ release: RadarrRelease) -> some View {
        Button {
            if release.rejected == true {
                pendingRelease = release
                showRejectionConfirmation = true
            } else { addToQueue(release) }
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
                            Text(quality)
                                .fontWeight(.semibold)
                                .foregroundStyle(.blue)
                        }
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
                        if let indexer = release.indexer, !indexer.isEmpty {
                            Text(indexer)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                if addingGuid == release.guid {
                    ProgressView()
                        .controlSize(.small)
                } else if addedGuids.contains(release.guid) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Image(systemName: "icloud.and.arrow.down")
                        .foregroundStyle(.blue)
                }
            }
        }
        .disabled(addingGuid != nil || addedGuids.contains(release.guid))
    }

    // MARK: - Info

    private var infoSection: some View {
        Section {
            LabeledContent("TMDB ID") {
                Text(String(movie.tmdbId)).monospacedDigit()
            }
            if let studio = movie.studio, !studio.isEmpty {
                LabeledContent(String(localized: "制片", bundle: .module, comment: "Studio"), value: studio)
            }
        }
    }

    private func loadDefaults() async {
        isLoadingDefaults = true
        defer { isLoadingDefaults = false }
        do {
            async let libraryID = RadarrApi.shared.existingMovieID(tmdbId: movie.tmdbId)
            async let profiles = RadarrApi.shared.qualityProfiles()
            async let folders = RadarrApi.shared.rootFolders()
            let (p, f) = try await (profiles, folders)
            registeredMovieID = (try? await libraryID) ?? movie.libraryId
            qualityProfiles = p
            rootFolders = f
            let defaults = UserDefaults.standard
            let savedID = defaults.integer(forKey: "radarr_quality_profile")
            let savedFolder = defaults.string(forKey: "radarr_root_folder") ?? ""
            selectedQuality = p.contains { $0.id == savedID } ? savedID : (p.count == 1 ? p[0].id : 0)
            selectedFolder = f.contains { $0.path == savedFolder } ? savedFolder : (f.count == 1 ? f[0].path : "")
            if let id = registeredMovieID,
               let current = try? await RadarrApi.shared.movie(id: id) {
                if let quality = current.qualityProfileId, quality > 0 {
                    selectedQuality = quality
                    savedQuality = quality
                }
                monitorMovie = current.monitored ?? true
                savedMonitored = monitorMovie
            }
        } catch { releaseError = FriendlyError.message(for: error) }
    }

    private var isBackgroundSearching: Bool { releaseSearchToken != nil && !isSearchingReleases }

    private var resourceSearchButtonTitle: String {
        if isLoadingDefaults { return String(localized: "正在读取电影配置…", bundle: .module, comment: "Loading movie settings") }
        if isSearchingReleases { return searchPhase.title }
        if isBackgroundSearching { return String(localized: "后台检索中，结果将自动显示…", bundle: .module, comment: "Searching in background") }
        return String(localized: "搜索下载资源", bundle: .module, comment: "Find releases")
    }

    // MARK: - Search Releases

    private func searchReleases() {
        guard !isSearchingReleases, !isLoadingDefaults, !isDeletingMovie, !isBackgroundSearching else { return }
        isSearchingReleases = true
        searchPhase = registeredMovieID == nil ? .registering : .searching
        releaseError = nil
        elapsedSearchSeconds = 0
        let waitStartedAt = Date()
        let token = UUID()
        releaseSearchToken = token
        AppHaptics.light()
        let knownID = registeredMovieID
        let selectedMovie = movie
        let quality = selectedQuality
        let folder = selectedFolder
        let monitored = monitorMovie
        releaseSearchTask = Task {
            do {
                let result = try await MovieReleaseSearch.run(
                    register: {
                        if let knownID { return knownID }
                        return try await RadarrApi.shared.ensureInLibrary(selectedMovie, qualityProfileId: quality,
                                                                          rootFolderPath: folder, monitored: monitored)
                    },
                    fetch: { try await RadarrApi.shared.releases(movieId: $0, forceRefresh: true) },
                    onMovieReady: { id in
                        await MainActor.run {
                            guard releaseSearchToken == token else { return }
                            registeredMovieID = id
                            savedQuality = quality
                            savedMonitored = monitored
                            if knownID == nil {
                                NotificationCenter.default.post(
                                    name: Notification.Name("orbix.radarrLibraryChanged"), object: nil,
                                    userInfo: ["tmdbId": selectedMovie.tmdbId, "movieId": id, "isExisting": true]
                                )
                            }
                        }
                    },
                    onPhase: { phase in
                        await MainActor.run {
                            guard releaseSearchToken == token else { return }
                            searchPhase = phase
                        }
                    }
                )
                try Task.checkCancellation()
                await MainActor.run {
                    guard releaseSearchToken == token else { return }
                    releaseError = nil
                    releases = result.releases
                        .filter { $0.isTorrent && $0.indexerId != nil }
                        .sorted {
                            // Approved releases first; rejected ones (yellow
                            // warnings) below, each group by seeders.
                            let lhsRejected = $0.rejected == true
                            let rhsRejected = $1.rejected == true
                            if lhsRejected != rhsRejected { return !lhsRejected }
                            return ($0.seeders ?? 0) > ($1.seeders ?? 0)
                        }
                    finishWaiting(token: token)
                }
            } catch is CancellationError {
                await MainActor.run {
                    if releaseSearchToken == token { finishWaiting(token: token) }
                }
            } catch {
                await MainActor.run {
                    guard releaseSearchToken == token else { return }
                    finishWaiting(token: token)
                    releaseError = FriendlyError.message(for: error)
                    AppHaptics.error()
                }
            }
        }
        releaseSearchTimer?.cancel()
        releaseSearchTimer = Task {
            for _ in 1...90 {
                do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                guard releaseSearchToken == token, isSearchingReleases else { return }
                let elapsed = Int(Date().timeIntervalSince(waitStartedAt))
                elapsedSearchSeconds = min(elapsed, 90)
                if elapsed >= 90 { break }
            }
            guard releaseSearchToken == token else { return }
            stopWaiting(message: String(localized: "等待已超过 90 秒，已停止转圈。Radarr 仍可能在后台检索，结果返回后会自动显示，无需再次点击搜索。", bundle: .module, comment: "Search timeout hint"), keepResultUpdates: true)
        }
    }

    private func finishWaiting(token: UUID) {
        guard releaseSearchToken == token else { return }
        releaseSearchTimer?.cancel()
        releaseSearchTimer = nil
        releaseSearchToken = nil
        isSearchingReleases = false
    }

    private func stopWaiting(message: String? = nil, keepResultUpdates: Bool = false) {
        if !keepResultUpdates {
            releaseSearchToken = nil
            releaseSearchTask?.cancel()
            releaseSearchTask = nil
        }
        releaseSearchTimer?.cancel()
        releaseSearchTimer = nil
        isSearchingReleases = false
        if let message { releaseError = message }
    }

    private var removableMovieID: Int? {
        if let registeredMovieID { return registeredMovieID }
        guard let id = movie.libraryId, id > 0 else { return nil }
        return id
    }

    private func deleteVideo(_ file: RadarrApi.VideoFile) {
        guard !isDeletingMovie, file.movieId == removableMovieID else { return }
        isDeletingMovie = true
        Task { @MainActor in
            defer { isDeletingMovie = false }
            do {
                try await RadarrApi.shared.deleteVideoFile(file)
                videoFiles.removeAll { $0.id == file.id }
                AppHaptics.success()
            } catch {
                errorMessage = FriendlyError.message(for: error)
                showErrorToast = true
                AppHaptics.error()
            }
        }
    }

    private func removeMovie(deleteFiles: Bool, addImportExclusion: Bool) {
        guard let id = removableMovieID, !isDeletingMovie else { return }
        isDeletingMovie = true
        Task {
            do {
                try await RadarrApi.shared.deleteMovie(id: id, deleteFiles: deleteFiles, addImportExclusion: addImportExclusion)
                await MainActor.run {
                    isDeletingMovie = false
                    AppHaptics.success()
                    NotificationCenter.default.post(
                        name: Notification.Name("orbix.radarrLibraryChanged"), object: nil,
                        userInfo: ["tmdbId": movie.tmdbId, "isExisting": false]
                    )
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    isDeletingMovie = false
                    errorMessage = FriendlyError.message(for: error)
                    showErrorToast = true
                    AppHaptics.error()
                }
            }
        }
    }

    // MARK: - Add to Queue

    private enum AddError: LocalizedError {
        case qbitRejected
        case noUsableLink

        var errorDescription: String? {
            switch self {
            case .qbitRejected: return String(localized: "qBittorrent 拒绝了该资源", bundle: .module, comment: "qBittorrent rejected")
            case .noUsableLink: return String(localized: "该资源没有可用的下载链接", bundle: .module, comment: "No usable link")
            }
        }
    }

    private func addToQueue(_ release: RadarrRelease) {
        addingGuid = release.guid
        AppHaptics.medium()
        Task {
            do {
                try await performAdd(release)
                await MainActor.run {
                    addingGuid = nil
                    addedGuids.insert(release.guid)
                    AppHaptics.success()
                    showAddedToast = true
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await MainActor.run { showAddedToast = false }
            } catch {
                await MainActor.run {
                    addingGuid = nil
                    errorMessage = FriendlyError.message(for: error)
                    AppHaptics.error()
                    showErrorToast = true
                }
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                await MainActor.run { showErrorToast = false }
            }
        }
    }

    private func performAdd(_ release: RadarrRelease) async throws {
        guard let indexerId = release.indexerId else { throw AddError.noUsableLink }
        try await RadarrApi.shared.grabRelease(guid: release.guid, indexerId: indexerId)
    }
}
