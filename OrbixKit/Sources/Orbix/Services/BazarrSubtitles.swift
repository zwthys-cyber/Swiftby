import Foundation

/// Keep credentials paired with the exact endpoint that received them.
public struct BazarrSubtitles: Codable, Sendable {
    public let address: String
    private let key: String
    private static let account = "bazarr_subtitles_v1"

    public init(address: String, key: String) throws {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URLComponents(string: address), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host?.isEmpty == false, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw URLError(.badURL)
        }
        self.address = address.hasSuffix("/") ? String(address.dropLast()) : address
        self.key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func load() -> Self? {
        guard let data = KeychainService.load(key: account) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    public static func clear() { KeychainService.delete(key: account) }

    public func testAndSave() async throws {
        _ = try await movies(start: 0, length: 1)
        try Task.checkCancellation()
        guard KeychainService.save(key: Self.account, data: try JSONEncoder().encode(self)) else {
            throw URLError(.cannotCreateFile)
        }
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private func request(_ path: String, form: [String:String]? = nil) async throws -> Data {
        guard let url = URL(string: address + "/api/" + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url, timeoutInterval: 90)
        req.setValue(key, forHTTPHeaderField: "X-API-KEY")
        if let form {
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = FormEncoding.encode(form)
        }
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: req, delegate: NoRedirect())
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            if status == 401 || status == 403 { throw ArrError.unauthorized }
            throw ArrError.http(status)
        }
        if form != nil && status != 204 { throw URLError(.badServerResponse) }
        return data
    }

    struct Movie: Decodable {
        let imdbId: String?
        let radarrId: Int
        let path: String?
        let profileId: Int?
    }
    struct Page: Decodable { let data: [Movie]; let total: Int }
    struct Matches: Decodable { let data: [Match] }
    public struct Match: Decodable, Sendable {
        public let provider: String
        public let language: String?
        public let release_info: [String]?
        public let score: Int?
        let subtitle: String
        let hi: String?
        let forced: String?
        let original_format: String?
        enum CodingKeys: String, CodingKey {
            case provider, language, release_info, score, subtitle, forced, original_format
            case hi = "hearing_impaired"
        }
    }

    private func movies(start: Int, length: Int) async throws -> Page {
        let data = try await request("movies?start=\(start)&length=\(length)")
        return try JSONDecoder().decode(Page.self, from: data)
    }

    public struct Search: Sendable {
        public let matches: [Match]
        fileprivate let id: Int
        fileprivate let imdb: String
        fileprivate let path: String
        fileprivate let client: BazarrSubtitles

        public func download(at index: Int) async throws {
            guard matches.indices.contains(index) else { throw URLError(.badURL) }
            let match = matches[index]
            let data = try await client.request("movies?radarrid%5B%5D=\(id)")
            let rows = try JSONDecoder().decode(Page.self, from: data).data
            guard rows.count == 1, let row = rows.first, row.radarrId == id, row.imdbId == imdb, row.path == path else {
                throw ArrError.server(status: 409, message: "影片已变更，请重新搜索。")
            }
            try Task.checkCancellation()
            _ = try await client.request("providers/movies", form: [
                "radarrid": String(id), "provider": match.provider, "subtitle": match.subtitle,
                "hi": match.hi ?? "False", "forced": match.forced ?? "False",
                "original_format": match.original_format ?? "False"
            ])
        }
    }

    public func search(imdb: String) async throws -> Search {
        guard imdb.hasPrefix("tt"), imdb.count > 2, imdb.dropFirst(2).allSatisfy({ $0.isNumber }) else {
            throw ArrError.server(status: 400, message: "缺少 IMDb 编号，无法准确匹配电影。")
        }
        var offset = 0
        var hits = [Movie]()
        while true {
            try Task.checkCancellation()
            let page = try await movies(start: offset, length: 200)
            hits += page.data.filter { $0.imdbId == imdb }
            offset += page.data.count
            if offset >= page.total { break }
            guard !page.data.isEmpty else { throw URLError(.badServerResponse) }
        }
        guard hits.count == 1, let movie = hits.first, let path = movie.path, !path.isEmpty else {
            throw ArrError.server(status: 404, message: "Bazarr 未找到唯一对应的影片。请检查 Radarr 是否已导入并同步。")
        }
        guard movie.profileId != nil else {
            throw ArrError.server(status: 400, message: "请先在 Bazarr 为此电影选择字幕语言配置。")
        }
        let data = try await request("providers/movies?radarrid=\(movie.radarrId)")
        let results = try JSONDecoder().decode(Matches.self, from: data)
        return Search(matches: results.data.sorted { ($0.score ?? 0) > ($1.score ?? 0) },
                      id: movie.radarrId, imdb: imdb, path: path, client: self)
    }
}
