// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TriCore",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
        .watchOS(.v11)
    ],
    products: [
        .library(
            name: "TriCore",
            targets: ["TriCore"]
        )
    ],
    dependencies: [
        // Open-source GPX 1.0/1.1 parser & generator (MIT)
        .package(url: "https://github.com/vincentneo/CoreGPX.git", from: "0.9.2")
    ],
    targets: [
        .target(
            name: "TriCore",
            dependencies: [
                .product(name: "CoreGPX", package: "CoreGPX")
            ],
            path: "Sources/TriCore"
        ),
        .testTarget(
            name: "TriCoreTests",
            dependencies: ["TriCore"],
            path: "Tests/TriCoreTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
