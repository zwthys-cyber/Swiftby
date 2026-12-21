import SwiftUI

/// Swiftfin keeps ownership of the authenticated session and its credentials.
public struct LibraryBridge {
    public let lookup: @MainActor (Int, Int, String) async throws -> String?
    /// 剧集匹配：(tvdbID, tmdbID, year, title) -> Jellyfin 条目 ID；旧调用方不传则剧集不显示匹配区
    public let lookupSeries: (@MainActor (Int, Int, Int, String) async throws -> String?)?
    public let open: @MainActor (String) -> Void

    public init(lookup: @escaping @MainActor (Int, Int, String) async throws -> String?,
                lookupSeries: (@MainActor (Int, Int, Int, String) async throws -> String?)? = nil,
                open: @escaping @MainActor (String) -> Void) {
        self.lookup = lookup
        self.lookupSeries = lookupSeries
        self.open = open
    }

    public static func matches(tmdbID: Int, providers: [String: String]?) -> Bool {
        guard tmdbID > 0, let providers else { return false }
        return providers.contains { key, value in key.lowercased() == "tmdb" && Int(value) == tmdbID }
    }

    public static func matchesSeries(tvdbID: Int, tmdbID: Int, providers: [String: String]?) -> Bool {
        guard let providers else { return false }
        return providers.contains { key, value in
            let lower = key.lowercased()
            return (lower == "tvdb" && tvdbID > 0 && Int(value) == tvdbID)
                || (lower == "tmdb" && tmdbID > 0 && Int(value) == tmdbID)
        }
    }
}

private struct BridgeKey: EnvironmentKey {
    static let defaultValue: LibraryBridge? = nil
}

extension EnvironmentValues {
    var swiftfinLibrary: LibraryBridge? {
        get { self[BridgeKey.self] }
        set { self[BridgeKey.self] = newValue }
    }
}

public struct OrbixAccess<Content: View>: View {
    @StateObject private var lock = AppLockService.shared
    @Environment(\.scenePhase) private var scenePhase
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        // 应用锁只作用于 Orbix 的发现/下载页（见 OrbixPanel），
        // 这里仅注入服务，Jellyfin 首页与播放不被锁定。
        content.environmentObject(lock)
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    OrbixBackgroundTasks.scheduleRefresh()
                case .active:
                    // 前台打开时顺手检查一次新完成项并通知
                    Task { await CompletionChecker.checkAndNotify() }
                default:
                    break
                }
            }
    }
}

public struct OrbixPanel: View {
    private let discovery: Bool
    private let library: LibraryBridge

    public init(discovery: Bool, library: LibraryBridge) {
        self.discovery = discovery
        self.library = library
    }

    public var body: some View {
        AppLockGate {
            Group {
                if discovery { MovieDiscoveryView() } else { ContentView() }
            }
        }
        .environment(\.swiftfinLibrary, library)
    }
}

struct LibraryMatchSection: View {
    let movie: RadarrMovie
    @Environment(\.swiftfinLibrary) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var state = Match.loading
    @State private var attempt = 0

    private enum Match {
        case loading, missing, failed, found(String)
    }

    var body: some View {
        if let library {
            Section("Jellyfin") {
                switch state {
                case .loading:
                    HStack { ProgressView(); Text(String(localized: "正在核对片库…", bundle: .module, comment: "Checking library")) }
                case .found(let id):
                    Button {
                        dismiss()
                        library.open(id)
                    } label: { Label(String(localized: "已入库 · 前往播放", bundle: .module, comment: "In library, play"), systemImage: "play.circle.fill") }
                case .missing, .failed:
                    if case .failed = state {
                        Text(String(localized: "片库查询失败，请检查 Jellyfin 连接。", bundle: .module, comment: "Library check failed"))
                    } else {
                        Text(String(localized: "尚未匹配到影片，入库后可重新检查。", bundle: .module, comment: "Movie not matched yet"))
                    }
                    Button(String(localized: "重新检查", bundle: .module, comment: "Check again")) { attempt += 1 }
                }
            }
            .task(id: attempt) {
                state = .loading
                do {
                    let id = try await library.lookup(movie.tmdbId, movie.year, movie.title)
                    try Task.checkCancellation()
                    state = id.map(Match.found) ?? .missing
                } catch { if !Task.isCancelled { state = .failed } }
            }
        }
    }
}


struct SeriesLibraryMatchSection: View {
    let series: SonarrSeries
    @Environment(\.swiftfinLibrary) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var state = Match.loading
    @State private var attempt = 0

    private enum Match {
        case loading, missing, failed, found(String)
    }

    var body: some View {
        if let library, let lookupSeries = library.lookupSeries {
            Section("Jellyfin") {
                switch state {
                case .loading:
                    HStack { ProgressView(); Text(String(localized: "正在核对片库…", bundle: .module, comment: "Checking library")) }
                case .found(let id):
                    Button {
                        dismiss()
                        library.open(id)
                    } label: { Label(String(localized: "已入库 · 前往播放", bundle: .module, comment: "In library, play"), systemImage: "play.circle.fill") }
                case .missing, .failed:
                    if case .failed = state {
                        Text(String(localized: "片库查询失败，请检查 Jellyfin 连接。", bundle: .module, comment: "Library check failed"))
                    } else {
                        Text(String(localized: "尚未匹配到剧集，入库后可重新检查。", bundle: .module, comment: "Series not matched yet"))
                    }
                    Button(String(localized: "重新检查", bundle: .module, comment: "Check again")) { attempt += 1 }
                }
            }
            .task(id: attempt) {
                state = .loading
                do {
                    let id = try await lookupSeries(series.tvdbId, series.tmdbId ?? 0,
                                                    series.year ?? 0, series.title)
                    try Task.checkCancellation()
                    state = id.map(Match.found) ?? .missing
                } catch { if !Task.isCancelled { state = .failed } }
            }
        }
    }
}
