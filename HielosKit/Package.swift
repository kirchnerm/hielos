// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HielosKit",
    defaultLocalization: "de",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HielosKit", targets: ["HielosKit"]),
    ],
    targets: [
        .target(name: "HielosKit"),
        .testTarget(
            name: "HielosKitTests",
            dependencies: ["HielosKit"],
            resources: [.copy("Resources/schedule.json")]
        ),
    ]
)
