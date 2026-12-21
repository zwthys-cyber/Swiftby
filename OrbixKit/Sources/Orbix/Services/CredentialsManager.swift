import Foundation

// MARK: - Service Kinds
enum ServiceKind: String, Codable, CaseIterable {
    case qBittorrent = "qBittorrent"
}

// MARK: - Credential Model
struct ServiceCredential: Codable, Identifiable, Equatable {
    var id: String { "\(kind.rawValue)_\(host):\(port)" }
    var kind: ServiceKind
    var name: String
    var host: String
    var port: Int
    var https: Bool
    var apiKey: String
    var username: String
    var password: String
}

// MARK: - Credentials Manager
@MainActor
final class CredentialsManager: ObservableObject {
    static let shared = CredentialsManager()

    @Published var qBittorrent: ServiceCredential?

    private let key = "service_credentials"

    private init() { loadAll() }

    // MARK: - Load / Save
    private func loadAll() {
        guard let data = KeychainService.load(key: key),
              let list = try? JSONDecoder().decode([ServiceCredential].self, from: data)
        else { return }
        for cred in list {
            switch cred.kind {
            case .qBittorrent: qBittorrent = cred
            }
        }
    }

    func remove(_ kind: ServiceKind) {
        var list = [qBittorrent].compactMap { $0 }
        list.removeAll { $0.kind == kind }
        persist(list)

        switch kind {
        case .qBittorrent: qBittorrent = nil
        }
    }

    private func persist(_ list: [ServiceCredential]) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        _ = KeychainService.save(key: key, data: data)
    }

    // MARK: - Connection Test
    enum TestResult: Equatable {
        case ok
        case okInsecure
        case invalidHost
        case authFailed
        case unknown(String)

        var isSuccess: Bool { self == .ok || self == .okInsecure }
    }

    static func testConnection(
        kind: ServiceKind,
        host: String,
        port: Int,
        https: Bool,
        apiKey: String = "",
        username: String = "",
        password: String = "",
        path: String = "",
        backupURL: String = ""
    ) async -> TestResult {
        let config = ServerConfig(name: host, host: host, port: port, username: username,
                                  password: password, https: https, path: path, backupURL: backupURL)
        guard !config.url.isEmpty else { return .invalidHost }
        let result = await QBitApi.testConnection(server: config)
        if result.isSuccess { return https ? .ok : .okInsecure }
        if result.status == .authFailed { return .authFailed }
        return .unknown(result.message)
    }
}
