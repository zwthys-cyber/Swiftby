import XCTest
@testable import Orbix

final class BazarrSubtitlesTests: XCTestCase {
    func testConnectionRejectsEmbeddedCredentialsAndAmbiguousEndpoints() throws {
        for address in ["file:///tmp", "https://name:pass@example.com", "https://host/?apikey=key", "host:6767"] {
            XCTAssertThrowsError(try BazarrSubtitles(address: address, key: "test"))
        }
        XCTAssertThrowsError(try BazarrSubtitles(address: "https://host", key: " "))
        let config = try BazarrSubtitles(address: "https://host/bazarr/", key: "test")
        XCTAssertEqual(config.address, "https://host/bazarr")
    }

    func testServerResponseAndDownloadFields() throws {
        let data = Data(#"{"data":[{"provider":"subhd","language":"zh","release_info":["Example"],"score":97,"subtitle":"opaque+token","hearing_impaired":"False","forced":"True","original_format":"False"}]}"#.utf8)
        let result = try JSONDecoder().decode(BazarrSubtitles.Matches.self, from: data)
        XCTAssertEqual(result.data.first?.hi, "False")
        XCTAssertEqual(result.data.first?.forced, "True")
        XCTAssertEqual(result.data.first?.subtitle, "opaque+token")
        let page = try JSONDecoder().decode(BazarrSubtitles.Page.self, from: Data(#"{"data":[],"total":0}"#.utf8))
        XCTAssertEqual(page.total, 0)
    }
}
