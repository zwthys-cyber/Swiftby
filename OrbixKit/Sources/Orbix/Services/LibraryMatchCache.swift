import Foundation

/// TMDB ID -> Jellyfin 条目 ID 的本地缓存，命中时免去按年份分页扫库。
/// 按服务器+用户隔离（条目 ID 只在所属服务器内有效），正结果缓存 30 天；
/// 调用方命中后仍应向服务器核对条目存在且 TMDB ID 一致，核对失败即失效重扫。
public struct LibraryMatchCache: Codable, Equatable {
    public struct Entry: Codable, Equatable {
        public var jellyfinID: String
        public var storedAt: Date

        public init(jellyfinID: String, storedAt: Date) {
            self.jellyfinID = jellyfinID
            self.storedAt = storedAt
        }
    }

    public static let timeToLive: TimeInterval = 30 * 24 * 3600
    private static let maxEntries = 500

    public private(set) var entries: [String: Entry]

    public init(entries: [String: Entry] = [:]) {
        self.entries = entries
    }

    public static func key(scope: String, tmdbID: Int) -> String {
        "\(scope)|\(tmdbID)"
    }

    public func lookup(scope: String, tmdbID: Int, now: Date = Date()) -> String? {
        guard tmdbID > 0,
              let entry = entries[Self.key(scope: scope, tmdbID: tmdbID)],
              now.timeIntervalSince(entry.storedAt) < Self.timeToLive,
              !entry.jellyfinID.isEmpty
        else { return nil }
        return entry.jellyfinID
    }

    public mutating func store(scope: String, tmdbID: Int, jellyfinID: String, now: Date = Date()) {
        guard tmdbID > 0, !jellyfinID.isEmpty else { return }
        entries[Self.key(scope: scope, tmdbID: tmdbID)] = Entry(jellyfinID: jellyfinID, storedAt: now)
        if entries.count > Self.maxEntries {
            let sorted = entries.sorted { $0.value.storedAt < $1.value.storedAt }
            for (key, _) in sorted.prefix(entries.count - Self.maxEntries) {
                entries.removeValue(forKey: key)
            }
        }
    }

    public mutating func invalidate(scope: String, tmdbID: Int) {
        entries.removeValue(forKey: Self.key(scope: scope, tmdbID: tmdbID))
    }

    // MARK: - 通用 key（剧集按 TVDB ID 缓存，与电影 TMDB key 隔离）

    public static func seriesKey(scope: String, tvdbID: Int) -> String {
        "\(scope)|series-tvdb-\(tvdbID)"
    }

    public func lookupSeries(scope: String, tvdbID: Int, now: Date = Date()) -> String? {
        guard tvdbID > 0,
              let entry = entries[Self.seriesKey(scope: scope, tvdbID: tvdbID)],
              now.timeIntervalSince(entry.storedAt) < Self.timeToLive,
              !entry.jellyfinID.isEmpty
        else { return nil }
        return entry.jellyfinID
    }

    public mutating func storeSeries(scope: String, tvdbID: Int, jellyfinID: String, now: Date = Date()) {
        guard tvdbID > 0, !jellyfinID.isEmpty else { return }
        entries[Self.seriesKey(scope: scope, tvdbID: tvdbID)] = Entry(jellyfinID: jellyfinID, storedAt: now)
    }

    public mutating func invalidateSeries(scope: String, tvdbID: Int) {
        entries.removeValue(forKey: Self.seriesKey(scope: scope, tvdbID: tvdbID))
    }
}

/// UserDefaults 持久化；读写都在主线程的片库桥里发生，量小无需队列。
public enum LibraryMatchCacheStore {
    private static let defaultsKey = "orbix_library_match_cache"

    public static func load(defaults: UserDefaults = .standard) -> LibraryMatchCache {
        guard let data = defaults.data(forKey: defaultsKey),
              let cache = try? JSONDecoder().decode(LibraryMatchCache.self, from: data)
        else { return LibraryMatchCache() }
        return cache
    }

    public static func save(_ cache: LibraryMatchCache, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(cache) else { return }
        defaults.set(data, forKey: defaultsKey)
    }
}
