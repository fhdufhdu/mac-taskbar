// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TaskbarCore",
    platforms: [.macOS("27.0")],
    products: [.library(name: "TaskbarCore", targets: ["TaskbarCore"])],
    targets: [
        .target(name: "TaskbarCore"),
        .testTarget(name: "TaskbarCoreTests", dependencies: ["TaskbarCore"]),
    ],
    swiftLanguageModes: [.v6]
)
