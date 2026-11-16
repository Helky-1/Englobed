// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "StremioKit",
    platforms: [
        .tvOS(.v18),
        .macOS(.v14),
        .iOS(.v18),
    ],
    products: [
        .library(name: "StremioKit", targets: ["StremioKit"]),
    ],
    targets: [
        .target(name: "StremioKit"),
        .testTarget(
            name: "StremioKitTests",
            dependencies: ["StremioKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
