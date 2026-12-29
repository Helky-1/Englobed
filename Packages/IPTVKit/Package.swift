// swift-tools-version: 6.1

import PackageDescription

/// Couche IPTV (Xtream / M3U) — anti-ban, parsers M3U/XMLTV, client Xtream, catalogue.
let package = Package(
    name: "IPTVKit",
    platforms: [
        .tvOS("26.6"),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "IPTVKit", targets: ["IPTVKit"]),
    ],
    targets: [
        .target(
            name: "IPTVKit",
            linkerSettings: [
                .linkedLibrary("sqlite3"),
            ]
        ),
        .testTarget(name: "IPTVKitTests", dependencies: ["IPTVKit"]),
    ]
)
