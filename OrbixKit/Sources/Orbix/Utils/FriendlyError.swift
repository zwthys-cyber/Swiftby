import Foundation

/// 把底层网络/HTTP 错误翻译成用户能看懂、能据此行动的一句话，
/// 替代各处直接展示 `error.localizedDescription`（英文系统文案 + 错误码）。
enum FriendlyError {

    static func message(for error: Error) -> String {
        if let urlError = error as? URLError {
            return message(for: urlError)
        }
        if error is DecodingError {
            return String(localized: "服务器返回的数据无法解析，可能是版本不兼容，请确认服务版本后重试。",
                          bundle: .module, comment: "Decoding error friendly message")
        }
        // Orbix 自有错误（ApiError / ArrError / RadarrError 等）已有中文文案，
        // 其中 Arr 的服务端校验消息（400）也走这里原样展示。
        if let localized = error as? LocalizedError,
           let description = localized.errorDescription,
           !description.isEmpty {
            return description
        }
        return error.localizedDescription
    }

    private static func message(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
            return String(localized: "当前没有网络连接，请检查 Wi-Fi 或移动数据后重试。",
                          bundle: .module, comment: "No internet friendly message")
        case .timedOut:
            return String(localized: "连接超时，服务器可能离线或网络太慢，请稍后重试。",
                          bundle: .module, comment: "Timeout friendly message")
        case .cannotConnectToHost, .networkConnectionLost:
            return String(localized: "无法连接到服务器，请确认服务正在运行、地址和端口正确。",
                          bundle: .module, comment: "Cannot connect friendly message")
        case .cannotFindHost, .dnsLookupFailed:
            return String(localized: "找不到服务器地址，请检查域名或 IP 是否填对。",
                          bundle: .module, comment: "Host not found friendly message")
        case .secureConnectionFailed, .serverCertificateUntrusted,
             .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot, .clientCertificateRejected,
             .clientCertificateRequired:
            return String(localized: "HTTPS 证书验证失败，请确认证书有效，或改用可信的连接方式。",
                          bundle: .module, comment: "TLS friendly message")
        case .badURL, .unsupportedURL:
            return String(localized: "服务器地址格式不正确，请检查地址后重试。",
                          bundle: .module, comment: "Bad URL friendly message")
        case .cancelled:
            return String(localized: "操作已取消。", bundle: .module, comment: "Cancelled friendly message")
        case .badServerResponse:
            return String(localized: "服务器返回了异常响应，请稍后重试。",
                          bundle: .module, comment: "Bad server response friendly message")
        case .userAuthenticationRequired:
            return String(localized: "登录已失效或账号密码不正确，请重新连接。",
                          bundle: .module, comment: "Auth required friendly message")
        default:
            return String(localized: "网络请求失败，请检查连接后重试。",
                          bundle: .module, comment: "Generic network friendly message")
        }
    }

    /// 解析 *arr 服务端错误体：400 校验错误通常是
    /// `[{"propertyName": "...", "errorMessage": "..."}]`，
    /// 其它错误可能是 `{"message": "..."}` / `{"error": "..."}`。
    /// 解析不到返回 nil，调用方回退到 HTTP 状态码文案。
    static func arrServerMessage(from data: Data) -> String? {
        guard !data.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        if let list = object as? [[String: Any]] {
            let messages = list.compactMap { item -> String? in
                for key in ["errorMessage", "message", "error"] {
                    if let value = item[key] as? String,
                       !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return value
                    }
                }
                return nil
            }
            return messages.isEmpty ? nil : messages.joined(separator: "；")
        }
        if let dict = object as? [String: Any] {
            for key in ["errorMessage", "message", "error", "title"] {
                if let value = dict[key] as? String,
                   !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return value
                }
            }
        }
        return nil
    }
}
