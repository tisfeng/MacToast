// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MacToast",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "MacToast",
            targets: ["MacToast"]
        ),
    ],
    targets: [
        .target(
            name: "MacToast"
        ),
        .testTarget(
            name: "MacToastTests",
            dependencies: ["MacToast"]
        ),
    ]
)
