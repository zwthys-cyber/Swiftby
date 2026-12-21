import Foundation

final class PersistenceService {
    static let shared = PersistenceService()
    private let defaults = UserDefaults.standard

    private init() {}

    // MARK: - Bookmarks
    func loadBookmarks() -> [String] {
        defaults.stringArray(forKey: "search_bookmarks") ?? []
    }

    func saveBookmarks(_ bookmarks: [String]) {
        defaults.set(bookmarks, forKey: "search_bookmarks")
    }

    func toggleBookmark(_ code: String) -> Bool {
        var bookmarks = loadBookmarks()
        if bookmarks.contains(code) {
            bookmarks.removeAll { $0 == code }
            saveBookmarks(bookmarks)
            return false
        } else {
            bookmarks.append(code)
            saveBookmarks(bookmarks)
            return true
        }
    }

    func isBookmarked(_ code: String) -> Bool {
        loadBookmarks().contains(code)
    }

    // MARK: - Update Cache
    var lastUpdateCheckTime: Date? {
        get { defaults.object(forKey: "last_update_check") as? Date }
        set { defaults.set(newValue, forKey: "last_update_check") }
    }

    var cachedUpdateTag: String? {
        get { defaults.string(forKey: "cached_update_tag") }
        set { defaults.set(newValue, forKey: "cached_update_tag") }
    }

    // MARK: - App Lock
    var appLockEnabled: Bool {
        get { defaults.bool(forKey: "app_lock_face_id") }
        set { defaults.set(newValue, forKey: "app_lock_face_id") }
    }

    /// 切后台后多久锁定 Orbix（秒）；未设置时默认 1 分钟
    var appLockGraceSeconds: Int {
        get { defaults.object(forKey: "app_lock_grace_seconds") as? Int ?? AppLockGrace.oneMinute.rawValue }
        set { defaults.set(newValue, forKey: "app_lock_grace_seconds") }
    }

    // MARK: - Radarr
    var radarrName: String {
        get { defaults.string(forKey: "radarr_name") ?? "Radarr" }
        set { defaults.set(newValue, forKey: "radarr_name") }
    }

    var radarrURL: String {
        get { defaults.string(forKey: "radarr_url") ?? "" }
        set { defaults.set(newValue, forKey: "radarr_url") }
    }

    var radarrHost: String {
        get { defaults.string(forKey: "radarr_host") ?? "" }
        set { defaults.set(newValue, forKey: "radarr_host") }
    }

    var radarrPort: Int {
        get { defaults.object(forKey: "radarr_port") as? Int ?? 7878 }
        set { defaults.set(newValue, forKey: "radarr_port") }
    }

    var radarrHttps: Bool {
        get { defaults.bool(forKey: "radarr_https") }
        set { defaults.set(newValue, forKey: "radarr_https") }
    }

    /// 备用地址（可选，如外网域名）；主地址连不上时自动切换
    var radarrBackupURL: String {
        get { defaults.string(forKey: "radarr_backup_url") ?? "" }
        set { defaults.set(newValue, forKey: "radarr_backup_url") }
    }

}
