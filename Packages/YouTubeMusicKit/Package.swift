// swift-tools-version: 6.1

import PackageDescription

/// YouTube Music browsing (guest mode) for EnglobeD.
/// InnerTube `WEB_REMIX` client against music.youtube.com — no OAuth, no account.
/// The package deliberately has no SwiftUI or player dependency; stream resolution
/// stays in YouTubeKit (`YouTubeResolver`), which a song reuses through its video ID.
let package = Package(
    name: "YouTubeMusicKit",
    platforms: [
        .tvOS("26.6"),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "YouTubeMusicKit", targets: ["YouTubeMusicKit"]),
    ],
    dependencies: [
        .package(path: "../YouTubeKit"),
    ],
    targets: [
        .target(
            name: "YouTubeMusicKit",
            dependencies: [.product(name: "YouTubeKit", package: "YouTubeKit")]
        ),
        .testTarget(
            name: "YouTubeMusicKitTests",
            dependencies: ["YouTubeMusicKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
