// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "XuanCodeCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "XuanCodeCore",
            targets: ["XuanCodeCore"]
        )
    ],
    targets: [
        .target(
            name: "XuanCodeCore",
            dependencies: [],
            path: "Sources/XuanCodeCore"
        ),
        .testTarget(
            name: "XuanCodeCoreTests",
            dependencies: ["XuanCodeCore"],
            path: "Tests/XuanCodeCoreTests"
        )
    ]
)
