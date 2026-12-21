import Foundation

/// Sonarr 剧集（series/lookup 与 series 列表共用；未添加时 id 为 0/nil）
struct SonarrSeries: Codable, Identifiable, Equatable {
    var libraryId: Int?
    let title: String
    let year: Int?
    let tvdbId: Int
    let tmdbId: Int?
    let imdbId: String?
    let overview: String?
    let remotePoster: String?
    let images: [RadarrImage]?
    let genres: [String]?
    let status: String?
    let network: String?
    let runtime: Int?
    let monitored: Bool?
    let qualityProfileId: Int?
    let rootFolderPath: String?
    let seasons: [SonarrSeason]?
    let ratings: SonarrRatings?
    let firstAired: String?
    let ended: Bool?

    var id: Int { tvdbId }
    var isInLibrary: Bool { (libraryId ?? 0) > 0 }

    var posterURL: String? {
        if let remotePoster, !remotePoster.isEmpty { return remotePoster }
        return images?.first(where: { $0.coverType == "poster" })?.remoteUrl
    }

    var statusLabel: String {
        switch status?.lowercased() {
        case "continuing": return String(localized: "连载中", bundle: .module, comment: "Continuing")
        case "ended": return String(localized: "已完结", bundle: .module, comment: "Ended")
        case "upcoming": return String(localized: "即将播出", bundle: .module, comment: "Upcoming")
        case "deleted": return String(localized: "已删除", bundle: .module, comment: "Deleted")
        default: return status ?? ""
        }
    }

    enum CodingKeys: String, CodingKey {
        case libraryId = "id"
        case title, year, tvdbId, tmdbId, imdbId, overview, remotePoster, images
        case genres, status, network, runtime, monitored, qualityProfileId
        case rootFolderPath, seasons, ratings, firstAired, ended
    }

    static func == (lhs: SonarrSeries, rhs: SonarrSeries) -> Bool {
        lhs.tvdbId == rhs.tvdbId && lhs.libraryId == rhs.libraryId
            && lhs.title == rhs.title && lhs.year == rhs.year
            && lhs.monitored == rhs.monitored && lhs.posterURL == rhs.posterURL
    }
}

struct SonarrRatings: Codable {
    let value: Double?
    let votes: Int?
}

struct SonarrSeason: Codable, Identifiable, Equatable {
    let seasonNumber: Int
    let monitored: Bool?
    let statistics: SonarrSeasonStatistics?

    var id: Int { seasonNumber }

    var episodeFileCount: Int { statistics?.episodeFileCount ?? 0 }
    var episodeCount: Int { statistics?.episodeCount ?? 0 }
}

struct SonarrSeasonStatistics: Codable, Equatable {
    let episodeFileCount: Int?
    let episodeCount: Int?
    let totalEpisodeCount: Int?
    let sizeOnDisk: Int64?
}

struct SonarrEpisode: Codable, Identifiable, Equatable {
    let id: Int
    let seriesId: Int?
    let seasonNumber: Int
    let episodeNumber: Int
    let title: String?
    let airDateUtc: String?
    let hasFile: Bool?
    let monitored: Bool?
    let overview: String?

    var displayTitle: String {
        let name = title?.isEmpty == false ? title! : String(localized: "未命名集", bundle: .module, comment: "Untitled episode")
        return String(format: "S%02dE%02d · %@", seasonNumber, episodeNumber, name)
    }

    var airDate: Date? {
        guard let airDateUtc else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: airDateUtc) ?? ISO8601DateFormatter().date(from: airDateUtc)
    }

    /// 按季分组（季号升序，集号升序）
    static func groupedBySeason(_ episodes: [SonarrEpisode]) -> [(season: Int, episodes: [SonarrEpisode])] {
        Dictionary(grouping: episodes, by: \.seasonNumber)
            .sorted { $0.key < $1.key }
            .map { (season: $0.key, episodes: $0.value.sorted { $0.episodeNumber < $1.episodeNumber }) }
    }
}

/// 添加剧集时的监控范围（Sonarr addOptions.monitor）
enum SonarrMonitorMode: String, CaseIterable, Identifiable {
    case all
    case future
    case missing
    case none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return String(localized: "全部季集", bundle: .module, comment: "Monitor all")
        case .future: return String(localized: "仅未来集", bundle: .module, comment: "Monitor future")
        case .missing: return String(localized: "缺失集", bundle: .module, comment: "Monitor missing")
        case .none: return String(localized: "不监控", bundle: .module, comment: "Monitor none")
        }
    }
}

struct SonarrQueuePage: Decodable {
    let records: [SonarrQueueRecord]
    let totalRecords: Int?
}

struct SonarrQueueRecord: Decodable, Identifiable {
    let id: Int
    let seriesId: Int?
    let episodeId: Int?
    let title: String?
    let size: Int64?
    let sizeleft: Int64?
    let timeleft: String?
    let status: String?
    let trackedDownloadState: String?
    let errorMessage: String?
    let series: SonarrQueueSeries?
    let episode: SonarrQueueEpisode?

    var displayTitle: String {
        var parts: [String] = []
        if let seriesTitle = series?.title { parts.append(seriesTitle) }
        if let episode {
            parts.append(String(format: "S%02dE%02d", episode.seasonNumber ?? 0, episode.episodeNumber ?? 0))
        }
        return parts.isEmpty ? (title ?? "") : parts.joined(separator: " · ")
    }

    var progress: Double {
        guard let size, size > 0, let sizeleft else { return 0 }
        return min(1, max(0, 1 - Double(sizeleft) / Double(size)))
    }
}

struct SonarrQueueSeries: Decodable {
    let title: String?
}

struct SonarrQueueEpisode: Decodable {
    let seasonNumber: Int?
    let episodeNumber: Int?
    let title: String?
}
