import SwiftUI

struct RadarrSearchView: View {
    /// 分段保活后重新可见时刷新配置状态
    var isActive: Bool = true
    @State private var query = ""
    @State private var movies: [RadarrMovie] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedMovie: RadarrMovie?
    @State private var searchTask: Task<Void, Never>?
    @State private var isConfigured = RadarrConfig.load().isConfigured

    var body: some View {
        NavigationStack {
            Group {
                if !isConfigured {
                    ContentUnavailableView {
                        Label(String(localized: "未配置 Radarr", bundle: .module, comment: "Radarr not configured"), systemImage: "film.stack")
                    } description: {
                        Text(String(localized: "填写 Radarr 服务器地址和 API Key 后，即可搜索电影。", bundle: .module, comment: "Configure Radarr hint"))
                    } actions: {
                        NavigationLink(String(localized: "配置 Radarr", bundle: .module, comment: "Configure Radarr")) {
                            RadarrSettingsView()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if isLoading && movies.isEmpty {
                    ProgressView(String(localized: "正在搜索电影…", bundle: .module, comment: "Searching movies"))
                } else if let error = errorMessage {
                    ContentUnavailableView {
                        Label(String(localized: "搜索失败", bundle: .module, comment: "Search failed"), systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(error)
                    } actions: {
                        Button(OrbixStrings.btnRetry) { retrySearch() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if query.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "搜索电影", bundle: .module, comment: "Search movies"), systemImage: "film")
                    } description: {
                        Text(String(localized: "输入电影名称，通过 Radarr 搜索资源", bundle: .module, comment: "Radarr search hint"))
                    }
                } else if movies.isEmpty && !isLoading {
                    ContentUnavailableView {
                        Label(String(format: String(localized: "没有找到「%@」", bundle: .module, comment: "No search results"), query),
                              systemImage: "magnifyingglass")
                    } description: {
                        Text(String(localized: "换个名称试试，或清除搜索。", bundle: .module, comment: "Clear search hint"))
                    } actions: {
                        Button(String(localized: "清除搜索", bundle: .module, comment: "Clear search")) { query = "" }
                            .buttonStyle(.bordered)
                    }
                } else {
                    movieList
                }
            }
            .navigationTitle("Radarr")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    SearchSourceMenu()
                }
            }
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(String(localized: "电影名称", bundle: .module, comment: "Movie name"))
            )
            .onChange(of: query) { _, _ in debounceSearch() }
            .onAppear { isConfigured = RadarrConfig.load().isConfigured }
            .onChange(of: isActive) { _, active in
                if active { isConfigured = RadarrConfig.load().isConfigured }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("orbix.radarrLibraryChanged"))) { _ in
                debounceSearch()
            }
            .fullScreenCover(item: $selectedMovie) { movie in
                RadarrMovieDetailSheet(movie: movie)
            }
        }
    }

    // MARK: - List

    private var movieList: some View {
        List {
            Section {
                ForEach(movies) { movie in
                    Button {
                        AppHaptics.light()
                        selectedMovie = movie
                    } label: {
                        MovieRow(movie: movie)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text(String(format: OrbixStrings.miscCountResults, movies.count))
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Search

    private func debounceSearch() {
        searchTask?.cancel()
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            movies = []
            errorMessage = nil
            isLoading = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await runSearch(q)
        }
    }

    private func retrySearch() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searchTask?.cancel()
        searchTask = Task { await runSearch(q) }
    }

    private func runSearch(_ term: String) async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        do {
            let found = try await RadarrApi.shared.lookup(term)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                movies = found
                isLoading = false
            }
        } catch {
            guard !Task.isCancelled else { return }
            await MainActor.run {
                movies = []
                errorMessage = FriendlyError.message(for: error)
                isLoading = false
            }
        }
    }
}

// MARK: - Movie Row

private struct MovieRow: View {
    let movie: RadarrMovie

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            posterThumb

            VStack(alignment: .leading, spacing: 4) {
                Text(movie.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)

                HStack(spacing: 10) {
                    Text(String(movie.year))
                    if let rating = movie.ratingValue, rating > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.yellow)
                            Text(String(format: "%.1f", rating))
                        }
                    }
                    if let runtime = movie.runtime, runtime > 0 {
                        Text(String(format: String(localized: "%d 分钟", bundle: .module, comment: "Runtime minutes"), runtime))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if let genres = movie.genres, !genres.isEmpty {
                    Text(genres.prefix(3).map(MovieGenre.localizedName).joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }

                if movie.isInLibrary {
                    Label(
                        movie.hasFile == true
                            ? String(localized: "已入库", bundle: .module, comment: "Downloaded")
                            : String(localized: "已在 Radarr", bundle: .module, comment: "In Radarr"),
                        systemImage: movie.hasFile == true ? "checkmark.circle.fill" : "bookmark.fill"
                    )
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(movie.hasFile == true ? .green : .blue)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right").accessibilityHidden(true)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 6)
        }
        .padding(.vertical, 4)
    }

    private var posterThumb: some View {
        CachedRemoteImage(url: movie.posterURL.flatMap { URL(string: $0) }, targetWidth: 185)
            .frame(width: 56, height: 84)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

#if DEBUG
#Preview {
    RadarrSearchView()
}
#endif
