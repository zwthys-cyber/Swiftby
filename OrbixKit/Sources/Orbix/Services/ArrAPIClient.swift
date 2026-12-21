import Foundation

enum ArrError: LocalizedError, Equatable {
    case notConfigured(String)
    case unauthorized
    case http(Int)
    /// 服务端返回的具体错误消息（如 400 校验失败原因）
    case server(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .notConfigured(let service):
            return String(format: String(localized: "未配置 %@ 服务器", bundle: .module, comment: "Arr not configured"), service)
        case .unauthorized:
            return String(localized: "API Key 无效", bundle: .module, comment: "Invalid API key")
        case .http(let code):
            return String(format: String(localized: "服务器返回 HTTP %d，请稍后重试。", bundle: .module, comment: "Arr HTTP error"), code)
        case .server(_, let message):
            return message
        }
    }
}

struct ArrSystemStatus: Decodable {
    let version: String?
}

/// Prowlarr / Sonarr 共用 HTTP 客户端：X-Api-Key 认证、主/备用地址自动切换，
/// 行为与 RadarrApi.request 一致。
actor ArrAPIClient {
    let service: ArrService
    private let session: URLSession
    private let configuredOverride: ArrInstanceConfig?
    private var preferredBaseURL: String?

    init(service: ArrService, session: URLSession? = nil, config: ArrInstanceConfig? = nil) {
        self.service = service
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 180
        self.session = session ?? URLSession(configuration: cfg)
        self.configuredOverride = config
    }

    var config: ArrInstanceConfig {
        configuredOverride ?? ArrInstanceConfig.load(service)
    }

    func request(
        _ path: String,
        query: [URLQueryItem] = [],
        method: String = "GET",
        body: Data? = nil,
        timeout: TimeInterval = 15,
        config overrideConfig: ArrInstanceConfig? = nil
    ) async throws -> Data {
        let config = overrideConfig ?? self.config
        guard config.isConfigured else { throw ArrError.notConfigured(service.displayName) }

        let candidates = config.candidateBaseURLs(preferred: preferredBaseURL)
        var lastError: Error = URLError(.badURL)
        for (index, baseURL) in candidates.enumerated() {
            do {
                let data = try await perform(baseURL: baseURL, config: config, path: path,
                                             query: query, method: method, body: body, timeout: timeout)
                preferredBaseURL = baseURL
                return data
            } catch {
                lastError = error
                let hasNext = index < candidates.count - 1
                guard hasNext, AddressFallback.shouldFallback(error: error, method: method) else {
                    throw error
                }
            }
        }
        throw lastError
    }

    private func perform(
        baseURL: String,
        config: ArrInstanceConfig,
        path: String,
        query: [URLQueryItem],
        method: String,
        body: Data?,
        timeout: TimeInterval
    ) async throws -> Data {
        guard let url = QueryEncoding.url(base: "\(baseURL)/\(service.apiPath)/\(path)", query: query) else {
            throw URLError(.badURL)
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue(config.apiKey, forHTTPHeaderField: "X-Api-Key")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        switch http.statusCode {
        case 200...299: return data
        case 401, 403: throw ArrError.unauthorized
        default:
            if let message = FriendlyError.arrServerMessage(from: data) {
                throw ArrError.server(status: http.statusCode, message: message)
            }
            throw ArrError.http(http.statusCode)
        }
    }

    func systemStatus(config: ArrInstanceConfig? = nil) async throws -> String {
        let data = try await request("system/status", config: config)
        return try JSONDecoder().decode(ArrSystemStatus.self, from: data).version ?? "?"
    }
}
