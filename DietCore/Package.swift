// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DietCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "DietCore", targets: ["DietCore"])],
    targets: [
        .target(name: "DietCore"),
        .testTarget(name: "DietCoreTests", dependencies: ["DietCore"]),
    ]
)
