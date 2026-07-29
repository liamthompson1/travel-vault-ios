// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Orion",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "Orion",
            targets: ["Orion"]
        )
    ],
    dependencies: [
        .package(path: "../HXFoundation"),
        .package(path: "../HXNetworking"),
        .package(url: "https://github.com/Flight-School/AnyCodable.git", exact: "0.6.7")
    ],
    targets: [
        .target(
            name: "Orion",
            dependencies: [
                .product(name: "HXFoundation", package: "HXFoundation"),
                .product(name: "HXNetworking", package: "HXNetworking"),
                .product(name: "AnyCodable", package: "AnyCodable")
            ]
        ),
        .testTarget(
            name: "OrionTests",
            dependencies: ["Orion"]
        )
    ]
)
