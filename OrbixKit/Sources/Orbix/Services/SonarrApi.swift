import Foundation

/// Sonarr v3/v4 API（与 Radarr 同构）。用户服务器尚未安装 Sonarr，
/// 所有入口都必须优雅处理未配置状态。
actor SonarrApi {
    static let shared = SonarrApi()
    private let client: ArrAPIClient

    init(session: URLSession? = nil, config: ArrInstanceConfig? = nil) {
        client = ArrAPIClient(service: .sonarr, session: session, config: config)
    }

    func systemStatus(config: ArrInstanceConfig? = nil) async throws -> String {
        try await client.systemStatus(config: config)
    }

    func lookup(_ term: String) async throws -> [SonarrSeries] {
        let data = try await client.request(
            "series/lookup",
            query: [URLQueryItem(name: "term", value: term)],
            timeout: 60
        )
        return try JSONDecoder().decode([SonarrSeries].self, from: data)
    }

    func series(id: Int) async throws -> SonarrSeries {
        let data = try await client.request("series/\(id)", timeout: 30)
        return try JSONDecoder().decode(SonarrSeries.self, from: data)
    }

    /// 已在 Sonarr 中的剧集（按 tvdbId 匹配），不在则 nil
    func existingSeries(tvdbId: Int) async throws -> SonarrSeries? {
        let data = try await client.request("series", timeout: 60)
        let all = try JSONDecoder().decode([SonarrSeries].self, from: data)
        return all.first { $0.tvdbId == tvdbId && $0.isInLibrary }
    }

    func qualityProfiles() async throws -> [RadarrQualityProfile] {
        let data = try await client.request("qualityprofile")
        return try JSONDecoder().decode([RadarrQualityProfile].self, from: data)
    }

    func rootFolders() async throws -> [RadarrRootFolder] {
        let data = try await client.request("rootfolder")
        return try JSONDecoder().decode([RadarrRootFolder].self, from: data)
    }

    /// 添加剧集；已存在时直接返回已有记录。不会自动搜索下载（searchForMissingEpisodes=false），
    /// 资源由用户在集/整季页手动搜索抓取，与 Radarr 流程一致。
    func addSeries(_ series: SonarrSeries, qualityProfileId: Int, rootFolderPath: String,
                   monitorMode: SonarrMonitorMode) async throws -> SonarrSeries {
        if series.isInLibrary { return series }
        if let existing = try await existingSeries(tvdbId: series.tvdbId) { return existing }

        let payload = Self.makeAddPayload(series: series, qualityProfileId: qualityProfileId,
                                          rootFolderPath: rootFolderPath, monitorMode: monitorMode)
        let body = try JSONSerialization.data(withJSONObject: payload)
        let data = try await client.request("series", method: "POST", body: body, timeout: 90)
        UserDefaults.standard.set(qualityProfileId, forKey: "sonarr_quality_profile")
        UserDefaults.standard.set(rootFolderPath, forKey: "sonarr_root_folder")
        return try JSONDecoder().decode(SonarrSeries.self, from: data)
    }

    static func makeAddPayload(series: SonarrSeries, qualityProfileId: Int,
                               rootFolderPath: String, monitorMode: SonarrMonitorMode) -> [String: Any] {
        let seasons: [[String: Any]] = (series.seasons ?? []).map {
            ["seasonNumber": $0.seasonNumber, "monitored": monitorMode != .none]
        }
        return [
            "title": series.title,
            "tvdbId": series.tvdbId,
            "qualityProfileId": qualityProfileId,
            "rootFolderPath": rootFolderPath,
            "monitored": monitorMode != .none,
            "seasonFolder": true,
            "seasons": seasons,
            "addOptions": [
                "monitor": monitorMode.rawValue,
                "searchForMissingEpisodes": false,
                "searchForCutoffUnmetEpisodes": false
            ]
        ]
    }

    func episodes(seriesId: Int) async throws -> [SonarrEpisode] {
        let data = try await client.request(
            "episode",
            query: [URLQueryItem(name: "seriesId", value: String(seriesId))],
            timeout: 60
        )
        return try JSONDecoder().decode([SonarrEpisode].self, from: data)
    }

    /// 单集交互式资源搜索（索引器慢，超时放宽）
    func releases(episodeId: Int) async throws -> [RadarrRelease] {
        let data = try await client.request(
            "release",
            query: [URLQueryItem(name: "episodeId", value: String(episodeId))],
            timeout: 180
        )
        return try JSONDecoder().decode([RadarrRelease].self, from: data)
    }

    /// 整季包资源搜索
    func releases(seriesId: Int, seasonNumber: Int) async throws -> [RadarrRelease] {
        let data = try await client.request(
            "release",
            query: [
                URLQueryItem(name: "seriesId", value: String(seriesId)),
                URLQueryItem(name: "seasonNumber", value: String(seasonNumber))
            ],
            timeout: 180
        )
        return try JSONDecoder().decode([RadarrRelease].self, from: data)
    }

    func grabRelease(guid: String, indexerId: Int) async throws {
        let payload: [String: Any] = ["guid": guid, "indexerId": indexerId]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await client.request("release", method: "POST", body: body, timeout: 60)
    }

    func queue(pageSize: Int = 100) async throws -> SonarrQueuePage {
        let data = try await client.request("queue", query: [
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "pageSize", value: String(pageSize)),
            URLQueryItem(name: "includeSeries", value: "true"),
            URLQueryItem(name: "includeEpisode", value: "true"),
            URLQueryItem(name: "sortKey", value: "timeleft"),
            URLQueryItem(name: "sortDirection", value: "ascending")
        ], timeout: 30)
        return try JSONDecoder().decode(SonarrQueuePage.self, from: data)
    }
}
