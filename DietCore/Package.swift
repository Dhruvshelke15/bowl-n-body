// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DietCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "DietCore", targets: ["DietCore"])],
    targets: [
        // The planner is about 100 times slower without this, which makes debug builds feel stuck
        .target(name: "DietCore", swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        .testTarget(name: "DietCoreTests", dependencies: ["DietCore"]),
    ]
)
