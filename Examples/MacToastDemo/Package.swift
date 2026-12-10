// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MacToastDemo",
    platforms: [
        .macOS(.v13),
    ],
    dependencies: [
        .package(path: "../../"),
    ],
    targets: [
        .executableTarget(
            name: "MacToastDemo",
            dependencies: [
                .product(name: "MacToast", package: "MacToast"),
            ]
        ),
    ]
)
