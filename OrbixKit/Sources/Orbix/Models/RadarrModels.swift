import Foundation

// MARK: - Radarr 配置

struct RadarrConfig: Equatable {
    var name: String
    /// 完整实例地址，如 http://192.168.1.10:7878 或 https://example.com/radarr
    var url: String
    var apiKey: String

    init(name: String = "Radarr", url: String = "", apiKey: String = "") {
        self.name = name
        self.url = url
        self.apiKey = apiKey
    }

    /// 旧版 host/port/https 配置的兼容入口
    init(host: String, port: Int, https: Bool, apiKey: String) {
        self.name = "Radarr"
        self.url = host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ""
            : QBitApi.buildUrl(host: host, port: port, https: https)
        self.apiKey = apiKey
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Radarr" : trimmed
    }

    var baseURL: String { Self.normalizedURL(url) ?? "" }

    var isConfigured: Bool {
        !baseURL.isEmpty
            && !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 把用户粘贴的地址规范化为可直接拼 /api/v3 的 base URL。
    /// 裸 IP / 本地主机补 http 和默认端口 7878，裸域名补 https，
    /// 保留反向代理子路径，去掉尾部斜杠、query 和误粘的 /api/v3。
    static func normalizedURL(_ raw: String, defaultPort: Int = 7878) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if !text.contains("://") {
            guard let probe = URLComponents(string: "http://" + text),
                  let host = probe.host, !host.isEmpty else { return nil }
            if probe.port != nil || isLocalHost(host) {
                text = "http://" + text
            } else {
                text = "https://" + text
            }
        }

        guard var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else { return nil }
        if let port = components.port, !(1...65535).contains(port) { return nil }

        components.scheme = scheme
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil

        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        if path.hasSuffix("/api/v3") { path.removeLast("/api/v3".count) }
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path

        if components.port == nil && scheme == "http" && isLocalHost(host) {
            components.port = defaultPort
        }

        guard let result = components.url?.absoluteString else { return nil }
        return result.hasSuffix("/") ? String(result.dropLast()) : result
    }

    private static func isLocalHost(_ host: String) -> Bool {
        let lower = host.lowercased()
        if lower == "localhost" || lower.hasSuffix(".local") || !lower.contains(".") {
            return true
        }
        if lower.contains(":") { return true } // IPv6
        let parts = lower.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { Int($0) != nil }
    }

    static func load() -> RadarrConfig {
        let persistence = PersistenceService.shared
        var url = persistence.radarrURL
        if url.isEmpty, !persistence.radarrHost.isEmpty {
            // 旧版 host/port/https 配置迁移为完整 URL
            url = QBitApi.buildUrl(host: persistence.radarrHost,
                                   port: persistence.radarrPort,
                                   https: persistence.radarrHttps)
        }
        return RadarrConfig(
            name: persistence.radarrName,
            url: url,
            apiKey: KeychainService.loadString(forKey: "radarr_api_key") ?? ""
        )
    }

    func save() {
        let persistence = PersistenceService.shared
        persistence.radarrName = displayName
        persistence.radarrURL = baseURL.isEmpty
            ? url.trimmingCharacters(in: .whitespacesAndNewlines)
            : baseURL
        // 同步写回旧字段，降级到旧版本时配置还在（子路径会丢失）
        if let components = URLComponents(string: baseURL), let host = components.host {
            persistence.radarrHost = host
            persistence.radarrPort = components.port ?? (components.scheme == "https" ? 443 : 80)
            persistence.radarrHttps = components.scheme == "https"
        }
        KeychainService.saveString(apiKey, forKey: "radarr_api_key")
    }

    static func clearSaved() {
        let persistence = PersistenceService.shared
        persistence.radarrName = "Radarr"
        persistence.radarrURL = ""
        persistence.radarrHost = ""
        persistence.radarrPort = 7878
        persistence.radarrHttps = false
        KeychainService.delete(key: "radarr_api_key")
    }
}

// MARK: - 电影

struct RadarrMovie: Codable, Identifiable, Equatable {
    /// 在 Radarr 片库中的 id，未添加时为 nil 或 0
    var libraryId: Int?
    let title: String
    let year: Int
    let tmdbId: Int
    let overview: String?
    let remotePoster: String?
    let runtime: Int?
    let genres: [String]?
    let ratings: RadarrRatings?
    let hasFile: Bool?
    let images: [RadarrImage]?
    let originalTitle: String?
    let alternateTitles: [RadarrAlternateTitle]?
    var isExisting: Bool?
    let isTrending: Bool?
    let isPopular: Bool?
    let isExcluded: Bool?
    let isRecommendation: Bool?
    let studio: String?

