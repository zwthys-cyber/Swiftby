import Foundation

actor RadarrApi {
    static let shared = RadarrApi()
    private let session: URLSession
    private let configuredOverride: RadarrConfig?
    private var releaseConfig: RadarrConfig?
    private var releaseCache: [Int: (Date, [RadarrRelease])] = [:]
    private var releaseTasks: [Int: (UUID, Task<[RadarrRelease], Error>)] = [:]
    private var discoveryConfig: RadarrConfig?
    private var discoveryCache: [MovieDiscoveryCategory: (Date, [RadarrMovie])] = [:]
    /// 本次会话上次连通的地址（主/备用之一），后续请求优先用它
    private var preferredBaseURL: String?

    init(session: URLSession? = nil, config: RadarrConfig? = nil) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 180
        self.session = session ?? URLSession(configuration: cfg)
        self.configuredOverride = config
    }

    enum RadarrError: LocalizedError {
        case notConfigured
        case unauthorized
        case noDefaults
        case http(Int)
        /// 服务端返回的具体错误消息（如 400 校验失败原因）
        case server(status: Int, message: String)
        case connectionLost

        var errorDescription: String? {
            switch self {
            case .notConfigured: return String(localized: "未配置 Radarr 服务器", bundle: .module, comment: "Radarr not configured")
            case .unauthorized: return String(localized: "API Key 无效", bundle: .module, comment: "Invalid API key")
            case .noDefaults: return String(localized: "请先选择有效的质量配置和电影目录", bundle: .module, comment: "Missing quality profile or root folder")
            case .http(let code): return String(format: String(localized: "服务器返回 HTTP %d，请稍后重试。", bundle: .module, comment: "Radarr HTTP error"), code)
            case .server(_, let message): return message
            case .connectionLost: return String(localized: "与 Radarr 的连接中断，自动重试后仍失败。索引器可能响应过慢，请稍后再试。", bundle: .module, comment: "Radarr connection lost after retry")
            }
        }
    }

    private func request(
        _ path: String,
        query: [URLQueryItem] = [],
        method: String = "GET",
        body: Data? = nil,
        timeout: TimeInterval = 15,
        config overrideConfig: RadarrConfig? = nil
    ) async throws -> Data {
        let config = overrideConfig ?? configuredOverride ?? RadarrConfig.load()
        guard config.isConfigured else { throw RadarrError.notConfigured }

        // 主地址网络不通时自动切备用地址；连通的地址在本次会话内优先。
        let candidates = config.candidateBaseURLs(preferred: preferredBaseURL)
        var lastError: Error = URLError(.badURL)
        for (index, baseURL) in candidates.enumerated() {
            do {
                let data = try await perform(baseURL: baseURL, config: config, path: path,
                                             query: query, method: method, body: body, timeout: timeout)
                preferredBaseURL = baseURL
                return data
            } catch {
                lastError = error
                let hasNext = index < candidates.count - 1
                guard hasNext, AddressFallback.shouldFallback(error: error, method: method) else {
                    throw error
                }
            }
        }
        throw lastError
    }

    private func perform(
        baseURL: String,
        config: RadarrConfig,
        path: String,
        query: [URLQueryItem],
        method: String,
        body: Data?,
        timeout: TimeInterval
    ) async throws -> Data {
        guard let url = QueryEncoding.url(base: "\(baseURL)/api/v3/\(path)", query: query) else {
            throw URLError(.badURL)
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue(config.apiKey, forHTTPHeaderField: "X-Api-Key")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        switch http.statusCode {
        case 200...299: return data
        case 401, 403: throw RadarrError.unauthorized
        default:
            if let message = FriendlyError.arrServerMessage(from: data) {
                throw RadarrError.server(status: http.statusCode, message: message)
            }
            throw RadarrError.http(http.statusCode)
        }
    }

    // MARK: - API

    /// 连接测试，成功返回 Radarr 版本号。传入 config 时用给定配置测试（不要求已保存）
    func systemStatus(config: RadarrConfig? = nil) async throws -> String {
        let data = try await request("system/status", config: config)
        let status = try JSONDecoder().decode(RadarrSystemStatus.self, from: data)
        return status.version ?? "?"
    }

    /// 按片名搜索电影（TMDB 元数据 + 是否已在片库）
    func lookup(_ term: String) async throws -> [RadarrMovie] {
        let data = try await request("movie/lookup", query: [URLQueryItem(name: "term", value: term)], timeout: 60)
        return try JSONDecoder().decode([RadarrMovie].self, from: data)
    }

    /// Radarr supplies TMDB-backed discovery; this GET never registers or downloads movies.
    func discover(_ category: MovieDiscoveryCategory, force: Bool = false) async throws -> [RadarrMovie] {
        let config = configuredOverride ?? RadarrConfig.load()
        guard config.isConfigured else { throw RadarrError.notConfigured }
        if discoveryConfig != config {
            discoveryCache.removeAll()
            discoveryConfig = config
        }
        if !force, let (date, movies) = discoveryCache[category], Date().timeIntervalSince(date) < 900 {
            return movies
        }
        let data = try await request("importlist/movie", query: [
            URLQueryItem(name: "includeRecommendations", value: (category == .all || category == .recommended) ? "true" : "false"),
            URLQueryItem(name: "includeTrending", value: (category == .all || category == .trending) ? "true" : "false"),
            URLQueryItem(name: "includePopular", value: (category == .all || category == .popular) ? "true" : "false")
        ], timeout: 90, config: config)
        let decoded = try JSONDecoder().decode([RadarrMovie].self, from: data)
        try Task.checkCancellation()
        let movies = MovieDiscoveryFilter.select(decoded, category: category)
        if discoveryConfig == config { discoveryCache[category] = (Date(), movies) }
        return movies
    }

    func invalidateDiscovery() { discoveryCache.removeAll() }

    func posterCatalog() async throws -> MoviePosterCatalog {
        async let libraryData = request("movie", timeout: 60)
        async let queueData = try? request("queue", query: [
            URLQueryItem(name: "page", value: "1"), URLQueryItem(name: "pageSize", value: "1000")
        ], timeout: 30)
        async let historyData = try? request("history", query: [
            URLQueryItem(name: "page", value: "1"), URLQueryItem(name: "pageSize", value: "100"),
            URLQueryItem(name: "sortKey", value: "date"), URLQueryItem(name: "sortDirection", value: "descending")
        ], timeout: 30)
        let data = try await libraryData
        let movies = try JSONDecoder().decode([RadarrMovie].self, from: data)
        var ids: [String: Int] = [:]
        // Prefer current queue associations over old history records.
        for data in [await historyData, await queueData] {
            guard let data, let page = try? JSONDecoder().decode(RadarrDownloadPage.self, from: data) else { continue }
            for record in page.records.reversed() {
                if let hash = record.downloadId, let movieID = record.movieId {
                    ids[hash.lowercased()] = movieID
                }
            }
        }
        return MoviePosterCatalog(movies: movies, movieIDsByHash: ids)
    }

    func qualityProfiles() async throws -> [RadarrQualityProfile] {
        let data = try await request("qualityprofile")
        return try JSONDecoder().decode([RadarrQualityProfile].self, from: data)
    }

    func rootFolders() async throws -> [RadarrRootFolder] {
        let data = try await request("rootfolder")
        return try JSONDecoder().decode([RadarrRootFolder].self, from: data)
    }

    /// 确保电影在片库中；新增时使用用户选择的目录、质量和监控设置。
    /// 登记是调用资源搜索接口的前提，不会触发 Radarr 自己下载。
    func ensureInLibrary(_ movie: RadarrMovie, qualityProfileId: Int, rootFolderPath: String, monitored: Bool) async throws -> Int {
        if let id = movie.libraryId, id > 0 { return id }

        // 可能之前已登记过，先按 tmdbId 查
        if let id = try await existingMovieID(tmdbId: movie.tmdbId) { return id }

        async let profiles = qualityProfiles()
        async let folders = rootFolders()
        guard let profile = try await profiles.first(where: { $0.id == qualityProfileId }),
              let folder = try await folders.first(where: { $0.path == rootFolderPath }) else {
            throw RadarrError.noDefaults
        }
        UserDefaults.standard.set(profile.id, forKey: "radarr_quality_profile")
        UserDefaults.standard.set(folder.path, forKey: "radarr_root_folder")
        let payload: [String: Any] = [
            "title": movie.title,
            "tmdbId": movie.tmdbId,
            "year": movie.year,
            "qualityProfileId": profile.id,
            "rootFolderPath": folder.path,
            "monitored": monitored,
            "addOptions": ["searchForMovie": false]
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        do {
            let data = try await request("movie", method: "POST", body: body, timeout: 90)
            struct Added: Codable { let id: Int }
            return try JSONDecoder().decode(Added.self, from: data).id
        } catch let error as URLError where [.timedOut, .networkConnectionLost].contains(error.code) {
            // A timed-out POST may already have registered the movie. Recover its ID;
            // never repeat a non-idempotent add or require a second user tap.
            for _ in 0..<3 {
                try Task.checkCancellation()
                try await Task.sleep(nanoseconds: 1_000_000_000)
                if let id = try? await existingMovieID(tmdbId: movie.tmdbId) { return id }
            }
            throw error
        }
    }

    func existingMovieID(tmdbId: Int) async throws -> Int? {
        let data = try await request("movie", query: [URLQueryItem(name: "tmdbId", value: String(tmdbId))], timeout: 60)
        let existing = try JSONDecoder().decode([RadarrMovie].self, from: data)
        guard let id = existing.first?.libraryId, id > 0 else { return nil }
        return id
    }

    /// The default removes only the record. File deletion is always an explicit opt-in.
    func deleteMovie(id: Int, deleteFiles: Bool = false, addImportExclusion: Bool = false) async throws {
        guard id > 0 else { throw URLError(.badURL) }
        _ = try await request("movie/\(id)", query: [
            URLQueryItem(name: "deleteFiles", value: deleteFiles ? "true" : "false"),
            URLQueryItem(name: "addImportExclusion", value: addImportExclusion ? "true" : "false")
        ], method: "DELETE", timeout: 60)
        await MainActor.run { StorageRefreshCoordinator.shared.schedule(deleteFiles: deleteFiles) }
    }

    /// 通过 Radarr 的索引器交互式搜索电影的下载资源（可能需要几十秒）
    /// - Parameter forceRefresh: explicit user search bypasses the 5-minute
    ///   cache (an in-flight search is still joined, it is already fresh).
    func releases(movieId: Int, forceRefresh: Bool = false) async throws -> [RadarrRelease] {
        try Task.checkCancellation()
        let config = configuredOverride ?? RadarrConfig.load()
        if releaseConfig != config {
            for (_, task) in releaseTasks.values { task.cancel() }
            releaseTasks.removeAll()
            releaseCache.removeAll()
            releaseConfig = config
        }
        if !forceRefresh, let (date, releases) = releaseCache[movieId], Date().timeIntervalSince(date) < 300 {
            return releases
        }
        if let (_, task) = releaseTasks[movieId] {
            return try await task.value
        }
        let token = UUID()
        // This shared task outlives an individual view's wait. Reopening the same
        // movie joins it instead of starting another expensive indexer search.
        let task = Task { [self] in
            // Interactive search is a long synchronous GET while Radarr waits on
            // every indexer. A dropped connection loses the whole result, so
            // retry this idempotent GET once before surfacing an error.
            for attempt in 0...1 {
                do {
                    let data = try await request(
                        "release", query: [URLQueryItem(name: "movieId", value: String(movieId))],
                        timeout: 180, config: config
                    )
                    return try JSONDecoder().decode([RadarrRelease].self, from: data)
                } catch let error as URLError where error.code == .networkConnectionLost {
                    if attempt == 1 { throw RadarrError.connectionLost }
                    try await Task.sleep(nanoseconds: 2_000_000_000)
                }
            }
            throw RadarrError.connectionLost
        }
        releaseTasks[movieId] = (token, task)
        do {
            let found = try await task.value
            if releaseTasks[movieId]?.0 == token {
                releaseCache[movieId] = (Date(), found)
                releaseTasks.removeValue(forKey: movieId)
            }
            return found
        } catch {
            if releaseTasks[movieId]?.0 == token { releaseTasks.removeValue(forKey: movieId) }
            throw error
        }
    }

    func movie(id: Int) async throws -> RadarrMovie {
        let data = try await request("movie/\(id)", timeout: 30)
        return try JSONDecoder().decode(RadarrMovie.self, from: data)
    }

    /// 修改已登记电影的质量配置与监控状态。
    /// 先 GET 完整对象再改两个字段 PUT 回去，避免丢掉 path/images 等服务端字段。
    func updateMovie(id: Int, qualityProfileId: Int, monitored: Bool) async throws {
        let data = try await request("movie/\(id)", timeout: 30)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.badServerResponse)
        }
        let payload = Self.mutatedMoviePayload(object, qualityProfileId: qualityProfileId, monitored: monitored)
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await request("movie/\(id)", method: "PUT", body: body, timeout: 60)
    }

    static func mutatedMoviePayload(_ object: [String: Any], qualityProfileId: Int,
                                    monitored: Bool) -> [String: Any] {
        var payload = object
        payload["qualityProfileId"] = qualityProfileId
        payload["monitored"] = monitored
        return payload
    }

    func queue(pageSize: Int = 100) async throws -> RadarrQueuePage {
        let data = try await request("queue", query: [
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "pageSize", value: String(pageSize)),
            URLQueryItem(name: "includeMovie", value: "true"),
            URLQueryItem(name: "sortKey", value: "timeleft"),
            URLQueryItem(name: "sortDirection", value: "ascending")
        ], timeout: 30)
        return try JSONDecoder().decode(RadarrQueuePage.self, from: data)
    }

    func history(pageSize: Int = 50) async throws -> RadarrHistoryPage {
        let data = try await request("history", query: [
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "pageSize", value: String(pageSize)),
            URLQueryItem(name: "includeMovie", value: "true"),
            URLQueryItem(name: "sortKey", value: "date"),
            URLQueryItem(name: "sortDirection", value: "descending")
        ], timeout: 30)
        return try JSONDecoder().decode(RadarrHistoryPage.self, from: data)
    }

    /// 由 Radarr 抓取资源，保留下载分类、历史记录和下载完成后的自动导入。
    func grabRelease(guid: String, indexerId: Int) async throws {
        let payload: [String: Any] = ["guid": guid, "indexerId": indexerId]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await request("release", method: "POST", body: body, timeout: 60)
    }
}
