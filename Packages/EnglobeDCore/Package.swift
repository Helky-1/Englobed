// swift-tools-version: 6.1

import PackageDescription

/// Logique pure partagée (pairing local, etc.) — testable hors UI tvOS.
let package = Package(
    name: "EnglobeDCore",
    platforms: [
        .tvOS(.v18),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "EnglobeDCore", targets: ["EnglobeDCore"]),
    ],
    targets: [
        .target(name: "EnglobeDCore"),
        .testTarget(name: "EnglobeDCoreTests", dependencies: ["EnglobeDCore"]),
    ]
)
