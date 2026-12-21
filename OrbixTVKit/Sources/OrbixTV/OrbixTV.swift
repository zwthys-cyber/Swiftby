import Foundation
import Security
import SwiftUI

/// tvOS Orbix（只读 + 点片）：
/// 现有 Orbix target 大量使用 iOS 专属 API（UIKit/粘贴板/键盘类型等），
/// 给全部文件加平台守卫风险大且 CI 无 tvOS 构建验证，因此电视端做独立的
/// OrbixTV target：发现（Radarr 热门 + Sonarr 搜索添加）、下载（Radarr/Sonarr 队列）、
/// 设置（实例地址 + API Key）。代码只用跨平台 SwiftUI/Foundation，
/// iOS 上同样可编译；接入 tvOS App target 的 tab 需在 Xcode 中把 OrbixTV
/// 产品加到 tvOS target 并在 tvOS MainTabView 增加 tab（见交付说明）。

public struct OrbixTVPanel: View {
    public init() {}

    public var body: some View {
        TabView {
            OrbixTVDiscoverView()
                .tabItem { Label("发现", systemImage: "sparkles") }
            OrbixTVDownloadsView()
                .tabItem { Label("下载", systemImage: "arrow.down.circle") }
            OrbixTVSettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
    }
}

// MARK: - 配置（tvOS 独立设备，配置不与 iPhone 同步）

enum OrbixTVService: String, CaseIterable {
    case radarr, sonarr

    var displayName: String { self == .radarr ? "Radarr" : "Sonarr" }
    var defaultPort: Int { self == .radarr ? 7878 : 8989 }
    var apiPath: String { "api/v3" }
}

struct OrbixTVConfig: Equatable {
    var url: String = ""
    var apiKey: String = ""

