// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "OrbixKit",
    platforms: [.iOS(.v17), .tvOS(.v17)],
    products: [
        .library(name: "Orbix", targets: ["Orbix"]),
        .library(name: "OrbixTV", targets: ["OrbixTV"])
    ],
    targets: [
        .target(name: "Orbix"),
        // tvOS 只读面板：独立 target，只用跨平台 SwiftUI/Foundation，
        // 不给 iOS 专属的 Orbix target 加平台守卫。
        .target(name: "OrbixTV"),
        .testTarget(name: "OrbixTests", dependencies: ["Orbix"])
    ]
)
