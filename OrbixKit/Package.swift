// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "OrbixKit",
    defaultLocalization: "zh-Hans",
    // tvOS 声明为 OrbixTVKit 独立包做准备；Orbix target 本身仍是 iOS 专属
    // （大量 UIKit API），电视端面板在仓库根目录 OrbixTVKit/。
    platforms: [.iOS(.v17), .tvOS(.v17)],
    products: [.library(name: "Orbix", targets: ["Orbix"])],
    dependencies: [
        // 仅供测试 target 编译验证 OrbixTV 跨平台代码，App 不链接它
        .package(path: "../OrbixTVKit")
    ],
    targets: [
        .target(name: "Orbix", resources: [.process("Resources")]),
        .testTarget(name: "OrbixTests", dependencies: [
            "Orbix",
            .product(name: "OrbixTV", package: "OrbixTVKit")
        ])
    ]
)
