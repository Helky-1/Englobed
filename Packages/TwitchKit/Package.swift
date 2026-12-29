// swift-tools-version: 6.1

import PackageDescription

/// Twitch Helix + Device Flow + HLS proxies / Usher + IRC chat (tvOS).
let package = Package(
    name: "TwitchKit",
    platforms: [
        .tvOS("26.6"),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "TwitchKit", targets: ["TwitchKit"]),
    ],
    targets: [
        .target(name: "TwitchKit"),
        .testTarget(
            name: "TwitchKitTests",
            dependencies: ["TwitchKit"]
        ),
    ]
)
