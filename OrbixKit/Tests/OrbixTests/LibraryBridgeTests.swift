import XCTest
@testable import Orbix

final class LibraryBridgeTests: XCTestCase {
    func testOnlyPositiveTMDBIdentifiersMatch() {
        XCTAssertTrue(LibraryBridge.matches(tmdbID: 42, providers: ["Tmdb": "42"]))
        XCTAssertTrue(LibraryBridge.matches(tmdbID: 42, providers: ["TMDB": "42"]))
        XCTAssertFalse(LibraryBridge.matches(tmdbID: 42, providers: ["Imdb": "42"]))
        XCTAssertFalse(LibraryBridge.matches(tmdbID: 42, providers: ["Tmdb": "420"]))
        XCTAssertFalse(LibraryBridge.matches(tmdbID: 0, providers: ["Tmdb": "0"]))
        XCTAssertFalse(LibraryBridge.matches(tmdbID: 42, providers: nil))
    }
}
