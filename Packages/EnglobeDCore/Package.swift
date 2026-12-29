// swift-tools-version: 6.1

import PackageDescription

/// Logique pure partagée (pairing local, etc.) — testable hors UI tvOS.
let package = Package(
    name: "EnglobeDCore",
    platforms: [
        .tvOS("26.6"),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "EnglobeDCore", targets: ["EnglobeDCore"]),
    ],
    targets: [
        .target(
            name: "EnglobeDCore",
            swiftSettings: [
                // Swift 5 : le compilateur reste en strict concurrency « targeted »
                // (pas le mode complet du langage 6).
                .swiftLanguageMode(.v5),
                .enableExperimentalFeature("StrictConcurrency=targeted"),
            ]
        ),
        .testTarget(name: "EnglobeDCoreTests", dependencies: ["EnglobeDCore"]),
    ]
)
