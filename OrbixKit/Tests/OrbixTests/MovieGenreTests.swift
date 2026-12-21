import XCTest
@testable import Orbix

final class MovieGenreTests: XCTestCase {
    private func movie(genres: [String]?) throws -> RadarrMovie {
        var json: [String: Any] = ["title": "Film", "year": 2026, "tmdbId": 1]
        if let genres { json["genres"] = genres }
        return try JSONDecoder().decode(RadarrMovie.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testEnglishAndChineseGenresAreRecognized() throws {
        XCTAssertTrue(MovieGenre.action.matches(try movie(genres: ["Action", "Drama"])))
        XCTAssertTrue(MovieGenre.action.matches(try movie(genres: ["动作片"])))
        XCTAssertFalse(MovieGenre.comedy.matches(try movie(genres: ["Action", "Drama"])))
    }

    func testScienceFictionAliasesAreRecognized() throws {
        for name in ["Science Fiction", "Sci-Fi", "Science-Fiction", "科幻片"] {
            XCTAssertTrue(MovieGenre.scienceFiction.matches(try movie(genres: [name])), name)
        }
    }

    func testAllTypesKeepsMoviesWithoutGenreMetadata() throws {
        XCTAssertTrue(MovieGenre.all.matches(try movie(genres: nil)))
        XCTAssertFalse(MovieGenre.action.matches(try movie(genres: nil)))
    }

    func testGenreLabelsAreLocalizedWithoutDiscardingUnknownValues() {
        // title 随系统语言本地化，这里只断言映射关系不断言具体语言文案
        XCTAssertEqual(MovieGenre.localizedName("Action"), MovieGenre.action.title)
        XCTAssertEqual(MovieGenre.localizedName("Science Fiction"), MovieGenre.scienceFiction.title)
        XCTAssertEqual(MovieGenre.localizedName("Documentary"), MovieGenre.documentary.title)
        XCTAssertFalse(MovieGenre.action.title.isEmpty)
        XCTAssertEqual(MovieGenre.localizedName("Unusual source genre"), "Unusual source genre")
    }
}
