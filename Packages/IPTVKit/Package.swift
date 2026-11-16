// swift-tools-version: 6.1

import PackageDescription

/// Couche IPTV (Xtream / M3U) — scaffold + anti-ban (annexe B.3). UI branchée après validation Stremio.
let package = Package(
    name: "IPTVKit",
    platforms: [
        .tvOS(.v18),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "IPTVKit", targets: ["IPTVKit"]),
    ],
    targets: [
        .target(name: "IPTVKit"),
        .testTarget(name: "IPTVKitTests", dependencies: ["IPTVKit"]),
    ]
)
