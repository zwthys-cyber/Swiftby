import XCTest
@testable import Orbix

final class Phase4ProwlarrTests: XCTestCase {
    func testProwlarrConfig_bareIP_addsDefaultPort9696() {
        let config = ArrInstanceConfig(service: .prowlarr, url: "192.168.1.10", apiKey: "k")
        XCTAssertEqual(config.baseURL, "http://192.168.1.10:9696")
        XCTAssertTrue(config.isConfigured)
    }

    func testSonarrConfig_bareIP_addsDefaultPort8989() {
        let config = ArrInstanceConfig(service: .sonarr, url: "192.168.1.10", apiKey: "k")
        XCTAssertEqual(config.baseURL, "http://192.168.1.10:8989")
    }

    func testNormalizedURL_stripsAPIV1() {
        XCTAssertEqual(RadarrConfig.normalizedURL("http://nas.local:9696/api/v1", defaultPort: 9696),
                       "http://nas.local:9696")
        XCTAssertEqual(RadarrConfig.normalizedURL("https://example.com/prowlarr/api/v1/", defaultPort: 9696),
                       "https://example.com/prowlarr")
    }

    func testConfig_notConfiguredWithoutKey() {
        XCTAssertFalse(ArrInstanceConfig(service: .prowlarr, url: "192.168.1.10").isConfigured)
        XCTAssertFalse(ArrInstanceConfig(service: .prowlarr, apiKey: "k").isConfigured)
    }

    func testSearchCategoryIDs() {
        XCTAssertEqual(ProwlarrSearchCategory.all.categoryIDs, [2000, 5000])
        XCTAssertEqual(ProwlarrSearchCategory.movies.categoryIDs, [2000])
        XCTAssertEqual(ProwlarrSearchCategory.tv.categoryIDs, [5000])
    }

    private func release(guid: String, seeders: Int?, hash: String?,
                         magnet: String? = nil, download: String? = nil,
                         protocolName: String? = "torrent") -> ProwlarrRelease {
        ProwlarrRelease(guid: guid, title: guid, size: 1024, seeders: seeders, leechers: 1,
                        indexer: "idx", indexerId: 1, publishDate: "2026-12-20T10:00:00Z",
                        downloadUrl: download, magnetUrl: magnet, infoHash: hash,
                        infoUrl: nil, protocolName: protocolName)
    }

    func testDownloadLink_prefersMagnetThenDownloadThenHash() {
        XCTAssertEqual(release(guid: "a", seeders: 1, hash: "ABC",
                               magnet: "magnet:?xt=urn:btih:ABC",
                               download: "https://x/y.torrent").downloadLink,
                       "magnet:?xt=urn:btih:ABC")
        XCTAssertEqual(release(guid: "b", seeders: 1, hash: "ABC",
                               download: "https://x/y.torrent").downloadLink,
                       "https://x/y.torrent")
        XCTAssertEqual(release(guid: "c", seeders: 1, hash: "ABC").downloadLink,
                       "magnet:?xt=urn:btih:ABC")
        XCTAssertNil(release(guid: "d", seeders: 1, hash: nil).downloadLink)
    }

    func testSortedAndDeduped_seedersDesc_dedupeByHash_dropsUsenetAndLinkless() {
        let items = [
            release(guid: "low", seeders: 2, hash: "aaa"),
            release(guid: "high", seeders: 50, hash: "bbb"),
            release(guid: "dupe", seeders: 10, hash: "BBB"),
            release(guid: "usenet", seeders: 99, hash: "ccc", protocolName: "usenet"),
            release(guid: "nolink", seeders: 99, hash: nil)
        ]
        let result = ProwlarrRelease.sortedAndDeduped(items)
        XCTAssertEqual(result.map(\.guid), ["high", "low"])
    }

    func testReleaseDecoding_prowlarrShape() throws {
        let json = """
        [{"guid":"g1","title":"Movie 2026 1080p","size":2147483648,"seeders":42,"leechers":3,
          "indexer":"YTS","indexerId":7,"publishDate":"2026-12-20T10:00:00.000Z",
          "downloadUrl":"http://nas:9696/7/download?apikey=x","magnetUrl":null,
          "infoHash":"ABCDEF","infoUrl":"https://example.com/t","protocol":"torrent",
          "categories":[{"id":2000,"name":"Movies"}]}]
        """
        let decoded = try JSONDecoder().decode([ProwlarrRelease].self, from: Data(json.utf8))
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded[0].indexer, "YTS")
        XCTAssertEqual(decoded[0].seeders, 42)
        XCTAssertTrue(decoded[0].isTorrent)
        XCTAssertNotNil(decoded[0].publishDateValue)
    }
}
