import Foundation

actor QBitApi {
    static let shared = QBitApi()
    init(session: URLSession = URLSession(configuration: .ephemeral)) { self.session = session }

    // MARK: - State
    var activeServer: ServerConfig?
    /// 本次会话实际连通的端点（主/备用之一）；nil 时用主地址
    var activeEndpoint: ServerConfig?
    var session: URLSession
    var mainSnapshot = SyncSnapshot()
    var peerSnapshots: [String: SyncSnapshot] = [:]
    var serverGeneration = UUID()
    let decoder = JSONDecoder()

    // MARK: - Server Management
    func loadSavedConfig() -> ServerConfig? {
        guard let host = KeychainService.loadString(forKey: "qbit_host") else {
            guard let legacyHost = UserDefaults.standard.string(forKey: "qbit_host") else { return nil }
            let config = ServerConfig(
                name: UserDefaults.standard.string(forKey: "qbit_name") ?? legacyHost,
                host: legacyHost,
                port: UserDefaults.standard.integer(forKey: "qbit_port"),
                username: UserDefaults.standard.string(forKey: "qbit_username") ?? "",
                password: UserDefaults.standard.string(forKey: "qbit_password") ?? "",
                https: UserDefaults.standard.bool(forKey: "qbit_https"),
                path: UserDefaults.standard.string(forKey: "qbit_path") ?? "",
                backupURL: UserDefaults.standard.string(forKey: "qbit_backup_url") ?? ""
            )
            setActiveServer(config)
            removeLegacyKeys()
            return config
        }
        return ServerConfig(
            name: KeychainService.loadString(forKey: "qbit_name") ?? host,
            host: host,
            port: Int(KeychainService.loadString(forKey: "qbit_port") ?? "") ?? 0,
            username: KeychainService.loadString(forKey: "qbit_username") ?? "",
            password: KeychainService.loadString(forKey: "qbit_password") ?? "",
            https: KeychainService.loadString(forKey: "qbit_https") == "true",
            path: KeychainService.loadString(forKey: "qbit_path") ?? "",
            backupURL: KeychainService.loadString(forKey: "qbit_backup_url") ?? ""
        )
    }

    func setActiveServer(_ config: ServerConfig) {
        session.configuration.httpCookieStorage?.removeCookies(since: .distantPast)
        session = URLSession(configuration: .ephemeral)
        mainSnapshot = SyncSnapshot()
        peerSnapshots.removeAll()
        serverGeneration = UUID()
        activeServer = config
        activeEndpoint = nil
        KeychainService.saveString(config.name, forKey: "qbit_name")
        KeychainService.saveString(config.host, forKey: "qbit_host")
        KeychainService.saveString(String(config.port), forKey: "qbit_port")
        KeychainService.saveString(config.username, forKey: "qbit_username")
        KeychainService.saveString(config.password, forKey: "qbit_password")
        KeychainService.saveString(config.https ? "true" : "false", forKey: "qbit_https")
        KeychainService.saveString(config.path, forKey: "qbit_path")
        KeychainService.saveString(config.backupURL, forKey: "qbit_backup_url")
        removeLegacyKeys()
    }

    func loadServers() -> [ServerConfig] {
        if let data = KeychainService.load(key: "qbit_servers"),
           let servers = try? JSONDecoder().decode([ServerConfig].self, from: data) {
            return servers
        }
        if let data = UserDefaults.standard.data(forKey: "qbit_servers"),
           let servers = try? JSONDecoder().decode([ServerConfig].self, from: data) {
            if let encoded = try? JSONEncoder().encode(servers) {
                _ = KeychainService.save(key: "qbit_servers", data: encoded)
            }
            UserDefaults.standard.removeObject(forKey: "qbit_servers")
            return servers
        }
        if let legacy = legacyServerConfig() {
            return [legacy]
        }
        return []
    }

    func upsertServer(_ server: ServerConfig) {
        // 按稳定身份匹配：改密码/https/名称是更新原条目，不新增
        saveServers(ServerConfig.upsert(server, into: loadServers()))
    }

    func removeServer(_ server: ServerConfig) {
        var servers = loadServers()
        servers.removeAll { $0.hasSameIdentity(as: server) }
        saveServers(servers)
        if loadSavedConfig()?.hasSameIdentity(as: server) == true { clearActiveServer() }
    }

    func clearActiveServer() {
        activeServer = nil
        activeEndpoint = nil
        serverGeneration = UUID()
        mainSnapshot = SyncSnapshot()
        peerSnapshots.removeAll()
        session.configuration.httpCookieStorage?.removeCookies(since: .distantPast)
        for key in ["qbit_name", "qbit_host", "qbit_port", "qbit_username", "qbit_password", "qbit_https", "qbit_path", "qbit_backup_url"] {
            KeychainService.delete(key: key)
        }
        removeLegacyKeys()
    }

    private func saveServers(_ servers: [ServerConfig]) {
        guard let data = try? JSONEncoder().encode(servers) else { return }
        _ = KeychainService.save(key: "qbit_servers", data: data)
        UserDefaults.standard.removeObject(forKey: "qbit_servers")
    }

    private func removeLegacyKeys() {
        let keys = ["qbit_name", "qbit_host", "qbit_port", "qbit_username", "qbit_password", "qbit_https", "qbit_path", "qbit_backup_url"]
        for key in keys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func legacyServerConfig() -> ServerConfig? {
        guard let host = KeychainService.loadString(forKey: "qbit_host") ??
                UserDefaults.standard.string(forKey: "qbit_host") else { return nil }
        let port: Int = Int(KeychainService.loadString(forKey: "qbit_port") ?? "") ?? UserDefaults.standard.integer(forKey: "qbit_port")
        let username = KeychainService.loadString(forKey: "qbit_username") ?? UserDefaults.standard.string(forKey: "qbit_username") ?? ""
        let password = KeychainService.loadString(forKey: "qbit_password") ?? UserDefaults.standard.string(forKey: "qbit_password") ?? ""
        let https: Bool = KeychainService.loadString(forKey: "qbit_https").map { $0 == "true" } ?? UserDefaults.standard.bool(forKey: "qbit_https")

        guard !username.isEmpty else { return nil }

        let config = ServerConfig(
            name: KeychainService.loadString(forKey: "qbit_name") ?? UserDefaults.standard.string(forKey: "qbit_name") ?? "Default",
            host: host,
            port: port,
            username: username,
            password: password,
            https: https,
            path: KeychainService.loadString(forKey: "qbit_path") ?? UserDefaults.standard.string(forKey: "qbit_path") ?? "",
            backupURL: KeychainService.loadString(forKey: "qbit_backup_url") ?? UserDefaults.standard.string(forKey: "qbit_backup_url") ?? ""
        )

        setActiveServer(config)
        removeLegacyKeys()
        return config
    }

    // MARK: - URL Building
    static func buildUrl(host: String, port: Int, https: Bool, path: String = "") -> String {
        ServerConfig(name: "", host: host, port: port, username: "", password: "", https: https, path: path).url
    }

    /// 当前实际使用的端点（会话内记住连通的主/备用地址）
    var effectiveServer: ServerConfig? { activeEndpoint ?? activeServer }

    func apiUrl(_ path: String) -> URL? {
        guard let server = effectiveServer, !server.url.isEmpty else { return nil }
        // server.url 已包含反向代理子路径，不能用 host/port 重新拼
        return URL(string: "\(server.url)\(path)")
    }

    // MARK: - Auth
    static func testConnection(server: ServerConfig) async -> ConnectResult {
        let tester = QBitApi()
        return await tester.login(server: server)
    }

    func connect() async -> ConnectResult {
        guard let server = activeServer else {
            return ConnectResult(status: .unknown, message: String(localized: "未配置服务器", bundle: .module, comment: "No server configured"))
        }
        return await login(server: server)
    }

    func login(server: ServerConfig) async -> ConnectResult {
        // 主地址网络不通时自动切备用地址；认证失败不切（账号共用，换地址也一样）。
        // 本次会话已连通备用地址时优先试它，避免每次都等主地址超时。
        var candidates = server.candidateEndpoints
        if let activeEndpoint, candidates.count > 1,
           let index = candidates.firstIndex(where: { $0.url == activeEndpoint.url }), index > 0 {
            candidates.swapAt(0, index)
        }
        var lastResult = ConnectResult(status: .unknown, message: String(localized: "地址无效", bundle: .module, comment: "Invalid URL"))
        for candidate in candidates {
            guard !candidate.url.isEmpty,
                  let url = URL(string: "\(candidate.url)/api/v2/auth/login") else { continue }
            let result = await attemptLogin(url: url, server: candidate, remainingAttempts: 2)
            if result.isSuccess {
                if activeServer == server { activeEndpoint = candidate }
                return result
            }
            lastResult = result
            guard result.status == .network else { return result }
        }
        return lastResult
    }

    private func attemptLogin(url: URL, server: ServerConfig, remainingAttempts: Int) async -> ConnectResult {
        let generation = serverGeneration
        let loginSession = session
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(server.url, forHTTPHeaderField: "Origin")
        req.setValue("\(server.url)/", forHTTPHeaderField: "Referer")

        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let encUser = server.username.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let encPass = server.password.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let body = "username=\(encUser)&password=\(encPass)"
        req.httpBody = body.data(using: .utf8)
        req.timeoutInterval = NetworkTimeout.login

        do {
            let (data, response) = try await loginSession.data(for: req)
            guard generation == serverGeneration else { return .unknown(String(localized: "服务器已切换，请重新连接", bundle: .module, comment: "Server switched")) }
            guard let httpResp = response as? HTTPURLResponse else {
                return ConnectResult(status: .unknown, message: String(localized: "服务器响应无效", bundle: .module, comment: "Invalid response"))
            }

            if httpResp.statusCode == 200 || httpResp.statusCode == 204 {
                let reply = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                if reply == "Fails." { return .authFailed }
                guard let checkURL = URL(string: "\(server.url)/api/v2/app/version") else {
                    return ConnectResult(status: .unknown, message: String(localized: "服务器地址无效", bundle: .module, comment: "Invalid server address"))
                }
                var check = URLRequest(url: checkURL)
                check.timeoutInterval = NetworkTimeout.login
                let (versionData, checkedResponse) = try await loginSession.data(for: check)
                guard generation == serverGeneration else { return .unknown(String(localized: "服务器已切换，请重新连接", bundle: .module, comment: "Server switched")) }
                guard let checked = checkedResponse as? HTTPURLResponse else {
                    return ConnectResult(status: .network, message: String(localized: "服务器未返回有效响应", bundle: .module, comment: "No valid response from server"))
                }
                if checked.statusCode == 401 || checked.statusCode == 403 { return .authFailed }
                guard checked.statusCode == 200 else {
                    return ConnectResult(status: .network, message: String(format: String(localized: "登录验证失败：HTTP %d", bundle: .module, comment: "Login verification failed"), checked.statusCode))
                }
                let version = versionData.utf8String?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard version.range(of: "^v?[0-9]+\\.[0-9]+", options: .regularExpression) != nil else {
                    return .unknown(String(localized: "服务器未返回有效的 qBittorrent 版本，请检查地址和反向代理", bundle: .module, comment: "No valid qBittorrent version"))
                }
                return .ok
            } else if httpResp.statusCode == 403 {
                return .authFailed
            } else {
                return ConnectResult(status: .network, message: "HTTP \(httpResp.statusCode)")
            }
        } catch {
            guard generation == serverGeneration else { return .unknown(String(localized: "服务器已切换，请重新连接", bundle: .module, comment: "Server switched")) }
            if remainingAttempts > 1 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                return await attemptLogin(url: url, server: server, remainingAttempts: remainingAttempts - 1)
            }
            let nsError = error as NSError
            let hint: String
            switch URLError.Code(rawValue: nsError.code) {
            case .notConnectedToInternet:
                hint = String(localized: "App 无法联网，请检查 设置 → Orbix 的无线数据权限", bundle: .module, comment: "No network permission hint")
            case .timedOut:
                hint = String(localized: "连接超时，请检查服务器地址、端口和网络", bundle: .module, comment: "Connection timed out hint")
            case .cannotConnectToHost:
                hint = String(localized: "无法连接服务器，请检查端口及 HTTPS 开关", bundle: .module, comment: "Cannot connect hint")
            case .appTransportSecurityRequiresSecureConnection:
                hint = String(localized: "系统阻止了 HTTP 连接，请检查 App 的网络安全配置", bundle: .module, comment: "HTTP blocked hint")
            case .cannotFindHost:
                hint = String(localized: "找不到服务器，请检查 IP 或域名", bundle: .module, comment: "Server not found hint")
            default:
                hint = FriendlyError.message(for: error)
            }
            return ConnectResult(status: .network, message: String(format: String(localized: "%@（错误码 %d）", bundle: .module, comment: "Error with code"), hint, nsError.code))
        }
    }

    // MARK: - Authenticated Request
    func authedGet<T: Decodable>(_ path: String, type: T.Type) async throws -> T? {
        let data = try await authedGetData(path)
        return try decoder.decode(T.self, from: data)
    }

    private func sendAuthenticated(_ request: URLRequest) async throws -> Data {
        let generation = serverGeneration
        let (data, response) = try await session.data(for: request)
        guard generation == serverGeneration else { throw CancellationError() }
        if let http = response as? HTTPURLResponse, http.statusCode == 401 || http.statusCode == 403 {
            guard let server = activeServer else { throw ApiError.unauthorized }
            let result = await login(server: server)
            // login 可能已切换端点，旧请求 URL 指向原端点时需按新端点重发
            if result.isSuccess, let endpoint = effectiveServer, let oldURL = request.url,
               !oldURL.absoluteString.hasPrefix(endpoint.url),
               var components = URLComponents(url: oldURL, resolvingAgainstBaseURL: false),
               let endpointComponents = URLComponents(string: endpoint.url) {
                components.scheme = endpointComponents.scheme
                components.host = endpointComponents.host
                components.port = endpointComponents.port
                var retry = request
                retry.url = components.url
                retry.setValue(endpoint.url, forHTTPHeaderField: "Origin")
                retry.setValue("\(endpoint.url)/", forHTTPHeaderField: "Referer")
                let (retryData, retryResponse) = try await session.data(for: retry)
                guard generation == serverGeneration else { throw CancellationError() }
                try checkAuth(response: retryResponse)
                return retryData
            }
            guard generation == serverGeneration else { throw CancellationError() }
            guard result.isSuccess else { throw ApiError.unauthorized }
            let (retryData, retryResponse) = try await session.data(for: request)
            guard generation == serverGeneration else { throw CancellationError() }
            try checkAuth(response: retryResponse)
            return retryData
        }
        try checkAuth(response: response)
        return data
    }

    func authedGetData(_ path: String) async throws -> Data {
        do {
            return try await performGet(path)
        } catch {
            // 内外网切换后主地址不通：切备用地址重新登录再重试一次
            guard AddressFallback.shouldFallback(error: error, method: "GET"),
                  await switchToAlternateEndpoint() else { throw error }
            return try await performGet(path)
        }
    }

    private func performGet(_ path: String) async throws -> Data {
        guard let url = apiUrl(path) else { throw ApiError.invalidURL }

        var req = URLRequest(url: url)
        req.timeoutInterval = NetworkTimeout.brief

        return try await sendAuthenticated(req)
    }

    /// 切到另一个候选端点并登录；成功返回 true。无备用地址时返回 false。
    private func switchToAlternateEndpoint() async -> Bool {
        guard let server = activeServer else { return false }
        let candidates = server.candidateEndpoints
        guard candidates.count > 1 else { return false }
        let currentURL = effectiveServer?.url
        guard let alternate = candidates.first(where: { $0.url != currentURL }),
              let url = URL(string: "\(alternate.url)/api/v2/auth/login") else { return false }
        let result = await attemptLogin(url: url, server: alternate, remainingAttempts: 1)
        guard result.isSuccess else { return false }
        activeEndpoint = alternate
        mainSnapshot = SyncSnapshot()
        peerSnapshots.removeAll()
        return true
    }

    func authedPost(_ path: String, body: [String: String]) async throws -> Data {
        guard let url = apiUrl(path) else { throw ApiError.invalidURL }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        if let server = effectiveServer {
            req.setValue(server.url, forHTTPHeaderField: "Origin")
            req.setValue("\(server.url)/", forHTTPHeaderField: "Referer")
        }
        req.timeoutInterval = NetworkTimeout.download

        req.httpBody = FormEncoding.encode(body)

        return try await sendAuthenticated(req)
    }

    func authedPostData(_ path: String, multipartData: Data, boundary: String) async throws -> Data {
        guard let url = apiUrl(path) else { throw ApiError.invalidURL }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let server = effectiveServer {
            req.setValue(server.url, forHTTPHeaderField: "Origin")
            req.setValue("\(server.url)/", forHTTPHeaderField: "Referer")
        }
        req.timeoutInterval = NetworkTimeout.download
        req.httpBody = multipartData

        return try await sendAuthenticated(req)
    }

    func checkAuth(response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw ApiError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else { throw ApiError.http(http.statusCode) }
    }

    func renewSession() async {
        guard let server = activeServer else { return }
        _ = await login(server: server)
    }
}

enum ApiError: LocalizedError {
    case invalidURL
    case unauthorized
    case networkError(String)
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return String(localized: "地址无效", bundle: .module, comment: "Invalid URL")
        case .unauthorized: return String(localized: "未授权", bundle: .module, comment: "Unauthorized")
        case .networkError(let msg): return msg
        case .http(let code): return String(format: String(localized: "服务器返回 HTTP %d", bundle: .module, comment: "Server returned HTTP"), code)
        }
    }
}

extension Data {
    var utf8String: String? { String(data: self, encoding: .utf8) }
}
