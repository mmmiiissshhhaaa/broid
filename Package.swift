// swift-tools-version: 6.0
// Only for running the tests; the app itself is built by Broid.xcodeproj.
import PackageDescription

let package = Package(
    name: "Broid",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "BroidCore", path: "Sources/Core"),
        .testTarget(name: "CoreTests", dependencies: ["BroidCore"], path: "Tests/CoreTests"),
    ],
    swiftLanguageModes: [.v5]
)
