import XCTest
@testable import Orbix

final class Phase4NotificationTests: XCTestCase {
    func testTracker_firstRunSeedsWithoutNotifying() {
        var tracker = CompletionTracker()
        let fresh = tracker.diff(current: [(id: "a", name: "A"), (id: "b", name: "B")])
        XCTAssertTrue(fresh.isEmpty)
        XCTAssertTrue(tracker.isSeeded)
    }

    func testTracker_reportsOnlyNewCompletions() {
        var tracker = CompletionTracker()
        _ = tracker.diff(current: [(id: "a", name: "A")])
        let fresh = tracker.diff(current: [(id: "a", name: "A"), (id: "b", name: "B")])
        XCTAssertEqual(fresh.map(\.id), ["b"])
        // 再次检查无新增
        XCTAssertTrue(tracker.diff(current: [(id: "a", name: "A"), (id: "b", name: "B")]).isEmpty)
    }

    func testTracker_deletedThenRedownloadedNotifiesAgain() {
        var tracker = CompletionTracker()
        _ = tracker.diff(current: [(id: "a", name: "A")])
        _ = tracker.diff(current: [])
        XCTAssertEqual(tracker.diff(current: [(id: "a", name: "A")]).map(\.id), ["a"])
    }

    func testTracker_codableRoundtrip() throws {
        var tracker = CompletionTracker()
        _ = tracker.diff(current: [(id: "a", name: "A")])
        let data = try JSONEncoder().encode(tracker)
        let decoded = try JSONDecoder().decode(CompletionTracker.self, from: data)
        XCTAssertEqual(decoded, tracker)
    }

    func testNewlyCompleted_firstLoadSeedsOnly() {
        XCTAssertTrue(CompletionTracker.newlyCompleted(previous: nil, current: ["a"]).isEmpty)
        XCTAssertEqual(
            CompletionTracker.newlyCompleted(previous: ["a"], current: ["a", "b"]),
            ["b"]
        )
        XCTAssertTrue(CompletionTracker.newlyCompleted(previous: ["a", "b"], current: ["a"]).isEmpty)
    }

    func testNotificationBody() {
        XCTAssertNil(CompletionNotificationStore.notificationBody(names: []))
        XCTAssertEqual(CompletionNotificationStore.notificationBody(names: ["电影A"]), "电影A")
        let body = CompletionNotificationStore.notificationBody(names: ["电影A", "电影B", "电影C"])
        XCTAssertTrue(body?.contains("电影A") == true)
        XCTAssertTrue(body?.contains("3") == true)
    }

    func testRadarrQueueProgressAndLabels() throws {
        let json = """
        {"records":[{"id":1,"movieId":2,"title":"Movie.2026.1080p","size":1000,"sizeleft":250,
        "timeleft":"00:10:00","status":"downloading","trackedDownloadState":"downloading",
        "movie":{"title":"电影","year":2026}}],"totalRecords":1}
        """
        let page = try JSONDecoder().decode(RadarrQueuePage.self, from: Data(json.utf8))
        XCTAssertEqual(page.records[0].displayTitle, "电影")
        XCTAssertEqual(page.records[0].progress, 0.75, accuracy: 0.001)
        XCTAssertFalse(page.records[0].statusLabel.isEmpty)
    }

    func testRadarrHistoryDecoding() throws {
        let json = """
        {"records":[{"id":9,"movieId":2,"sourceTitle":"Movie.2026","date":"2026-12-21T01:00:00.000Z",
        "eventType":"downloadFolderImported","movie":{"title":"电影","year":2026}}],"totalRecords":1}
        """
        let page = try JSONDecoder().decode(RadarrHistoryPage.self, from: Data(json.utf8))
        XCTAssertEqual(page.records[0].eventType, "downloadFolderImported")
        XCTAssertEqual(page.records[0].displayTitle, "电影")
        XCTAssertNotNil(page.records[0].dateValue)
    }
}
