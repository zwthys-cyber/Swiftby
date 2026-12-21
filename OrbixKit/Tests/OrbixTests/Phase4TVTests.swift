import XCTest
import OrbixTV

final class Phase4TVTests: XCTestCase {
    // OrbixTV 无 tvOS CI；至少保证其跨平台 SwiftUI 代码在 iOS 上可编译，
    // 且面板可构造。tvOS 真机/模拟器验证仍待接入 tvOS target 后进行。
    func testTVPanelConstructs() {
        XCTAssertNotNil(OrbixTVPanel())
    }
}
