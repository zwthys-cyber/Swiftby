import Foundation

// MARK: - Radarr 配置

struct RadarrConfig: Equatable {
    var name: String
    /// 完整实例地址，如 http://192.168.1.10:7878 或 https://example.com/radarr
    var url: String
    /// 备用地址（可选）；主地址网络不通时自动切换，如内网 IP + 外网域名
    var backupURL: String
    var apiKey: String

    init(name: String = "Radarr", url: String = "", backupURL: String = "", apiKey: String = "") {
        self.name = name
        self.url = url
        self.backupURL = backupURL
        self.apiKey = apiKey
    }

    /// 旧版 host/port/https 配置的兼容入口
    init(host: String, port: Int, https: Bool, apiKey: String) {
        self.name = "Radarr"
        self.url = host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ""
            : QBitApi.buildUrl(host: host, port: port, https: https)
        self.backupURL = ""
        self.apiKey = apiKey
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Radarr" : trimmed
    }

    var baseURL: String { Self.normalizedURL(url) ?? "" }

    var backupBaseURL: String { Self.normalizedURL(backupURL) ?? "" }

    /// 本次请求依次尝试的地址：会话内上次能通的优先
    func candidateBaseURLs(preferred: String?) -> [String] {
        AddressFallback.orderedCandidates(primary: baseURL, backup: backupBaseURL, preferred: preferred)
    }

    var isConfigured: Bool {
        !baseURL.isEmpty
            && !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 把用户粘贴的地址规范化为可直接拼 /api/v3 的 base URL。
    /// 裸 IP / 本地主机补 http 和默认端口（Radarr 7878，qBittorrent 登录传 8080），裸域名补 https，
    /// 保留反向代理子路径，去掉尾部斜杠、query 和误粘的 /api/v3。
    static func normalizedURL(_ raw: String, defaultPort: Int = 7878) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if !text.contains("://") {
            text = ServerConfig.bracketedIPv6Host(text)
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
        if path.hasSuffix("/api/v1") { path.removeLast("/api/v1".count) }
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
            backupURL: persistence.radarrBackupURL,
            apiKey: KeychainService.loadString(forKey: "radarr_api_key") ?? ""
        )
    }

    func save() {
        let persistence = PersistenceService.shared
        persistence.radarrName = displayName
        persistence.radarrURL = baseURL.isEmpty
            ? url.trimmingCharacters(in: .whitespacesAndNewlines)
            : baseURL
        persistence.radarrBackupURL = backupBaseURL.isEmpty
            ? backupURL.trimmingCharacters(in: .whitespacesAndNewlines)
            : backupBaseURL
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
        persistence.radarrBackupURL = ""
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
    var qualityProfileId: Int?
    var monitored: Bool?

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
        case title, year, tmdbId, overview, remotePoster, runtime, genres, ratings, hasFile, images, originalTitle, studio, alternateTitles, isExisting, isTrending, isPopular, isExcluded, isRecommendation, qualityProfileId, monitored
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
        let reasons = (rejections ?? []).map { RadarrRejectionTranslator.translate($0) }
        return reasons.isEmpty ? String(localized: "资源不符合 Radarr 的匹配或质量要求", bundle: .module, comment: "Release does not meet requirements") : reasons.joined(separator: "\n")
    }

    var qualityName: String? { quality?.quality?.name }

    enum CodingKeys: String, CodingKey {
        case guid, title, size, indexer, indexerId, seeders, leechers, quality, magnetUrl, downloadUrl, rejected, rejections
        case protocolName = "protocol"
    }
}

