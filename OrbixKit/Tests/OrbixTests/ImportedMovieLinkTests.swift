import XCTest
@testable import Orbix

final class ImportedMovieLinkTests: XCTestCase {
    private let torrentHash = String(repeating: "a", count: 40)
    private let path = "/media/movies/Example (2010)/Example.mkv"

    func testOnlyExactImportAndCurrentFileMatch() throws {
        let json = """
        {"totalRecords":2,"records":[
            {"movieId":12,"downloadId":"\(torrentHash.uppercased())","eventType":"downloadFolderImported",
             "data":{"fileId":"23","importedPath":"\(path)"}},
            {"movieId":12,"downloadId":"\(torrentHash)","eventType":"grabbed","data":{}}
        ]}
        """
        let page = try JSONDecoder().decode(ImportedMovieLink.Page.self, from: Data(json.utf8))
        let link = try ImportedMovieLink.resolve(page.records, hash: torrentHash)
        XCTAssertTrue(link.matches(.init(id: 12, movieFile: .init(id: 23, path: path))))
        XCTAssertFalse(link.matches(.init(id: 12, movieFile: .init(id: 24, path: path))))
        XCTAssertFalse(link.matches(.init(id: 13, movieFile: .init(id: 23, path: path))))
        XCTAssertFalse(link.matches(.init(id: 12, movieFile: .init(id: 23, path: "/other"))))
        XCTAssertFalse(link.matches(.init(id: 12, movieFile: nil)))
        XCTAssertThrowsError(try ImportedMovieLink.resolve(page.records, hash: String(repeating: "b", count: 40)))
        XCTAssertThrowsError(try ImportedMovieLink.resolve(page.records + page.records, hash: torrentHash))
        XCTAssertThrowsError(try ImportedMovieLink.resolve([page.records[1]], hash: torrentHash))
    }
}
