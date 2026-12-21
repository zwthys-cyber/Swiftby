import XCTest
@testable import Orbix

final class FriendlyErrorTests: XCTestCase {
    func testURLErrorTimeoutIsFriendly() {
        let message = FriendlyError.message(for: URLError(.timedOut))
        XCTAssertFalse(message.isEmpty)
        XCTAssertFalse(message.contains("NSURLErrorDomain"))
    }

    func testArrValidationArrayMessage() {
        let data = Data(#"[{"propertyName":"title","errorMessage":"Title is required"}]"#.utf8)
        XCTAssertEqual(FriendlyError.arrServerMessage(from: data), "Title is required")
    }

    func testArrMessageObject() {
        let data = Data(#"{"message":"Movie already exists"}"#.utf8)
        XCTAssertEqual(FriendlyError.arrServerMessage(from: data), "Movie already exists")
    }

    func testArrServerMessageNilForGarbage() {
        XCTAssertNil(FriendlyError.arrServerMessage(from: Data("not json".utf8)))
        XCTAssertNil(FriendlyError.arrServerMessage(from: Data()))
    }
}
