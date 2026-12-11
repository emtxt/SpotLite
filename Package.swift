// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "SpotLite",
    platforms: [.macOS("27.0")],
    products: [.executable(name: "SpotLite", targets: ["SpotLite"])],
    targets: [
        .target(name: "SpotLiteCore"),
        .executableTarget(name: "SpotLite", dependencies: ["SpotLiteCore"]),
        .testTarget(name: "SpotLiteCoreTests", dependencies: ["SpotLiteCore"]),
        .testTarget(name: "SpotLiteTests", dependencies: ["SpotLite", "SpotLiteCore"])
    ]
)
