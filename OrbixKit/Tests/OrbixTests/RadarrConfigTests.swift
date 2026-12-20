import XCTest
@testable import Orbix

final class RadarrConfigTests: XCTestCase {
    func testNormalizedURL_bareIP_addsHTTPAndDefaultPort() {
        XCTAssertEqual(RadarrConfig.normalizedURL("192.168.1.10"),
                       "http://192.168.1.10:7878")
    }

    func testNormalizedURL_bareHostWithPort_addsHTTP() {
        XCTAssertEqual(RadarrConfig.normalizedURL("192.168.1.10:7878"),
                       "http://192.168.1.10:7878")
    }

    func testNormalizedURL_bareDomain_addsHTTPS() {
        XCTAssertEqual(RadarrConfig.normalizedURL("radarr.example.com"),
                       "https://radarr.example.com")
    }

    func testNormalizedURL_keepsReverseProxyPath() {
        XCTAssertEqual(RadarrConfig.normalizedURL("https://example.com/radarr/"),
                       "https://example.com/radarr")
    }

    func testNormalizedURL_stripsAPIPathAndQuery() {
        XCTAssertEqual(RadarrConfig.normalizedURL("http://nas.local:7878/api/v3?x=1"),
                       "http://nas.local:7878")
    }

    func testNormalizedURL_rejectsInvalid() {
        XCTAssertNil(RadarrConfig.normalizedURL(""))
        XCTAssertNil(RadarrConfig.normalizedURL("ftp://example.com"))
        XCTAssertNil(RadarrConfig.normalizedURL("http://"))
    }

    func testLegacyInit_buildsURL() {
        let config = RadarrConfig(host: "example.test", port: 7878, https: false, apiKey: "k")
        XCTAssertEqual(config.baseURL, "http://example.test:7878")
        XCTAssertTrue(config.isConfigured)
    }
}
