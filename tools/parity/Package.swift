// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "parity", platforms: [.macOS(.v15)], dependencies: [.package(path: "../../DietCore")],
  targets: [.executableTarget(name: "parity", dependencies: ["DietCore"], swiftSettings: [.swiftLanguageMode(.v5)])])