    var id: Int { tmdbId }

    var isInLibrary: Bool { (libraryId ?? 0) > 0 || isExisting == true }

    var posterURL: String? {
        if let remotePoster, !remotePoster.isEmpty { return remotePoster }
        return images?.first(where: { $0.coverType == "poster" })?.remoteUrl
    }

    var ratingValue: Double? {
        ratings?.tmdb?.value ?? ratings?.imdb?.value
    }

    enum CodingKeys: String, CodingKey {
        case libraryId = "id"
        case title, year, tmdbId, overview, remotePoster, runtime, genres, ratings, hasFile, images, originalTitle, studio, alternateTitles, isExisting, isTrending, isPopular, isExcluded, isRecommendation
    }

    static func == (lhs: RadarrMovie, rhs: RadarrMovie) -> Bool {
        lhs.tmdbId == rhs.tmdbId && lhs.libraryId == rhs.libraryId &&
        lhs.title == rhs.title && lhs.year == rhs.year &&
        lhs.hasFile == rhs.hasFile && lhs.isExisting == rhs.isExisting &&
        lhs.posterURL == rhs.posterURL && lhs.ratingValue == rhs.ratingValue &&
        lhs.overview == rhs.overview && lhs.runtime == rhs.runtime &&
        lhs.genres == rhs.genres && lhs.originalTitle == rhs.originalTitle &&
        lhs.isTrending == rhs.isTrending && lhs.isPopular == rhs.isPopular &&
        lhs.isExcluded == rhs.isExcluded && lhs.isRecommendation == rhs.isRecommendation
    }
}

struct RadarrRatings: Codable {
    let tmdb: RadarrRatingValue?
    let imdb: RadarrRatingValue?
}

struct RadarrRatingValue: Codable {
    let value: Double?
}

struct RadarrImage: Codable {
    let coverType: String?
    let remoteUrl: String?
}

// MARK: - 添加电影所需

struct RadarrQualityProfile: Codable, Identifiable {
    let id: Int
    let name: String
}

struct RadarrRootFolder: Codable, Identifiable {
    let id: Int
    let path: String
}

struct RadarrSystemStatus: Codable {
    let version: String?
}

// MARK: - 下载资源（release）

struct RadarrRelease: Codable, Identifiable {
    let guid: String
    let title: String
    let size: Int64?
    let indexer: String?
    let indexerId: Int?
    let seeders: Int?
    let leechers: Int?
    let quality: RadarrReleaseQuality?
    let magnetUrl: String?
    let downloadUrl: String?
    let rejected: Bool?
    let rejections: [String]?
    /// "torrent" 或 "usenet"，qBittorrent 只能下载 torrent
    let protocolName: String?

    var id: String { guid }

    var isTorrent: Bool { (protocolName ?? "torrent") == "torrent" }

    /// 优先磁力链接，其次种子文件链接，交给 qBittorrent 均可
    var downloadLink: String? {
        if let magnetUrl, !magnetUrl.isEmpty { return magnetUrl }
        if let downloadUrl, !downloadUrl.isEmpty { return downloadUrl }
        return nil
    }

    var rejectionReason: String? {
        guard rejected == true else { return nil }
        let reason = rejections?.joined(separator: "\n") ?? ""
        return reason.isEmpty ? "资源不符合 Radarr 的匹配或质量要求" : reason
    }

    var qualityName: String? { quality?.quality?.name }

    enum CodingKeys: String, CodingKey {
        case guid, title, size, indexer, indexerId, seeders, leechers, quality, magnetUrl, downloadUrl, rejected, rejections
        case protocolName = "protocol"
    }
}

struct RadarrReleaseQuality: Codable {
    let quality: RadarrReleaseQualityInner?
}

struct RadarrReleaseQualityInner: Codable {
    let name: String?
}

struct RadarrAlternateTitle: Codable {
    let title: String
}

struct RadarrDownloadPage: Decodable {
    let records: [RadarrDownloadRecord]
}

struct RadarrDownloadRecord: Decodable {
    let movieId: Int?
    let downloadId: String?
}

struct MoviePosterCatalog {
    let movies: [RadarrMovie]
    let movieIDsByHash: [String: Int]
}
