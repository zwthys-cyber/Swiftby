import XCTest
@testable import Orbix

final class AppLockGraceTests: XCTestCase {
    func testImmediateLocksAfterAnyBackgroundStay() {
        XCTAssertTrue(AppLockGrace.immediate.shouldLock(backgroundDuration: 0.1))
        XCTAssertFalse(AppLockGrace.immediate.shouldLock(backgroundDuration: 0))
    }

    func testGracePeriods() {
        XCTAssertFalse(AppLockGrace.oneMinute.shouldLock(backgroundDuration: 59))
        XCTAssertTrue(AppLockGrace.oneMinute.shouldLock(backgroundDuration: 61))
        XCTAssertFalse(AppLockGrace.fiveMinutes.shouldLock(backgroundDuration: 299))
        XCTAssertTrue(AppLockGrace.fiveMinutes.shouldLock(backgroundDuration: 301))
    }
}

final class LibraryMatchCacheTests: XCTestCase {
    func testHitMissAndScopeIsolation() {
        var cache = LibraryMatchCache()
        let now = Date(timeIntervalSince1970: 1_000_000)
        cache.store(scope: "server|user", tmdbID: 42, jellyfinID: "abc", now: now)
        XCTAssertEqual(cache.lookup(scope: "server|user", tmdbID: 42, now: now), "abc")
        XCTAssertNil(cache.lookup(scope: "other|user", tmdbID: 42, now: now))
        XCTAssertNil(cache.lookup(scope: "server|user", tmdbID: 43, now: now))
        XCTAssertNil(cache.lookup(scope: "server|user", tmdbID: 0, now: now))
    }

    func testExpiryAndInvalidate() {
        var cache = LibraryMatchCache()
        let now = Date(timeIntervalSince1970: 1_000_000)
        cache.store(scope: "s", tmdbID: 1, jellyfinID: "x", now: now)
        let stale = now.addingTimeInterval(LibraryMatchCache.timeToLive + 1)
        XCTAssertNil(cache.lookup(scope: "s", tmdbID: 1, now: stale))
        cache.store(scope: "s", tmdbID: 1, jellyfinID: "y", now: now)
        cache.invalidate(scope: "s", tmdbID: 1)
        XCTAssertNil(cache.lookup(scope: "s", tmdbID: 1, now: now))
    }

    func testCodableRoundTrip() throws {
        var cache = LibraryMatchCache()
        cache.store(scope: "s", tmdbID: 7, jellyfinID: "id7",
                    now: Date(timeIntervalSince1970: 123))
        let data = try JSONEncoder().encode(cache)
        XCTAssertEqual(try JSONDecoder().decode(LibraryMatchCache.self, from: data), cache)
    }
}

final class AddressFallbackTests: XCTestCase {
    func testCandidateOrderPrefersLastWorking() {
        XCTAssertEqual(
            AddressFallback.orderedCandidates(primary: "http://lan", backup: "https://wan", preferred: nil),
            ["http://lan", "https://wan"])
        XCTAssertEqual(
            AddressFallback.orderedCandidates(primary: "http://lan", backup: "https://wan", preferred: "https://wan"),
            ["https://wan", "http://lan"])
        XCTAssertEqual(
            AddressFallback.orderedCandidates(primary: "http://lan", backup: "", preferred: "https://stale"),
            ["http://lan"])
        XCTAssertEqual(
            AddressFallback.orderedCandidates(primary: "http://lan", backup: "http://lan", preferred: "http://lan"),
            ["http://lan"])
    }

