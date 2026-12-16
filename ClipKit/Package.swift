// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClipKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ClipKit", targets: ["ClipKit"])],
    targets: [
        .target(name: "ClipKit"),
        .testTarget(name: "ClipKitTests", dependencies: ["ClipKit"]),
    ]
)
