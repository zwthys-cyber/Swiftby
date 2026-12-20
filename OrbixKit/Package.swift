// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "OrbixKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "Orbix", targets: ["Orbix"])],
    targets: [.target(name: "Orbix"), .testTarget(name: "OrbixTests", dependencies: ["Orbix"])]
)
