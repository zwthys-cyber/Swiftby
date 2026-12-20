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
}