/// Radarr returns rejection reasons in English; translate the common ones
/// so the warning shown on each release is readable. Unknown reasons pass
/// through unchanged rather than losing information.
enum RadarrRejectionTranslator {
    static func translate(_ reason: String, locale: Locale = .current) -> String {
        // 英文等非中文环境直接显示 Radarr 原文，不再混排中文译文
        guard locale.language.languageCode?.identifier == "zh" else { return reason }
        let rules: [(pattern: String, template: String)] = [
            (#"^(.+) is not wanted in profile$"#, "质量配置不接受 $1"),
            (#"^([0-9.]+ GB) is too big, maximum size is ([0-9.]+ GB).*$"#, "体积 $1 超过上限 $2"),
            (#"^([0-9.]+ GB) is smaller than minimum allowed ([0-9.]+ GB).*$"#, "体积 $1 小于最低要求 $2"),
            (#"^([0-9.]+ GB) is larger than maximum allowed ([0-9.]+ GB).*$"#, "体积 $1 超过该画质上限 $2"),
            (#"^Not enough seeders: ([0-9]+)\. Minimum seeders: ([0-9]+)$"#, "做种数不足：$1（至少需要 $2）"),
            (#"^Not enough peers: ([0-9]+)\. Minimum peers: ([0-9]+)$"#, "连接数不足：$1（至少需要 $2）"),
            (#"^Unknown Movie\..*$"#, "无法根据标题匹配到这部电影"),
            (#"^Hardcode subs found: (.+)$"#, "含硬字幕：$1"),
            (#"^Existing file on disk is of equal or higher preference.*$"#, "已有文件画质相同或更高"),
            (#"^.*[Bb]locklisted.*$"#, "已被列入黑名单"),
            (#"^.*cutoff.*already.*met.*$"#, "已达到质量上限，无需升级"),
            (#"^Release is not for this movie.*$"#, "该资源不属于这部电影"),
            (#"^Wrong movie.*$"#, "匹配到了错误的电影"),
        ]
        for rule in rules {
            if let regex = try? NSRegularExpression(pattern: rule.pattern),
               regex.firstMatch(in: reason, range: NSRange(reason.startIndex..., in: reason)) != nil {
                return regex.stringByReplacingMatches(
                    in: reason,
                    range: NSRange(reason.startIndex..., in: reason),
                    withTemplate: rule.template
                )
            }
        }
        if let match = reason.range(of: #"^Original Language \((.+)\) is wanted, but found (.+)$"#, options: .regularExpression) {
            _ = match
            let parts = reason
                .replacingOccurrences(of: "Original Language (", with: "")
                .replacingOccurrences(of: ") is wanted, but found ", with: "|")
                .split(separator: "|")
            if parts.count == 2 {
                return "需要原语言（\(languageName(String(parts[0])))），但该资源是\(languageName(String(parts[1])))"
            }
        }
        return reason
    }

    private static func languageName(_ english: String) -> String {
        switch english {
        case "English": return "英语"
        case "French": return "法语"
        case "Spanish": return "西班牙语"
        case "German": return "德语"
        case "Italian": return "意大利语"
        case "Russian": return "俄语"
        case "Japanese": return "日语"
        case "Korean": return "韩语"
        case "Chinese": return "中文"
        default: return english
        }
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

// MARK: - 队列 / 历史

struct RadarrQueuePage: Decodable {
    let records: [RadarrQueueRecord]
    let totalRecords: Int?
}

struct RadarrQueueRecord: Decodable, Identifiable {
    let id: Int
    let movieId: Int?
    let title: String?
    let size: Int64?
    let sizeleft: Int64?
    let timeleft: String?
    let status: String?
    let trackedDownloadStatus: String?
    let trackedDownloadState: String?
    let errorMessage: String?
    let downloadId: String?
    let indexer: String?
    let movie: RadarrQueueMovie?

    var displayTitle: String { movie?.title ?? title ?? "" }

    /// 0...1
    var progress: Double {
        guard let size, size > 0, let sizeleft else { return 0 }
        return min(1, max(0, 1 - Double(sizeleft) / Double(size)))
    }

    var statusLabel: String {
        if let errorMessage, !errorMessage.isEmpty { return errorMessage }
        switch (trackedDownloadState ?? status ?? "").lowercased() {
        case "downloading": return String(localized: "下载中", bundle: .module, comment: "Downloading")
        case "importpending", "importing": return String(localized: "导入中", bundle: .module, comment: "Importing")
        case "imported": return String(localized: "已导入", bundle: .module, comment: "Imported")
        case "failedpending", "failed": return String(localized: "下载失败", bundle: .module, comment: "Download failed")
        case "queued", "delay": return String(localized: "排队中", bundle: .module, comment: "Queued")
        case "paused": return String(localized: "已暂停", bundle: .module, comment: "Paused")
        case "warning": return String(localized: "需要注意", bundle: .module, comment: "Warning")
        default: return status ?? trackedDownloadState ?? ""
        }
    }
}

struct RadarrQueueMovie: Decodable {
    let title: String?
    let year: Int?
}

struct RadarrHistoryPage: Decodable {
    let records: [RadarrHistoryRecord]
    let totalRecords: Int?
}

struct RadarrHistoryRecord: Decodable, Identifiable {
    let id: Int
    let movieId: Int?
    let sourceTitle: String?
    let date: String?
    /// grabbed / downloadFolderImported / downloadFailed / movieFileDeleted 等
    let eventType: String?
    let movie: RadarrQueueMovie?

    var displayTitle: String { movie?.title ?? sourceTitle ?? "" }

    var eventLabel: String {
        switch eventType {
        case "grabbed": return String(localized: "已抓取", bundle: .module, comment: "Grabbed")
        case "downloadFolderImported": return String(localized: "已入库", bundle: .module, comment: "Imported")
        case "downloadFailed": return String(localized: "下载失败", bundle: .module, comment: "Download failed")
        case "downloadIgnored": return String(localized: "已忽略", bundle: .module, comment: "Ignored")
        case "movieFileDeleted": return String(localized: "文件已删除", bundle: .module, comment: "File deleted")
        case "movieFileRenamed": return String(localized: "文件已重命名", bundle: .module, comment: "File renamed")
        default: return eventType ?? ""
        }
    }

    var dateValue: Date? {
        guard let date else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: date) ?? ISO8601DateFormatter().date(from: date)
    }
}
