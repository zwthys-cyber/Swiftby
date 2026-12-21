import Foundation

/// Prowlarr 搜索分类（Newznab 标准分类号）
enum ProwlarrSearchCategory: String, CaseIterable, Identifiable {
    case all
    case movies
    case tv

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return String(localized: "全部", bundle: .module, comment: "All categories")
        case .movies: return String(localized: "电影", bundle: .module, comment: "Movies")
        case .tv: return String(localized: "剧集", bundle: .module, comment: "TV shows")
        }
    }

    /// 传给 /api/v1/search 的 categories 参数（可重复）
    var categoryIDs: [Int] {
        switch self {
        case .all: return [2000, 5000]
        case .movies: return [2000]
        case .tv: return [5000]
        }
    }
}

/// Prowlarr /api/v1/search 返回的一条资源（字段按 Prowlarr ReleaseResource）
struct ProwlarrRelease: Codable, Identifiable, Equatable {
    let guid: String
    let title: String
    let size: Int64?
    let seeders: Int?
    let leechers: Int?
    let indexer: String?
    let indexerId: Int?
    let publishDate: String?
    let downloadUrl: String?
    let magnetUrl: String?
    let infoHash: String?
    let infoUrl: String?
    /// "torrent" / "usenet"
    let protocolName: String?

    var id: String { "\(indexerId ?? 0)|\(guid)" }

    var isTorrent: Bool { (protocolName ?? "torrent") == "torrent" }

    /// 交给 qBittorrent 的链接：优先磁力，其次 Prowlarr 代理的种子下载地址，
    /// 都没有时用 infoHash 拼磁力链接。
    var downloadLink: String? {
        if let magnetUrl, !magnetUrl.isEmpty { return magnetUrl }
        if let downloadUrl, !downloadUrl.isEmpty { return downloadUrl }
        if let infoHash, !infoHash.isEmpty {
            return "magnet:?xt=urn:btih:\(infoHash)"
        }
        return nil
    }

    var publishDateValue: Date? {
        guard let publishDate else { return nil }
        return Self.isoFormatter.date(from: publishDate)
            ?? Self.isoFormatterNoFraction.date(from: publishDate)
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatterNoFraction = ISO8601DateFormatter()

    enum CodingKeys: String, CodingKey {
        case guid, title, size, seeders, leechers, indexer, indexerId
        case publishDate, downloadUrl, magnetUrl, infoHash, infoUrl
        case protocolName = "protocol"
    }

    /// 排序：做种数降序，其次发布时间降序；按 infoHash/guid 去重（同一资源多索引器保留做种最多的一条）
    static func sortedAndDeduped(_ releases: [ProwlarrRelease]) -> [ProwlarrRelease] {
        let sorted = releases
            .filter { $0.isTorrent && $0.downloadLink != nil }
            .sorted {
                let lhsSeeders = $0.seeders ?? 0
                let rhsSeeders = $1.seeders ?? 0
                if lhsSeeders != rhsSeeders { return lhsSeeders > rhsSeeders }
                return ($0.publishDateValue ?? .distantPast) > ($1.publishDateValue ?? .distantPast)
            }
        var seen = Set<String>()
        return sorted.filter { release in
            let key = (release.infoHash?.lowercased()).flatMap { $0.isEmpty ? nil : $0 } ?? release.id
            return seen.insert(key).inserted
        }
    }
}
