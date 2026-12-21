import XCTest
@testable import Orbix

final class RejectionTranslationTests: XCTestCase {
    func testTranslate_qualityNotInProfile() {
        XCTAssertEqual(
            RadarrRejectionTranslator.translate("Bluray-1080p is not wanted in profile", locale: Locale(identifier: "zh-Hans")),
            "质量配置不接受 Bluray-1080p"
        )
    }

    func testTranslate_tooBig() {
        XCTAssertEqual(
            RadarrRejectionTranslator.translate("30.7 GB is too big, maximum size is 25.0 GB (Settings->Indexers->Maximum Size)", locale: Locale(identifier: "zh-Hans")),
            "体积 30.7 GB 超过上限 25.0 GB"
        )
    }

    func testTranslate_tooSmall() {
        XCTAssertEqual(
            RadarrRejectionTranslator.translate("3.2 GB is smaller than minimum allowed 4.3 GB (for Inception)", locale: Locale(identifier: "zh-Hans")),
            "体积 3.2 GB 小于最低要求 4.3 GB"
        )
    }

    func testTranslate_seeders() {
        XCTAssertEqual(
            RadarrRejectionTranslator.translate("Not enough seeders: 0. Minimum seeders: 1", locale: Locale(identifier: "zh-Hans")),
            "做种数不足：0（至少需要 1）"
        )
    }

    func testTranslate_language() {
        XCTAssertEqual(
            RadarrRejectionTranslator.translate("Original Language (English) is wanted, but found French", locale: Locale(identifier: "zh-Hans")),
            "需要原语言（英语），但该资源是法语"
        )
    }

    func testTranslate_unknownPassesThrough() {
        XCTAssertEqual(
            RadarrRejectionTranslator.translate("Some brand new reason", locale: Locale(identifier: "zh-Hans")),
            "Some brand new reason"
        )
    }

    func testTranslate_englishLocaleKeepsOriginal() {
        XCTAssertEqual(
            RadarrRejectionTranslator.translate("Bluray-1080p is not wanted in profile",
                                                locale: Locale(identifier: "en")),
            "Bluray-1080p is not wanted in profile"
        )
    }
}
