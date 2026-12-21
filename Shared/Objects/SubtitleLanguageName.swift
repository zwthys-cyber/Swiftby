import Foundation

enum SubtitleLanguageName {
    private static let aliases = [
        "eng":"en", "spa":"es", "fre":"fr", "fra":"fr", "ger":"de", "deu":"de",
        "ita":"it", "por":"pt", "rus":"ru", "ukr":"uk", "dut":"nl", "nld":"nl",
        "tur":"tr", "swe":"sv", "nor":"no", "dan":"da", "fin":"fi", "ara":"ar",
        "cze":"cs", "ces":"cs", "bul":"bg", "jpn":"ja", "ind":"id", "ben":"bn",
        "kor":"ko", "est":"et", "gre":"el", "ell":"el", "rum":"ro", "ron":"ro",
        "mac":"mk", "mkd":"mk", "hrv":"hr", "alb":"sq", "sqi":"sq", "per":"fa",
        "fas":"fa", "slv":"sl", "srp":"sr", "pol":"pl", "vie":"vi", "tha":"th",
        "hin":"hi", "chi":"zh", "zho":"zh", "chs":"zh", "cht":"zh", "zt":"zh"
    ]

    static func chinese(code: String?, title: String?, fallback: String?) -> String {
        let raw = (code ?? "").lowercased().replacingOccurrences(of: "_", with: "-")
        let base = raw.split(separator: "-").first.map(String.init) ?? ""
        let lang = aliases[base] ?? base
        let hint = [raw, title ?? "", fallback ?? ""].joined(separator: " ").lowercased()
        func has(_ tokens: [String]) -> Bool { tokens.contains { hint.contains($0) } }
        if lang == "zh" || has(["chinese", "中文", "简体", "繁体", "簡體", "繁體"]) {
            let simple = has(["simplified","hans","zh-cn","zh-sg","简体","簡體","chs"])
            let traditional = raw == "zt" || has(["traditional","hant","zh-tw","zh-hk","繁体","繁體","cht"])
            if simple && traditional { return "简繁中文" }
            if simple { return "简体中文" }
            if traditional { return "繁体中文" }
            return "中文"
        }
        if has(["latin american","es-419","es-mx"]) { return "西班牙语（拉美）" }
        if has(["castilian","es-es"]) { return "西班牙语（西班牙）" }
        if has(["brazilian","pt-br"]) { return "葡萄牙语（巴西）" }
        if lang == "en" { return "英语" }
        if lang == "ja" { return "日语" }
        if lang == "ko" { return "韩语" }
        if !lang.isEmpty, lang != "und", let name = Locale(identifier: "zh-Hans").localizedString(forLanguageCode: lang) {
            return name
        }
        return title ?? fallback ?? "未知语言"
    }
}