    var baseURL: String {
        var text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        if !text.contains("://") { text = "http://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        if text.hasSuffix("/api/v3") { text.removeLast("/api/v3".count) }
        return text
    }

    func resolvedBaseURL(service: OrbixTVService) -> String {
        let base = baseURL
        guard !base.isEmpty, var comps = URLComponents(string: base),
              comps.port == nil, comps.scheme == "http",
              let host = comps.host, host.split(separator: ".").count == 4
        else { return base }
        comps.port = service.defaultPort
        return comps.url?.absoluteString ?? base
    }

    var isConfigured: Bool {
        !baseURL.isEmpty && !apiKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    static func load(_ service: OrbixTVService) -> OrbixTVConfig {
        OrbixTVConfig(
            url: UserDefaults.standard.string(forKey: "orbix_tv_\(service.rawValue)_url") ?? "",
            apiKey: OrbixTVKeychain.load(service) ?? ""
        )
    }

    func save(_ service: OrbixTVService) {
        UserDefaults.standard.set(url, forKey: "orbix_tv_\(service.rawValue)_url")
        OrbixTVKeychain.save(apiKey, service: service)
    }
}

enum OrbixTVAPI {
    static func get(_ service: OrbixTVService, _ path: String,
                    query: [URLQueryItem] = []) async throws -> Data {
        let config = OrbixTVConfig.load(service)
        guard config.isConfigured else { throw URLError(.userAuthenticationRequired) }
        var comps = URLComponents(string: "\(config.resolvedBaseURL(service: service))/\(service.apiPath)/\(path)")
        if !query.isEmpty { comps?.queryItems = query }
        guard let url = comps?.url else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 60
        req.setValue(config.apiKey, forHTTPHeaderField: "X-Api-Key")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    static func post(_ service: OrbixTVService, _ path: String, payload: [String: Any]) async throws -> Data {
        let config = OrbixTVConfig.load(service)
        guard config.isConfigured,
              let url = URL(string: "\(config.resolvedBaseURL(service: service))/\(service.apiPath)/\(path)")
        else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue(config.apiKey, forHTTPHeaderField: "X-Api-Key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

// MARK: - 模型（只读子集）

struct OrbixTVMovie: Decodable, Identifiable {
    let title: String
    let year: Int?
    let tmdbId: Int
    let remotePoster: String?
    let hasFile: Bool?
    var id: Int { tmdbId }
}

struct OrbixTVSeries: Decodable, Identifiable {
    let idValue: Int?
    let title: String
    let year: Int?
    let tvdbId: Int
    let remotePoster: String?
    var id: Int { tvdbId }
    var isInLibrary: Bool { (idValue ?? 0) > 0 }
    enum CodingKeys: String, CodingKey {
        case idValue = "id"
        case title, year, tvdbId, remotePoster
    }
}

struct OrbixTVQueuePage: Decodable {
    let records: [OrbixTVQueueRecord]
}

struct OrbixTVQueueRecord: Decodable, Identifiable {
    let id: Int
    let title: String?
    let size: Int64?
    let sizeleft: Int64?
    let timeleft: String?
    let status: String?

    var progress: Double {
        guard let size, size > 0, let sizeleft else { return 0 }
        return min(1, max(0, 1 - Double(sizeleft) / Double(size)))
    }
}

// MARK: - 发现

struct OrbixTVDiscoverView: View {
    @State private var movies: [OrbixTVMovie] = []
    @State private var seriesQuery = ""
    @State private var seriesResults: [OrbixTVSeries] = []
    @State private var message: String?
    @State private var isLoading = false

    private var radarrConfigured: Bool { OrbixTVConfig.load(.radarr).isConfigured }
    private var sonarrConfigured: Bool { OrbixTVConfig.load(.sonarr).isConfigured }

    var body: some View {
        NavigationStack {
            List {
                if !radarrConfigured && !sonarrConfigured {
                    Section {
                        Text("请先在「设置」页填写 Radarr / Sonarr 地址和 API Key。电视与手机的配置不互相同步。")
                            .foregroundStyle(.secondary)
                    }
                }
                if radarrConfigured {
                    Section("热门电影（Radarr）") {
                        if isLoading && movies.isEmpty {
                            HStack(spacing: 12) {
                                ProgressView()
                                Text("正在加载…").foregroundStyle(.secondary)
                            }
                        }
                        ForEach(movies) { movie in
                            HStack(spacing: 16) {
                                poster(movie.remotePoster)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(movie.title).font(.headline).lineLimit(2)
                                    Text(movie.year.map { String($0) } ?? "")
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if movie.hasFile == true {
                                    Text("已入库").foregroundStyle(.green)
                                }
                            }
                        }
                    }
                }
                if sonarrConfigured {
                    Section("剧集点片（Sonarr）") {
                        HStack(spacing: 12) {
                            TextField("剧集名称", text: $seriesQuery)
                            Button("搜索") { Task { await searchSeries() } }
                        }
                        ForEach(seriesResults) { series in
                            HStack(spacing: 16) {
                                poster(series.remotePoster)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(series.title).font(.headline).lineLimit(2)
                                    Text(series.year.map { String($0) } ?? "")
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if series.isInLibrary {
                                    Text("已在 Sonarr").foregroundStyle(.green)
                                } else {
                                    Button("添加监控") { Task { await addSeries(series) } }
                                }
                            }
                        }
                    }
                }
                if let message {
                    Section { Text(message).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("发现")
        }
        .task { await loadMovies() }
    }

    private func poster(_ urlString: String?) -> some View {
        AsyncImage(url: urlString.flatMap { URL(string: $0) }) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Color.secondary.opacity(0.2)
        }
        .frame(width: 60, height: 90)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func loadMovies() async {
        guard radarrConfigured else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let data = try await OrbixTVAPI.get(.radarr, "importlist/movie", query: [
                URLQueryItem(name: "includeRecommendations", value: "false"),
                URLQueryItem(name: "includeTrending", value: "true"),
                URLQueryItem(name: "includePopular", value: "true")
            ])
            movies = Array(try JSONDecoder().decode([OrbixTVMovie].self, from: data).prefix(60))
        } catch {
            message = "Radarr 加载失败：\(error.localizedDescription)"
        }
    }

    private func searchSeries() async {
        let term = seriesQuery.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { return }
        do {
            let data = try await OrbixTVAPI.get(.sonarr, "series/lookup",
                                                query: [URLQueryItem(name: "term", value: term)])
            seriesResults = try JSONDecoder().decode([OrbixTVSeries].self, from: data)
            message = seriesResults.isEmpty ? "未找到剧集" : nil
        } catch {
            message = "Sonarr 搜索失败：\(error.localizedDescription)"
        }
    }

    /// 点片：用 Sonarr 第一个质量配置与根目录添加并监控全部季（不自动下载）。
    private func addSeries(_ series: OrbixTVSeries) async {
        do {
            struct Profile: Decodable { let id: Int }
            struct Folder: Decodable { let path: String }
            let profiles = try JSONDecoder().decode(
                [Profile].self, from: try await OrbixTVAPI.get(.sonarr, "qualityprofile"))
            let folders = try JSONDecoder().decode(
                [Folder].self, from: try await OrbixTVAPI.get(.sonarr, "rootfolder"))
            guard let profile = profiles.first, let folder = folders.first else {
                message = "Sonarr 未配置质量配置或根目录"
                return
            }
            _ = try await OrbixTVAPI.post(.sonarr, "series", payload: [
                "title": series.title,
                "tvdbId": series.tvdbId,
                "qualityProfileId": profile.id,
                "rootFolderPath": folder.path,
                "monitored": true,
                "seasonFolder": true,
                "addOptions": ["monitor": "all", "searchForMissingEpisodes": false]
            ])
            message = "已添加监控：\(series.title)"
            await searchSeries()
        } catch {
            message = "添加失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 下载（只读队列）

struct OrbixTVDownloadsView: View {
    @State private var radarrQueue: [OrbixTVQueueRecord] = []
    @State private var sonarrQueue: [OrbixTVQueueRecord] = []
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                queueSection(title: "Radarr 队列", records: radarrQueue,
                             configured: OrbixTVConfig.load(.radarr).isConfigured)
                queueSection(title: "Sonarr 队列", records: sonarrQueue,
                             configured: OrbixTVConfig.load(.sonarr).isConfigured)
                if let message {
                    Section { Text(message).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("下载")
        }
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }

    @ViewBuilder
    private func queueSection(title: String, records: [OrbixTVQueueRecord], configured: Bool) -> some View {
        Section(title) {
            if !configured {
                Text("未配置").foregroundStyle(.secondary)
            } else if records.isEmpty {
                Text("队列为空").foregroundStyle(.secondary)
            } else {
                ForEach(records) { record in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(record.title ?? "").font(.headline).lineLimit(2)
                        ProgressView(value: record.progress)
                        HStack(spacing: 16) {
                            Text("\(Int(record.progress * 100))%")
                            if let status = record.status { Text(status) }
                            if let timeleft = record.timeleft { Text("剩余 \(timeleft)") }
                        }
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func load() async {
        if OrbixTVConfig.load(.radarr).isConfigured {
            if let data = try? await OrbixTVAPI.get(.radarr, "queue", query: [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "pageSize", value: "100")
            ]), let page = try? JSONDecoder().decode(OrbixTVQueuePage.self, from: data) {
                radarrQueue = page.records
            }
        }
        if OrbixTVConfig.load(.sonarr).isConfigured {
            if let data = try? await OrbixTVAPI.get(.sonarr, "queue", query: [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "pageSize", value: "100")
            ]), let page = try? JSONDecoder().decode(OrbixTVQueuePage.self, from: data) {
                sonarrQueue = page.records
            }
        }
    }
}

// MARK: - 设置

struct OrbixTVSettingsView: View {
    @State private var radarr = OrbixTVConfig.load(.radarr)
    @State private var sonarr = OrbixTVConfig.load(.sonarr)
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                serviceSection(.radarr, config: $radarr)
                serviceSection(.sonarr, config: $sonarr)
                if let message {
                    Section { Text(message).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("设置")
        }
    }

    private func serviceSection(_ service: OrbixTVService,
                                config: Binding<OrbixTVConfig>) -> some View {
        Section(service.displayName) {
            TextField("地址，如 http://192.168.1.10:\(service.defaultPort)", text: config.url)
            SecureField("API Key", text: config.apiKey)
            Button("保存并测试连接") {
                config.wrappedValue.save(service)
                Task { await test(service) }
            }
        }
    }

    private func test(_ service: OrbixTVService) async {
        do {
            struct Status: Decodable { let version: String? }
            let data = try await OrbixTVAPI.get(service, "system/status")
            let status = try JSONDecoder().decode(Status.self, from: data)
            message = "\(service.displayName) 已连接，版本 \(status.version ?? "?")"
        } catch {
            message = "\(service.displayName) 连接失败：\(error.localizedDescription)"
        }
    }
}


/// API Key 存 Keychain，不落 UserDefaults。
enum OrbixTVKeychain {
    private static let serviceName = "com.swiftby.orbix.tv"

    static func save(_ value: String, service: OrbixTVService) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: service.rawValue
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(_ service: OrbixTVService) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: service.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
