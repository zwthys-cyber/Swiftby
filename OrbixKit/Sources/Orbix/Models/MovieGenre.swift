import Foundation

enum MovieGenre: String, CaseIterable, Identifiable, Hashable {
    case all, action, adventure, animation, comedy, crime, documentary, drama
    case family, fantasy, history, horror, music, mystery, romance, scienceFiction
    case tvMovie, thriller, war, western
    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return String(localized: "全部类型", bundle: .module, comment: "All genres")
        case .action: return String(localized: "动作", bundle: .module, comment: "Action")
        case .adventure: return String(localized: "冒险", bundle: .module, comment: "Adventure")
        case .animation: return String(localized: "动画", bundle: .module, comment: "Animation")
        case .comedy: return String(localized: "喜剧", bundle: .module, comment: "Comedy")
        case .crime: return String(localized: "犯罪", bundle: .module, comment: "Crime")
        case .documentary: return String(localized: "纪录片", bundle: .module, comment: "Documentary")
        case .drama: return String(localized: "剧情", bundle: .module, comment: "Drama")
        case .family: return String(localized: "家庭", bundle: .module, comment: "Family")
        case .fantasy: return String(localized: "奇幻", bundle: .module, comment: "Fantasy")
        case .history: return String(localized: "历史", bundle: .module, comment: "History")
        case .horror: return String(localized: "恐怖", bundle: .module, comment: "Horror")
        case .music: return String(localized: "音乐", bundle: .module, comment: "Music")
        case .mystery: return String(localized: "悬疑", bundle: .module, comment: "Mystery")
        case .romance: return String(localized: "爱情", bundle: .module, comment: "Romance")
        case .scienceFiction: return String(localized: "科幻", bundle: .module, comment: "Science Fiction")
        case .tvMovie: return String(localized: "电视电影", bundle: .module, comment: "TV Movie")
        case .thriller: return String(localized: "惊悚", bundle: .module, comment: "Thriller")
        case .war: return String(localized: "战争", bundle: .module, comment: "War")
        case .western: return String(localized: "西部", bundle: .module, comment: "Western")
        }
    }

    private var aliases: [String] {
        switch self {
        case .all: return []
        case .action: return ["Action", "动作", "动作片"]
        case .adventure: return ["Adventure", "冒险", "冒险片"]
        case .animation: return ["Animation", "动画", "动画片", "动漫"]
        case .comedy: return ["Comedy", "喜剧", "喜剧片"]
        case .crime: return ["Crime", "犯罪", "犯罪片"]
        case .documentary: return ["Documentary", "纪录", "纪录片", "记录片"]
        case .drama: return ["Drama", "剧情", "剧情片"]
        case .family: return ["Family", "家庭", "家庭片"]
        case .fantasy: return ["Fantasy", "奇幻", "奇幻片"]
        case .history: return ["History", "历史", "历史片"]
        case .horror: return ["Horror", "恐怖", "恐怖片"]
        case .music: return ["Music", "音乐", "音乐片"]
        case .mystery: return ["Mystery", "悬疑", "悬疑片"]
        case .romance: return ["Romance", "爱情", "爱情片"]
        case .scienceFiction: return ["Science Fiction", "Sci-Fi", "Science-Fiction", "科幻", "科幻片"]
        case .tvMovie: return ["TV Movie", "电视电影"]
        case .thriller: return ["Thriller", "惊悚", "惊悚片"]
        case .war: return ["War", "战争", "战争片"]
        case .western: return ["Western", "西部", "西部片"]
        }
    }

    func matches(_ movie: RadarrMovie) -> Bool {
        guard self != .all else { return true }
        let accepted = Set(aliases.map(Self.normalized))
        return (movie.genres ?? []).contains { accepted.contains(Self.normalized($0)) }
    }

    static func localizedName(_ source: String) -> String {
        let key = Self.normalized(source)
        return allCases.first { genre in
            genre != .all && genre.aliases.contains { Self.normalized($0) == key }
        }?.title ?? source
    }

    private static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
    }
}
