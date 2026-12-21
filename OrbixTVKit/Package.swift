// swift-tools-version: 5.9
import PackageDescription
// tvOS Orbix 独立包：与 OrbixKit 分开，避免给 iOS 专属的 Orbix target
// 加平台守卫，也避免改变 OrbixKit 的 scheme（CI 依赖 -scheme OrbixKit）。
// 接入方式：在 Xcode 中把本包加到 tvOS target，tab 中放 OrbixTVPanel()。
let package = Package(
    name: "OrbixTVKit",
    platforms: [.iOS(.v17), .tvOS(.v17)],
    products: [.library(name: "OrbixTV", targets: ["OrbixTV"])],
    targets: [.target(name: "OrbixTV")]
)
