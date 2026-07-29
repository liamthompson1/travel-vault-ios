// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "HXFoundation",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "HXFoundation",
            targets: ["HXFoundation"]
        )
    ],
    dependencies: [],
    targets: [
        .target(
            name: "HXFoundation",
            dependencies: []
        ),
        .testTarget(
            name: "HXFoundationTests",
            dependencies: ["HXFoundation"]
        )
    ]
)
