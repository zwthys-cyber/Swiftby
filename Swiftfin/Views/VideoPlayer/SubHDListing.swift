import Foundation

/// Public listing metadata only. The provider handles verification and file delivery.
struct SubHDListing: Identifiable, Sendable {
    let id: String
    let release: String
    let tags: [String]
    var url: URL { URL(string: "https://subhd.tv/a/" + id)! }

    static func searchURL(title: String, year: Int?) -> URL? {
        let term = [title, year.map { String($0) }].compactMap { $0 }.joined(separator: " ")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard !title.isEmpty, let encoded = term.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "https://subhd.tv/search/" + encoded)
    }

    static func parse(_ html: String) throws -> [Self] {
        let link = try NSRegularExpression(pattern: #"href=["']/a/([A-Za-z0-9]+)["'][^>]*>\s*([^<]+)</a>"#)
        let tag = try NSRegularExpression(pattern: #"<span[^>]*>\s*([^<>]+?)\s*</span>"#)
        let labels: Set<String> = ["简体", "繁体", "双语", "英语", "官方字幕", "AI校对", "SRT", "ASS", "SSA", "VTT", "SUP"]
        var seen = Set<String>()
        var results = [Self]()
        for part in html.components(separatedBy: "view-text").dropFirst().prefix(60) {
            let card = String(part.prefix(6000))
            let range = NSRange(card.startIndex..., in: card)
            guard let hit = link.firstMatch(in: card, range: range),
                  let key = Range(hit.range(at: 1), in: card), let name = Range(hit.range(at: 2), in: card)
            else { continue }
            let id = String(card[key])
            let tags = tag.matches(in: card, range: range).compactMap { match -> String? in
                guard let text = Range(match.range(at: 1), in: card) else { return nil }
                let value = String(card[text])
                return labels.contains(value) ? value : nil
            }
            guard tags.contains(where: { ["简体", "繁体", "双语"].contains($0) }), seen.insert(id).inserted else { continue }
            let title = card[name].trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&#39;", with: "'")
            results.append(Self(id: id, release: title, tags: tags))
        }
        return results
    }

    static func fetch(_ url: URL) async throws -> [Self] {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 3_000_000,
              let html = String(data: data, encoding: .utf8) else { throw URLError(.badServerResponse) }
        try Task.checkCancellation()
        return try parse(html)
    }
}
