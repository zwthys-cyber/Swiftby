import Foundation

/// TMDB 海报按需取尺寸，避免列表/详情反复下载 original 原图。
enum PosterURL {
    /// 把 image.tmdb.org 的 /t/p/original/ 或 /t/p/wNNN/ 改写为接近目标宽度的尺寸；
    /// 非 TMDB 地址原样返回。
    static func sized(_ url: URL?, targetWidth: Int) -> URL? {
        guard let url, url.host?.lowercased() == "image.tmdb.org" else { return url }
        let size: String
        switch targetWidth {
        case ..<200: size = "w185"
        case ..<400: size = "w342"
        case ..<650: size = "w500"
        default: size = "w780"
        }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let parts = url.path.split(separator: "/").map(String.init)
        // 期望路径：/t/p/<size>/<file>
        guard parts.count >= 4, parts[0] == "t", parts[1] == "p" else { return url }
        components?.path = "/" + (["t", "p", size] + Array(parts.dropFirst(3))).joined(separator: "/")
        return components?.url ?? url
    }
}
