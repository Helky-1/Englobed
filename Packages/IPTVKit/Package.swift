// swift-tools-version: 6.1

import PackageDescription

/// Couche IPTV (Xtream / M3U) — anti-ban, parser M3U, client Xtream. Grille TV après E2E Stremio.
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
