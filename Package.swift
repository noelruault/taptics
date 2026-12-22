// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "taptics",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TapticsCore"),
        .executableTarget(name: "taptics", dependencies: ["TapticsCore"]),
        .testTarget(name: "TapticsCoreTests", dependencies: ["TapticsCore"]),
    ],
    swiftLanguageModes: [.v6]
)
