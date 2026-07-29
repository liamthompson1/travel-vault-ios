// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "HXNetworking",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "HXNetworking",
            targets: ["HXNetworking"]
        )
    ],
    targets: [
        .target(
            name: "HXNetworking"
        ),
        .testTarget(
            name: "HXNetworkingTests",
            dependencies: ["HXNetworking"]
        ),
    ]
)
