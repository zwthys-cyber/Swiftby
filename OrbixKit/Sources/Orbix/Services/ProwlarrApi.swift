import Foundation

/// Prowlarr 搜索 API：复用服务器上已配置的全部索引器，
/// 替代旧的单站 HTML 抓取。
actor ProwlarrApi {
    static let shared = ProwlarrApi()
    private let client: ArrAPIClient

    init(session: URLSession? = nil, config: ArrInstanceConfig? = nil) {
        client = ArrAPIClient(service: .prowlarr, session: session, config: config)
    }

    func systemStatus(config: ArrInstanceConfig? = nil) async throws -> String {
        try await client.systemStatus(config: config)
    }

    /// GET /api/v1/search?query=...&type=search&categories=2000&categories=5000
    /// 索引器响应慢，超时放宽到 120s。
    func search(query: String, category: ProwlarrSearchCategory = .all) async throws -> [ProwlarrRelease] {
        var items = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "type", value: "search"),
            URLQueryItem(name: "limit", value: "100")
        ]
        items += category.categoryIDs.map { URLQueryItem(name: "categories", value: String($0)) }
        let data = try await client.request("search", query: items, timeout: 120)
        let releases = try JSONDecoder().decode([ProwlarrRelease].self, from: data)
        return ProwlarrRelease.sortedAndDeduped(releases)
    }
}
