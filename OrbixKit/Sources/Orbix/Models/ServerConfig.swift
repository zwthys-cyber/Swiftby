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

    init(name: String, host: String, port: Int, username: String, password: String, https: Bool, path: String = "") {
        self.name = name
        self.host = host
        self.port = port
        self.username = username
        self.password = password
        self.https = https
        self.path = path
    }

    private enum CodingKeys: String, CodingKey {
        case name, host, port, username, password, https, path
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
    }

    var url: String {
        guard (1...65535).contains(port) else { return "" }
        let scheme = https ? "https" : "http"
        let raw = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: raw.contains("://") ? raw : "\(scheme)://\(raw)") else { return "" }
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

    static func == (lhs: ServerConfig, rhs: ServerConfig) -> Bool {
        lhs.host == rhs.host && lhs.port == rhs.port && lhs.path == rhs.path && lhs.username == rhs.username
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

    static let ok = ConnectResult(status: .ok, message: "连接成功")
    static let authFailed = ConnectResult(status: .authFailed, message: "认证失败，请手动填写用户名和密码")
    static let networkError = ConnectResult(status: .network, message: "网络连接失败")

    static func unknown(_ msg: String) -> ConnectResult {
        ConnectResult(status: .unknown, message: msg)
    }
}
