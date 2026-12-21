import Foundation
#if os(iOS)
import BackgroundTasks
import UserNotifications
#endif

/// 下载完成通知的纯逻辑：记录已见过的完成项，只对新增完成发通知。
/// 首次启用时只建立基线（不把历史完成全部弹出来）。
struct CompletionTracker: Codable, Equatable {
    private(set) var seenIDs: Set<String> = []
    private(set) var isSeeded = false

    /// 返回本次新完成的条目；同时把当前全部完成项记入已见。
    /// 已见集合只保留当前仍存在的 ID，避免无限增长（种子删了再下同 hash 会再通知，符合预期）。
    mutating func diff(current: [(id: String, name: String)]) -> [(id: String, name: String)] {
        let currentIDs = Set(current.map(\.id))
        defer {
            seenIDs = currentIDs
            isSeeded = true
        }
        guard isSeeded else { return [] }
        return current.filter { !seenIDs.contains($0.id) }
    }

    /// IDs that completed since the previous snapshot. A nil previous
    /// snapshot is the first load and only seeds the baseline.
    static func newlyCompleted(previous: Set<String>?, current: Set<String>) -> Set<String> {
        guard let previous else { return [] }
        return current.subtracting(previous)
    }
}

enum CompletionNotificationStore {
    private static let torrentKey = "orbix_completion_seen_torrents"
    private static let radarrKey = "orbix_completion_seen_radarr_history"
    static let enabledKey = "orbix_completion_notifications_enabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static func loadTorrentTracker() -> CompletionTracker { load(torrentKey) }
    static func saveTorrentTracker(_ tracker: CompletionTracker) { save(tracker, torrentKey) }
    static func loadRadarrTracker() -> CompletionTracker { load(radarrKey) }
    static func saveRadarrTracker(_ tracker: CompletionTracker) { save(tracker, radarrKey) }

    private static func load(_ key: String) -> CompletionTracker {
        guard let data = UserDefaults.standard.data(forKey: key),
              let tracker = try? JSONDecoder().decode(CompletionTracker.self, from: data)
        else { return CompletionTracker() }
        return tracker
    }

    private static func save(_ tracker: CompletionTracker, _ key: String) {
        if let data = try? JSONEncoder().encode(tracker) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// 通知文案：单个显示名称，多个汇总。
    static func notificationBody(names: [String]) -> String? {
        guard let first = names.first else { return nil }
        if names.count == 1 { return first }
        return String(format: String(localized: "%@ 等 %d 个下载已完成", bundle: .module, comment: "Multiple downloads completed"),
                      first, names.count)
    }
}

#if os(iOS)
/// 下载完成本地通知：后台通过 BGAppRefreshTask 周期检查 qBittorrent 已完成种子
/// 与 Radarr 入库历史，前台打开 App 时也会检查。
///
/// iOS 限制（无法绕过）：后台刷新由系统按使用习惯调度，间隔不保证（通常数十分钟到数小时），
/// 用户在系统设置关闭「后台 App 刷新」或强杀 App 后不会运行；因此通知可能延迟，
/// 实时推送需要服务端 webhook + APNs，留待远期。
public enum OrbixBackgroundTasks {
    public static let refreshIdentifier = "com.swiftby.orbix.completion-refresh"

    /// 必须在 App 启动完成前调用（SwiftfinApp.init）。
    public static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refreshTask)
        }
    }

    public static func scheduleRefresh() {
        guard CompletionNotificationStore.isEnabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: refreshIdentifier)
        // 最早 15 分钟后；实际时机由系统决定
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        scheduleRefresh()
        let work = Task {
            let ok = await CompletionChecker.checkAndNotify()
            task.setTaskCompleted(success: ok)
        }
        task.expirationHandler = { work.cancel() }
    }
}

enum CompletionChecker {
    /// 检查并通知新完成项。返回是否至少成功检查了一个来源。
    @discardableResult
    static func checkAndNotify() async -> Bool {
        guard CompletionNotificationStore.isEnabled else { return false }
        var checkedAny = false
        var newNames: [String] = []

        if let names = await checkTorrents() {
            checkedAny = true
            newNames += names
        }
        if let names = await checkRadarrImports() {
            checkedAny = true
            newNames += names
        }

        if !newNames.isEmpty {
            // Let the host app trigger a Jellyfin library scan so the new
            // movie reaches the home screen even if Radarr's own media
            // server notification is misconfigured.
            NotificationCenter.default.post(
                name: Notification.Name("orbix.downloadCompleted"),
                object: nil
            )
        }

        if let body = CompletionNotificationStore.notificationBody(names: newNames) {
            await postNotification(body: body)
        }
        return checkedAny
    }

    private static func checkTorrents() async -> [String]? {
        let api = QBitApi.shared
        if await api.activeServer == nil {
            guard let config = await api.loadSavedConfig() else { return nil }
            await api.setActiveServer(config)
        }
        let result = await api.connect()
        guard result.isSuccess else { return nil }
        guard let torrents = try? await api.getTorrents() else { return nil }
        let completed = torrents
            .filter { $0.progress >= 1.0 }
            .map { (id: $0.hash.lowercased(), name: $0.name) }
        var tracker = CompletionNotificationStore.loadTorrentTracker()
        let fresh = tracker.diff(current: completed)
        CompletionNotificationStore.saveTorrentTracker(tracker)
        return fresh.map(\.name)
    }

    private static func checkRadarrImports() async -> [String]? {
        guard RadarrConfig.load().isConfigured,
              let history = try? await RadarrApi.shared.history(pageSize: 50)
        else { return nil }
        let imported = history.records
            .filter { $0.eventType == "downloadFolderImported" }
            .map { (id: String($0.id), name: $0.displayTitle) }
        var tracker = CompletionNotificationStore.loadRadarrTracker()
        let fresh = tracker.diff(current: imported)
        CompletionNotificationStore.saveRadarrTracker(tracker)
        return fresh.map(\.name)
    }

    private static func postNotification(body: String) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "下载完成", bundle: .module, comment: "Download completed")
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content, trigger: nil)
        try? await center.add(request)
    }

    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        return granted
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}
#endif
