// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "HEHAAnalytics",
    platforms: [.iOS(.v18)],
    products: [
        .library(
            name: "HEHAAnalytics",
            targets: ["HEHAAnalytics"]
        ),
    ],
    dependencies: [
        .package(path: "../Orion"),
        .package(path: "../HXFoundation"),
    ],
    targets: [
        .target(
            name: "HEHAAnalytics",
            dependencies: [
                .product(name: "Orion", package: "Orion"),
                .product(name: "HXFoundation", package: "HXFoundation"),
            ]
        ),
        .testTarget(
            name: "HEHAAnalyticsTests",
            dependencies: ["HEHAAnalytics"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
