import Foundation

/// 主/备用地址自动切换的纯逻辑：内网地址连不上时切外网备用地址（反之亦然），
/// 本次会话记住能通的那个。只对网络层失败切换，HTTP/认证错误不切（换地址也一样错）。
enum AddressFallback {
    /// 候选顺序：上次能通的优先，其次主地址、备用地址；去重、去空。
    static func orderedCandidates(primary: String, backup: String, preferred: String?) -> [String] {
        // preferred 必须是当前主/备之一，配置改过后旧地址不能再被尝试
        let validPreferred = [primary, backup].contains(preferred ?? "") ? (preferred ?? "") : ""
        var result: [String] = []
        for candidate in [validPreferred, primary, backup] where !candidate.isEmpty {
            if !result.contains(candidate) { result.append(candidate) }
        }
        return result
    }

    /// 是否值得换备用地址重试。非幂等请求（POST）只在请求确定没到达服务器时重试，
    /// 避免重复添加电影/种子；GET/DELETE 可在超时、断连时重试。
    static func shouldFallback(error: Error, method: String) -> Bool {
        guard let urlError = error as? URLError else { return false }
        let unreachable: [URLError.Code] = [
            .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed,
            .notConnectedToInternet, .internationalRoamingOff, .dataNotAllowed
        ]
        if unreachable.contains(urlError.code) { return true }
        guard method.uppercased() != "POST" else { return false }
        return [.timedOut, .networkConnectionLost, .secureConnectionFailed]
            .contains(urlError.code)
    }

    /// 规范化后的地址是否为 HTTP 明文（凭据明文传输，需给用户提示）。
    static func isInsecureHTTP(_ normalizedURL: String?) -> Bool {
        normalizedURL?.lowercased().hasPrefix("http://") == true
    }
}
