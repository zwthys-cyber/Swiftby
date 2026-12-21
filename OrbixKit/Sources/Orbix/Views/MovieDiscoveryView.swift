import SwiftUI

struct MovieDiscoveryView: View {
    private enum MediaType: String, CaseIterable {
        case movies, series
        var title: String { self == .movies ? String(localized: "电影", bundle: .module, comment: "Movies") : String(localized: "剧集", bundle: .module, comment: "TV shows") }
    }

    @State private var mediaType: MediaType = .movies
    @State private var visitedSeries = false
    @State private var category: MovieDiscoveryCategory = .all
    @State private var selectedGenre: MovieGenre = .all
    @State private var movies: [RadarrMovie] = []
    @State private var isLoading = false
    @State private var isConfigured = RadarrConfig.load().isConfigured
    @State private var errorMessage: String?
    @State private var selectedMovie: RadarrMovie?
    @State private var requestID = UUID()
    @State private var loadedCategory: MovieDiscoveryCategory?

    private var filteredMovies: [RadarrMovie] { movies.filter { selectedGenre.matches($0) } }

    var body: some View {
        NavigationStack {
            Group {
                if mediaType == .series {
                    SonarrDiscoveryView()
                } else if !isConfigured {
                    ContentUnavailableView {
                        Label(String(localized: "先连接 Radarr", bundle: .module, comment: "Connect Radarr first"), systemImage: "film.stack")
                    } description: {
                        Text(String(localized: "填写现有 Radarr 地址和 API Key，即可浏览热门电影，无需额外申请电影数据 Key。", bundle: .module, comment: "Discovery not configured hint"))
                    } actions: {
                        NavigationLink(String(localized: "配置 Radarr", bundle: .module, comment: "Configure Radarr")) { RadarrSettingsView() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if isLoading && movies.isEmpty {
                    ProgressView(String(localized: "正在加载热门电影…", bundle: .module, comment: "Loading popular movies"))
                } else if let errorMessage, movies.isEmpty {
                    unavailableContent(title: String(localized: "暂时无法加载榜单", bundle: .module, comment: "Could not load list"), message: errorMessage, retry: true)
                } else if movies.isEmpty {
                    unavailableContent(title: String(localized: "暂无榜单内容", bundle: .module, comment: "No list content"), message: String(localized: "当前榜单暂未返回电影，可下拉刷新或切换榜单。", bundle: .module, comment: "Empty list hint"), retry: false)
                } else {
                    movieGrid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: category) { await load() }
            .navigationTitle(String(localized: "发现", bundle: .module, comment: "Discover"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if mediaType == .movies {
                        NavigationLink { RadarrSettingsView() } label: {
                            Image(systemName: "gearshape").accessibilityLabel(String(localized: "Radarr 设置", bundle: .module, comment: "Radarr settings"))
                        }
                    } else {
                        NavigationLink { SonarrSettingsView() } label: {
                            Image(systemName: "gearshape").accessibilityLabel(String(localized: "Sonarr 设置", bundle: .module, comment: "Sonarr settings"))
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if mediaType == .movies {
                        HStack(spacing: 16) {
                            NavigationLink { RadarrQueueHistoryView() } label: {
                                Image(systemName: "list.bullet.rectangle").accessibilityLabel(String(localized: "Radarr 队列与历史", bundle: .module, comment: "Radarr queue and history"))
                            }.disabled(!isConfigured)
                            NavigationLink { RadarrSearchView() } label: {
                                Image(systemName: "magnifyingglass").accessibilityLabel(String(localized: "搜索电影", bundle: .module, comment: "Search movies"))
                            }.disabled(!isConfigured)
                        }
                    } else {
                        NavigationLink { SonarrQueueView() } label: {
                            Image(systemName: "list.bullet.rectangle").accessibilityLabel(String(localized: "Sonarr 队列", bundle: .module, comment: "Sonarr queue"))
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    Picker(String(localized: "媒体类型", bundle: .module, comment: "Media type"), selection: $mediaType) {
                        ForEach(MediaType.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(.bar)
                    if mediaType == .movies, isConfigured { filterBar }
                }
            }
            .fullScreenCover(item: $selectedMovie) { RadarrMovieDetailSheet(movie: $0) }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("orbix.radarrLibraryChanged"))) { note in
            if let id = note.userInfo?["tmdbId"] as? Int,
               let existing = note.userInfo?["isExisting"] as? Bool {
                movies = movies.map { movie in
                    guard movie.tmdbId == id else { return movie }
                    var updated = movie
                    updated.libraryId = existing ? (note.userInfo?["movieId"] as? Int) : nil
                    updated.isExisting = existing
                    return updated
                }
            }
            Task { await RadarrApi.shared.invalidateDiscovery() }
        }
    }

    private var filterBar: some View {
        VStack(spacing: 10) {
            Picker(String(localized: "电影榜单", bundle: .module, comment: "Movie list"), selection: $category) {
                ForEach(MovieDiscoveryCategory.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack {
                Menu {
                    Picker(String(localized: "影片类型", bundle: .module, comment: "Genre"), selection: $selectedGenre) {
                        ForEach(MovieGenre.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Label(String(format: String(localized: "类型：%@", bundle: .module, comment: "Genre filter"), selectedGenre.title), systemImage: "line.3.horizontal.decrease")
                        .font(.subheadline.weight(.medium))
                }
                Spacer()
                if isLoading { ProgressView().controlSize(.small) }
                Text(selectedGenre == .all
                        ? String(format: String(localized: "%d 部", bundle: .module, comment: "Movie count"), movies.count)
                        : String(format: String(localized: "%d / %d 部", bundle: .module, comment: "Filtered movie count"), filteredMovies.count, movies.count))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var movieGrid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(category.title).font(.title3.bold())
                if let errorMessage {
                    Text(String(format: String(localized: "刷新失败，保留当前榜单：%@", bundle: .module, comment: "Refresh failed"), errorMessage))
                        .font(.footnote).foregroundStyle(.orange)
                }
                if filteredMovies.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "该类型暂无电影", bundle: .module, comment: "No movies in genre"), systemImage: "film")
                    } description: {
                        Text(String(format: String(localized: "当前榜单中没有“%@”类型的电影，可下拉刷新、切换榜单或查看全部类型。", bundle: .module, comment: "No movies of genre hint"), selectedGenre.title))
                    } actions: {
                        Button(String(localized: "查看全部类型", bundle: .module, comment: "View all genres")) { selectedGenre = .all }
                    }
                    .frame(minHeight: 320)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3),
                              alignment: .center, spacing: 22) {
                        ForEach(filteredMovies) { movie in
                            Button {
                                AppHaptics.light()
                                selectedMovie = movie
                            } label: {
                                DiscoveryMovieCard(movie: movie)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(movie.title)
                            .accessibilityHint(Text(String(localized: "查看电影详情和下载资源", bundle: .module, comment: "View movie details and releases")))
                        }
                    }
                }
                Text(String(localized: "榜单由 Radarr 提供，来源为 TMDB。浏览不会自动添加或下载电影。", bundle: .module, comment: "Discovery footer"))
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            }
            .padding()
            .padding(.bottom, 16)
        }
        .id(category.rawValue + "-" + selectedGenre.rawValue)
        .scrollBounceBehavior(.always)
        .refreshable { await load(force: true) }
    }

    private func unavailableContent(title: String, message: String, retry: Bool) -> some View {
        ScrollView {
            ContentUnavailableView {
                Label(title, systemImage: retry ? "wifi.exclamationmark" : "film")
            } description: {
                Text(message)
            } actions: {
                if retry {
                    Button(String(localized: "重试", bundle: .module, comment: "Retry")) { Task { await load(force: true) } }
                        .buttonStyle(.borderedProminent)
                }
            }
            .frame(minHeight: 420)
        }
        .scrollBounceBehavior(.always)
        .refreshable { await load(force: true) }
    }

    private func load(force: Bool = false) async {
        isConfigured = RadarrConfig.load().isConfigured
        guard isConfigured else {
            movies = []
            errorMessage = nil
            isLoading = false
            return
        }
        let id = UUID()
        requestID = id
        let requestedCategory = category
        if loadedCategory != requestedCategory { movies = [] }
        isLoading = true
        errorMessage = nil
        do {
            let found = try await RadarrApi.shared.discover(requestedCategory, force: force)
            try Task.checkCancellation()
            guard requestID == id, category == requestedCategory else { return }
            movies = found
            loadedCategory = requestedCategory
            isLoading = false
        } catch is CancellationError {
            if requestID == id { isLoading = false }
        } catch {
            guard requestID == id, !Task.isCancelled else { return }
            errorMessage = FriendlyError.message(for: error)
            isLoading = false
        }
    }
}

private struct DiscoveryMovieCard: View {
    let movie: RadarrMovie

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geometry in
                MoviePosterThumbnail(url: movie.posterURL.flatMap({ URL(string: $0) }),
                                     width: geometry.size.width, height: geometry.size.height)
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                if movie.isInLibrary {
                    Text(movie.hasFile == true ? String(localized: "已入库", bundle: .module, comment: "In library") : String(localized: "已在 Radarr", bundle: .module, comment: "In Radarr"))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(.regularMaterial, in: Capsule())
                        .padding(7)
                }
            }
            Text(movie.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Text(movie.year > 0 ? String(movie.year) : String(localized: "年份待定", bundle: .module, comment: "Year TBD"))
                Spacer(minLength: 0)
                if let rating = movie.ratingValue, rating > 0 {
                    Text(String(format: String(localized: "%.1f 分", bundle: .module, comment: "Rating"), rating)).foregroundStyle(.orange)
                } else {
                    Text(String(localized: "暂无评分", bundle: .module, comment: "No rating"))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if let genres = movie.genres, !genres.isEmpty {
                Text(genres.prefix(2).map(MovieGenre.localizedName).joined(separator: " · "))
                    .font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
