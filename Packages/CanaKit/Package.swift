// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CanaKit",
    platforms: [.iOS(.v18), .macOS(.v15), .watchOS(.v11)],
    products: [
        .library(name: "CanaKit", targets: ["CanaKit"])
    ],
    targets: [
        .target(name: "CanaKit"),
        .testTarget(name: "CanaKitTests", dependencies: ["CanaKit"]),
    ]
)
