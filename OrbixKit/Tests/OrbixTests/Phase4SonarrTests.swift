import XCTest
@testable import Orbix

final class Phase4SonarrTests: XCTestCase {
    private func decodeSeries() throws -> SonarrSeries {
        let json = """
        {"id":0,"title":"示例剧","year":2026,"tvdbId":12345,"tmdbId":678,"overview":"简介",
         "remotePoster":"https://example.com/p.jpg","genres":["Drama"],"status":"continuing",
         "network":"HBO","runtime":55,"monitored":false,
         "seasons":[{"seasonNumber":1,"monitored":true,
                     "statistics":{"episodeFileCount":3,"episodeCount":8}}],
         "ratings":{"value":8.5,"votes":100},"ended":false}
        """
        return try JSONDecoder().decode(SonarrSeries.self, from: Data(json.utf8))
    }

    func testSeriesDecoding_lookupShape() throws {
        let series = try decodeSeries()
        XCTAssertEqual(series.tvdbId, 12345)
        XCTAssertFalse(series.isInLibrary)
        XCTAssertEqual(series.posterURL, "https://example.com/p.jpg")
        XCTAssertEqual(series.seasons?.first?.episodeFileCount, 3)
        XCTAssertFalse(series.statusLabel.isEmpty)
    }

    func testAddPayload_monitorAll() throws {
        let series = try decodeSeries()
        let payload = SonarrApi.makeAddPayload(series: series, qualityProfileId: 4,
                                               rootFolderPath: "/tv", monitorMode: .all)
        XCTAssertEqual(payload["tvdbId"] as? Int, 12345)
        XCTAssertEqual(payload["qualityProfileId"] as? Int, 4)
        XCTAssertEqual(payload["rootFolderPath"] as? String, "/tv")
        XCTAssertEqual(payload["monitored"] as? Bool, true)
        XCTAssertEqual(payload["seasonFolder"] as? Bool, true)
        let options = payload["addOptions"] as? [String: Any]
        XCTAssertEqual(options?["monitor"] as? String, "all")
        XCTAssertEqual(options?["searchForMissingEpisodes"] as? Bool, false)
        let seasons = payload["seasons"] as? [[String: Any]]
        XCTAssertEqual(seasons?.first?["seasonNumber"] as? Int, 1)
        XCTAssertEqual(seasons?.first?["monitored"] as? Bool, true)
    }

    func testAddPayload_monitorNone() throws {
        let series = try decodeSeries()
        let payload = SonarrApi.makeAddPayload(series: series, qualityProfileId: 1,
                                               rootFolderPath: "/tv", monitorMode: .none)
        XCTAssertEqual(payload["monitored"] as? Bool, false)
        let seasons = payload["seasons"] as? [[String: Any]]
        XCTAssertEqual(seasons?.first?["monitored"] as? Bool, false)
    }

    func testEpisodeGrouping() {
        func ep(_ id: Int, _ season: Int, _ number: Int) -> SonarrEpisode {
            SonarrEpisode(id: id, seriesId: 1, seasonNumber: season, episodeNumber: number,
                          title: "E\(number)", airDateUtc: nil, hasFile: false,
                          monitored: true, overview: nil)
        }
        let grouped = SonarrEpisode.groupedBySeason([ep(3, 2, 1), ep(2, 1, 2), ep(1, 1, 1), ep(4, 0, 1)])
        XCTAssertEqual(grouped.map(\.season), [0, 1, 2])
        XCTAssertEqual(grouped[1].episodes.map(\.episodeNumber), [1, 2])
        XCTAssertEqual(ep(1, 1, 2).displayTitle, "S01E02 · E2")
    }

    func testMatchesSeries_tvdbAndTmdb() {
        XCTAssertTrue(LibraryBridge.matchesSeries(tvdbID: 123, tmdbID: 0,
                                                  providers: ["Tvdb": "123"]))
        XCTAssertTrue(LibraryBridge.matchesSeries(tvdbID: 0, tmdbID: 456,
                                                  providers: ["Tmdb": "456"]))
        XCTAssertFalse(LibraryBridge.matchesSeries(tvdbID: 123, tmdbID: 456,
                                                   providers: ["Tvdb": "999", "Tmdb": "888"]))
        XCTAssertFalse(LibraryBridge.matchesSeries(tvdbID: 123, tmdbID: 456, providers: nil))
    }

    func testLibraryMatchCache_seriesKeyIsolatedFromMovie() {
        var cache = LibraryMatchCache()
        cache.store(scope: "s", tmdbID: 123, jellyfinID: "movie-id")
        cache.storeSeries(scope: "s", tvdbID: 123, jellyfinID: "series-id")
        XCTAssertEqual(cache.lookup(scope: "s", tmdbID: 123), "movie-id")
        XCTAssertEqual(cache.lookupSeries(scope: "s", tvdbID: 123), "series-id")
        cache.invalidateSeries(scope: "s", tvdbID: 123)
        XCTAssertNil(cache.lookupSeries(scope: "s", tvdbID: 123))
        XCTAssertEqual(cache.lookup(scope: "s", tmdbID: 123), "movie-id")
    }

    func testSonarrQueueDecoding() throws {
        let json = """
        {"records":[{"id":1,"seriesId":2,"episodeId":3,"title":"Show.S01E02","size":1000,
        "sizeleft":500,"timeleft":"00:05:00","status":"downloading",
        "series":{"title":"示例剧"},"episode":{"seasonNumber":1,"episodeNumber":2,"title":"第二集"}}],
        "totalRecords":1}
        """
        let page = try JSONDecoder().decode(SonarrQueuePage.self, from: Data(json.utf8))
        XCTAssertEqual(page.records[0].progress, 0.5, accuracy: 0.001)
        XCTAssertTrue(page.records[0].displayTitle.contains("S01E02"))
    }

    func testMutatedMoviePayload_keepsOtherFields() {
        let object: [String: Any] = ["id": 7, "title": "电影", "path": "/movies/x",
                                     "qualityProfileId": 1, "monitored": true]
        let payload = RadarrApi.mutatedMoviePayload(object, qualityProfileId: 8, monitored: false)
        XCTAssertEqual(payload["qualityProfileId"] as? Int, 8)
        XCTAssertEqual(payload["monitored"] as? Bool, false)
        XCTAssertEqual(payload["path"] as? String, "/movies/x")
        XCTAssertEqual(payload["title"] as? String, "电影")
    }

    func testFormatTimeLeft() {
        XCTAssertTrue(RadarrQueueHistoryView.formatTimeLeft("00:12:34").contains("12"))
        XCTAssertTrue(RadarrQueueHistoryView.formatTimeLeft("02:03:04").contains("2"))
        XCTAssertEqual(RadarrQueueHistoryView.formatTimeLeft("bad"), "bad")
    }
}
