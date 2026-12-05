// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MirrorCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "MirrorCore", targets: ["MirrorCore"])
    ],
    targets: [
        .target(
            name: "MirrorCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "MirrorCoreTests",
            dependencies: ["MirrorCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
