// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "StremioKit",
    platforms: [
        .tvOS("26.6"),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "StremioKit", targets: ["StremioKit"]),
    ],
    dependencies: [
        .package(path: "../YouTubeKit"),
    ],
    targets: [
        .target(
            name: "StremioKit",
            dependencies: [.product(name: "YouTubeKit", package: "YouTubeKit")]
        ),
        .testTarget(
            name: "StremioKitTests",
            dependencies: ["StremioKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
