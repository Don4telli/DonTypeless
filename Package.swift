// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DonTypeless",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "DonTypeless", targets: ["DonTypeless"])],
    targets: [
        .executableTarget(
            name: "DonTypeless",
            path: "Sources/DonTypeless",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(name: "DonTypelessTests", dependencies: ["DonTypeless"])
    ]
)
