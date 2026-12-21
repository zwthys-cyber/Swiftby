import XCTest
@testable import Orbix

final class ServerConfigTests: XCTestCase {
    func testURL_includesReverseProxyPath() {
        let config = ServerConfig(name: "Home", host: "example.com", port: 443,
                                  username: "admin", password: "secret",
                                  https: true, path: "/qbittorrent")
        XCTAssertEqual(config.url, "https://example.com:443/qbittorrent")
    }

    func testURL_pathWithoutLeadingSlash() {
        let config = ServerConfig(name: "Home", host: "example.com", port: 8080,
                                  username: "admin", password: "secret",
                                  https: false, path: "qbittorrent")
        XCTAssertEqual(config.url, "http://example.com:8080/qbittorrent")
    }

    func testURL_bareIPv6LiteralGetsBrackets() {
        let config = ServerConfig(name: "Home", host: "::1", port: 8080,
                                  username: "admin", password: "secret", https: false)
        XCTAssertEqual(config.url, "http://[::1]:8080")
        let global = ServerConfig(name: "Home", host: "2001:db8::1", port: 443,
                                  username: "admin", password: "secret", https: true, path: "/qb")
        XCTAssertEqual(global.url, "https://[2001:db8::1]:443/qb")
    }

    func testURL_bracketedIPv6Literal() {
        let config = ServerConfig(name: "Home", host: "[::1]", port: 8080,
                                  username: "admin", password: "secret", https: false)
        XCTAssertEqual(config.url, "http://[::1]:8080")
    }

    func testBackupEndpoint_IPv6BackupURL() {
        let config = ServerConfig(name: "Home", host: "example.com", port: 8080,
                                  username: "admin", password: "secret", https: false,
                                  backupURL: "http://[2001:db8::2]:9090/qb")
        XCTAssertEqual(config.backupEndpoint?.url, "http://[2001:db8::2]:9090/qb")
        XCTAssertEqual(config.candidateEndpoints.count, 2)
    }

    func testNormalizedURL_bareIPv6() {
        XCTAssertEqual(RadarrConfig.normalizedURL("::1", defaultPort: 8080), "http://[::1]:8080")
        XCTAssertEqual(RadarrConfig.normalizedURL("[::1]:9090", defaultPort: 8080), "http://[::1]:9090")
        XCTAssertEqual(RadarrConfig.normalizedURL("http://[2001:db8::1]:7878/radarr"),
                       "http://[2001:db8::1]:7878/radarr")
    }

    func testBuildURL_includesPath() {
        XCTAssertEqual(
            QBitApi.buildUrl(host: "example.com", port: 443, https: true, path: "/qbittorrent"),
            "https://example.com:443/qbittorrent"
        )
    }

    func testDecode_legacyArchiveWithoutPath() throws {
        let json = """
        {"name":"Home","host":"example.com","port":8080,"username":"admin","password":"secret","https":false}
        """
        let config = try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.path, "")
        XCTAssertEqual(config.url, "http://example.com:8080")
    }

    func testCodableRoundTrip_preservesPath() throws {
        let config = ServerConfig(name: "Home", host: "example.com", port: 443,
                                  username: "admin", password: "secret",
                                  https: true, path: "/qbittorrent")
        let data = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(ServerConfig.self, from: data)
        XCTAssertEqual(decoded.path, "/qbittorrent")
        XCTAssertEqual(decoded.url, config.url)
    }

    // MARK: - Equality / identity (Phase 5 #20)

    private func makeConfig(name: String = "Home", host: String = "example.com", port: Int = 8080,
                            username: String = "admin", password: String = "secret",
                            https: Bool = false, path: String = "", backupURL: String = "") -> ServerConfig {
        ServerConfig(name: name, host: host, port: port, username: username,
                     password: password, https: https, path: path, backupURL: backupURL)
    }

    func testEquality_identicalConfigsAreEqual() {
        XCTAssertEqual(makeConfig(), makeConfig())
    }

    func testEquality_passwordDifferenceIsNotEqual() {
        XCTAssertNotEqual(makeConfig(password: "secret"), makeConfig(password: "changed"))
    }

    func testEquality_httpsDifferenceIsNotEqual() {
        XCTAssertNotEqual(makeConfig(https: false), makeConfig(https: true))
    }

    func testEquality_nameAndBackupURLDifferencesAreNotEqual() {
        XCTAssertNotEqual(makeConfig(name: "Home"), makeConfig(name: "NAS"))
        XCTAssertNotEqual(makeConfig(), makeConfig(backupURL: "https://backup.example.com"))
    }

    func testIdentity_ignoresPasswordHTTPSNameAndBackup() {
        let a = makeConfig()
        let b = makeConfig(name: "NAS", password: "changed", https: true,
                           backupURL: "https://backup.example.com")
        XCTAssertTrue(a.hasSameIdentity(as: b))
        XCTAssertNotEqual(a, b)
    }

    func testIdentity_differsOnHostPortPathUsername() {
        let a = makeConfig()
        XCTAssertFalse(a.hasSameIdentity(as: makeConfig(host: "other.example.com")))
        XCTAssertFalse(a.hasSameIdentity(as: makeConfig(port: 9090)))
        XCTAssertFalse(a.hasSameIdentity(as: makeConfig(path: "/qbittorrent")))
        XCTAssertFalse(a.hasSameIdentity(as: makeConfig(username: "root")))
    }

    func testUpsert_editingPasswordUpdatesSameEntry() {
        let original = makeConfig()
        let edited = makeConfig(password: "changed", https: true)
        let result = ServerConfig.upsert(edited, into: [original])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first, edited)
    }

    func testUpsert_differentIdentityAppends() {
        let a = makeConfig()
        let b = makeConfig(host: "other.example.com")
        let result = ServerConfig.upsert(b, into: [a])
        XCTAssertEqual(result, [a, b])
    }
}
