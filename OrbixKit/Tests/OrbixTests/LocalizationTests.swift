import XCTest
@testable import Orbix

final class LocalizationTests: XCTestCase {
    /// Localizable.xcstrings 必须被 SwiftPM 处理进 Orbix 资源包，
    /// 且 zh-Hans / en 两套译文都可查到（Phase 5 #17）。
    func testResourceBundle_containsChineseAndEnglish() throws {
        let bundle = OrbixStrings.bundle
        let zhPath = try XCTUnwrap(bundle.path(forResource: "zh-Hans", ofType: "lproj"))
        let enPath = try XCTUnwrap(bundle.path(forResource: "en", ofType: "lproj"))
        let zh = try XCTUnwrap(Bundle(path: zhPath))
        let en = try XCTUnwrap(Bundle(path: enPath))
        XCTAssertEqual(zh.localizedString(forKey: "设置", value: nil, table: nil), "设置")
        XCTAssertEqual(en.localizedString(forKey: "设置", value: nil, table: nil), "Settings")
        XCTAssertEqual(en.localizedString(forKey: "发现", value: nil, table: nil), "Discover")
        XCTAssertEqual(en.localizedString(forKey: "下载完成", value: nil, table: nil), "Download completed")
    }
}
