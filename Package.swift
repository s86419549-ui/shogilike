// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ShogiLike",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "ShogiLikeEngine", targets: ["ShogiLikeEngine"])
    ],
    targets: [
        .target(
            name: "ShogiLikeEngine",
            dependencies: [],
            path: "Sources/ShogiLikeEngine",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedFramework("JavaScriptCore")
            ]
        ),
        .testTarget(
            name: "ShogiLikeEngineTests",
            dependencies: ["ShogiLikeEngine"],
            path: "Tests/ShogiLikeEngineTests"
        )
    ]
)
