// swift-tools-version: 6.1

import PackageDescription

/// YouTube link parsing and stream resolution for EnglobeD.
/// The package deliberately has no SwiftUI or player dependency.
let package = Package(
    name: "YouTubeKit",
    platforms: [
        .tvOS("26.6"),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "YouTubeKit", targets: ["YouTubeKit"]),
    ],
    targets: [
        .target(name: "YouTubeKit"),
        .testTarget(
            name: "YouTubeKitTests",
            dependencies: ["YouTubeKit"]
        ),
    ]
)
