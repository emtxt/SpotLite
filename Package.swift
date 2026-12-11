// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "SpotLite",
    platforms: [.macOS("27.0")],
    products: [.executable(name: "SpotLite", targets: ["SpotLite"])],
    dependencies: [
        .package(url: "https://github.com/nicklockwood/Expression.git", .upToNextMinor(from: "0.13.9"))
    ],
    targets: [
        .target(name: "SpotLiteCore", dependencies: [.product(name: "Expression", package: "Expression")]),
        .executableTarget(name: "SpotLite", dependencies: ["SpotLiteCore"]),
        .testTarget(name: "SpotLiteCoreTests", dependencies: ["SpotLiteCore"]),
        .testTarget(name: "SpotLiteTests", dependencies: ["SpotLite", "SpotLiteCore"])
    ]
)
