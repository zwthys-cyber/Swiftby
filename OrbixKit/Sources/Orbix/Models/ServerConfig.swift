import Foundation

struct ServerConfig: Codable, Identifiable, Equatable {
    var id: String { "\(host):\(port)\(path)\(username)" }

    var name: String
    var host: String
    var port: Int
    var username: String
    var password: String
    var https: Bool
    /// 反向代理子路径，如 /qbittorrent；旧存档没有此字段时解码为 ""
    var path: String = ""
    /// 备用地址完整 URL（可选）；主地址网络不通时自动切换，账号密码共用
    var backupURL: String = ""

    init(name: String, host: String, port: Int, username: String, password: String, https: Bool, path: String = "", backupURL: String = "") {
        self.name = name
        self.host = host
        self.port = port
        self.username = username
        self.password = password
        self.https = https
        self.path = path
        self.backupURL = backupURL
    }

    private enum CodingKeys: String, CodingKey {
        case name, host, port, username, password, https, path, backupURL
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        host = try container.decode(String.self, forKey: .host)
        port = try container.decode(Int.self, forKey: .port)
        username = try container.decode(String.self, forKey: .username)
        password = try container.decode(String.self, forKey: .password)
        https = try container.decode(Bool.self, forKey: .https)
        // 合成的 Decodable 不会用属性默认值，旧存档缺 path 必须显式兜底
        path = try container.decodeIfPresent(String.self, forKey: .path) ?? ""
        backupURL = try container.decodeIfPresent(String.self, forKey: .backupURL) ?? ""
    }

    var url: String {
        guard (1...65535).contains(port) else { return "" }
        let scheme = https ? "https" : "http"
        let raw = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: raw.contains("://") ? raw : "\(scheme)://\(Self.bracketedIPv6Host(raw))") else { return "" }
        guard let parsedHost = components.host, !parsedHost.isEmpty,
              !parsedHost.contains(" "), !parsedHost.contains("://") else { return "" }
        components.scheme = scheme
        components.port = port
        components.path = path.hasPrefix("/") ? path : (path.isEmpty ? "" : "/" + path)
        components.query = nil
        components.fragment = nil
        components.user = nil
        components.password = nil
        return components.url?.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? ""
    }

    /// Bare IPv6 literals (e.g. "::1", "2001:db8::1", optionally with a
    /// /path suffix) need brackets in a URL authority; already-bracketed
    /// hosts and hostnames/IPv4 pass through unchanged. This also covers
    /// backup endpoints, whose host comes back from URLComponents unbracketed.
    static func bracketedIPv6Host(_ raw: String) -> String {
        guard !raw.hasPrefix("[") else { return raw }
        let hostPart = raw.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = hostPart.first, first.contains("::") else { return raw }
        let suffix = hostPart.count > 1 ? "/" + hostPart[1] : ""
        return "[\(first)]\(suffix)"
    }

    /// 备用地址对应的连接配置（同账号）；未填或格式不对时为 nil
    var backupEndpoint: ServerConfig? {
        guard let normalized = RadarrConfig.normalizedURL(backupURL, defaultPort: 8080),
              let components = URLComponents(string: normalized),
              let backupHost = components.host else { return nil }
        return ServerConfig(
            name: name,
            host: backupHost,
            port: components.port ?? (components.scheme == "https" ? 443 : 80),
            username: username,
            password: password,
            https: components.scheme == "https",
            path: components.path,
            backupURL: backupURL
        )
    }

    /// 依次尝试的连接端点：主地址、备用地址（与主地址相同时去重）
    var candidateEndpoints: [ServerConfig] {
        guard let backup = backupEndpoint, backup.url != url else { return [self] }
        return [self, backup]
    }

    // Equatable 为合成实现：name/host/port/username/password/https/path/backupURL
    // 全部参与比较，改密码或切 https 不再被误判为“没变化”。

    /// 稳定身份：同一台服务器的同一账号（忽略名称、密码、https、备用地址）。
    /// upsert/删除/编辑匹配用它，保证改密码是更新原条目而不是新增一条。
    func hasSameIdentity(as other: ServerConfig) -> Bool {
        host == other.host && port == other.port && path == other.path && username == other.username
    }

    /// 按稳定身份插入或替换，返回新列表（纯函数，便于单测）。
    static func upsert(_ server: ServerConfig, into servers: [ServerConfig]) -> [ServerConfig] {
        var result = servers
        if let idx = result.firstIndex(where: { $0.hasSameIdentity(as: server) }) {
            result[idx] = server
        } else {
            result.append(server)
        }
        return result
    }
}

enum ConnectStatus {
    case ok
    case authFailed
    case network
    case unknown

    var isSuccess: Bool { self == .ok }
}

struct ConnectResult {
    let status: ConnectStatus
    let message: String

    var isSuccess: Bool { status == .ok }

    static let ok = ConnectResult(status: .ok, message: String(localized: "连接成功", bundle: .module, comment: "Connection successful"))
    static let authFailed = ConnectResult(status: .authFailed, message: String(localized: "认证失败，请手动填写用户名和密码", bundle: .module, comment: "Authentication failed hint"))
    static let networkError = ConnectResult(status: .network, message: String(localized: "网络连接失败", bundle: .module, comment: "Network connection failed"))

    static func unknown(_ msg: String) -> ConnectResult {
        ConnectResult(status: .unknown, message: msg)
    }
}
