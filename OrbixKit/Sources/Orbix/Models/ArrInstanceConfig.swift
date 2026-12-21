import Foundation

/// Prowlarr / Sonarr 共用的实例配置（与 Radarr v2 设置同一模式）：
/// 完整 URL + 可选备用地址 + API Key（Keychain）。Radarr 有历史字段迁移，
/// 保持独立的 RadarrConfig 不动，新服务走这里。
enum ArrService: String, Equatable {
    case prowlarr
    case sonarr

    var displayName: String {
        switch self {
        case .prowlarr: return "Prowlarr"
        case .sonarr: return "Sonarr"
        }
    }

    var defaultPort: Int {
        switch self {
        case .prowlarr: return 9696
        case .sonarr: return 8989
        }
    }

    /// Prowlarr 是 v1，Sonarr / Radarr 是 v3
    var apiPath: String {
        switch self {
        case .prowlarr: return "api/v1"
        case .sonarr: return "api/v3"
        }
    }

    var defaultsPrefix: String { rawValue }
    var keychainKey: String { "\(rawValue)_api_key" }
}

struct ArrInstanceConfig: Equatable {
    let service: ArrService
    var name: String
    var url: String
    var backupURL: String
    var apiKey: String

    init(service: ArrService, name: String? = nil, url: String = "",
         backupURL: String = "", apiKey: String = "") {
        self.service = service
        self.name = name ?? service.displayName
        self.url = url
        self.backupURL = backupURL
        self.apiKey = apiKey
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? service.displayName : trimmed
    }

    var baseURL: String {
        RadarrConfig.normalizedURL(url, defaultPort: service.defaultPort) ?? ""
    }

    var backupBaseURL: String {
        RadarrConfig.normalizedURL(backupURL, defaultPort: service.defaultPort) ?? ""
    }

    func candidateBaseURLs(preferred: String?) -> [String] {
        AddressFallback.orderedCandidates(primary: baseURL, backup: backupBaseURL, preferred: preferred)
    }

    var isConfigured: Bool {
        !baseURL.isEmpty && !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func load(_ service: ArrService, defaults: UserDefaults = .standard) -> ArrInstanceConfig {
        ArrInstanceConfig(
            service: service,
            name: defaults.string(forKey: "\(service.defaultsPrefix)_name") ?? service.displayName,
            url: defaults.string(forKey: "\(service.defaultsPrefix)_url") ?? "",
            backupURL: defaults.string(forKey: "\(service.defaultsPrefix)_backup_url") ?? "",
            apiKey: KeychainService.loadString(forKey: service.keychainKey) ?? ""
        )
    }

    func save(defaults: UserDefaults = .standard) {
        defaults.set(displayName, forKey: "\(service.defaultsPrefix)_name")
        defaults.set(baseURL.isEmpty ? url.trimmingCharacters(in: .whitespacesAndNewlines) : baseURL,
                     forKey: "\(service.defaultsPrefix)_url")
        defaults.set(backupBaseURL.isEmpty ? backupURL.trimmingCharacters(in: .whitespacesAndNewlines) : backupBaseURL,
                     forKey: "\(service.defaultsPrefix)_backup_url")
        KeychainService.saveString(apiKey, forKey: service.keychainKey)
    }

    static func clearSaved(_ service: ArrService, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: "\(service.defaultsPrefix)_name")
        defaults.removeObject(forKey: "\(service.defaultsPrefix)_url")
        defaults.removeObject(forKey: "\(service.defaultsPrefix)_backup_url")
        KeychainService.delete(key: service.keychainKey)
    }
}