    func testFallbackOnlyOnNetworkErrors() {
        XCTAssertTrue(AddressFallback.shouldFallback(error: URLError(.cannotConnectToHost), method: "GET"))
        XCTAssertTrue(AddressFallback.shouldFallback(error: URLError(.timedOut), method: "GET"))
        XCTAssertTrue(AddressFallback.shouldFallback(error: URLError(.networkConnectionLost), method: "DELETE"))
        XCTAssertFalse(AddressFallback.shouldFallback(error: URLError(.timedOut), method: "POST"))
        XCTAssertTrue(AddressFallback.shouldFallback(error: URLError(.cannotFindHost), method: "POST"))
        XCTAssertFalse(AddressFallback.shouldFallback(error: URLError(.cancelled), method: "GET"))
        XCTAssertFalse(AddressFallback.shouldFallback(
            error: NSError(domain: "x", code: 401), method: "GET"))
    }

    func testInsecureHTTPDetection() {
        XCTAssertTrue(AddressFallback.isInsecureHTTP("http://192.168.1.10:7878"))
        XCTAssertFalse(AddressFallback.isInsecureHTTP("https://example.com/radarr"))
        XCTAssertFalse(AddressFallback.isInsecureHTTP(nil))
        XCTAssertFalse(AddressFallback.isInsecureHTTP(""))
    }
}

final class BackupAddressConfigTests: XCTestCase {
    func testRadarrCandidates() {
        let config = RadarrConfig(url: "192.168.1.10", backupURL: "https://example.com/radarr", apiKey: "k")
        XCTAssertEqual(config.candidateBaseURLs(preferred: nil),
                       ["http://192.168.1.10:7878", "https://example.com/radarr"])
        XCTAssertEqual(config.candidateBaseURLs(preferred: "https://example.com/radarr"),
                       ["https://example.com/radarr", "http://192.168.1.10:7878"])
        let noBackup = RadarrConfig(url: "192.168.1.10", apiKey: "k")
        XCTAssertEqual(noBackup.candidateBaseURLs(preferred: nil), ["http://192.168.1.10:7878"])
    }

    func testServerConfigBackupEndpoint() {
        let server = ServerConfig(name: "q", host: "192.168.1.10", port: 8081,
                                  username: "admin", password: "secret", https: false,
                                  backupURL: "https://example.com/qb")
        XCTAssertEqual(server.candidateEndpoints.map(\.url),
                       ["http://192.168.1.10:8081", "https://example.com:443/qb"])
        XCTAssertEqual(server.backupEndpoint?.username, "admin")
        let plain = ServerConfig(name: "q", host: "192.168.1.10", port: 8081,
                                 username: "admin", password: "secret", https: false)
        XCTAssertEqual(plain.candidateEndpoints.count, 1)
    }

    func testServerConfigOldArchiveDecodesWithoutBackup() throws {
        let json = """
        {"name":"q","host":"192.168.1.10","port":8081,"username":"admin",        "password":"secret","https":false,"path":"/qb"}
        """
        let decoded = try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.backupURL, "")
        XCTAssertEqual(decoded.path, "/qb")
        let redecoded = try JSONDecoder().decode(
            ServerConfig.self, from: JSONEncoder().encode(decoded))
        XCTAssertEqual(redecoded, decoded)
    }
}

final class PosterURLTests: XCTestCase {
    func testTMDBOriginalRewrittenToSized() {
        let original = URL(string: "https://image.tmdb.org/t/p/original/abc.jpg")
        XCTAssertEqual(PosterURL.sized(original, targetWidth: 500)?.absoluteString,
                       "https://image.tmdb.org/t/p/w500/abc.jpg")
        XCTAssertEqual(PosterURL.sized(original, targetWidth: 185)?.absoluteString,
                       "https://image.tmdb.org/t/p/w185/abc.jpg")
        XCTAssertEqual(PosterURL.sized(original, targetWidth: 420)?.absoluteString,
                       "https://image.tmdb.org/t/p/w500/abc.jpg")
    }

    func testNonTMDBUnchanged() {
        let other = URL(string: "https://example.com/t/p/original/abc.jpg")
        XCTAssertEqual(PosterURL.sized(other, targetWidth: 500), other)
        XCTAssertNil(PosterURL.sized(nil, targetWidth: 500))
    }
}
