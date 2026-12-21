// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GrammaireCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "GrammaireCore",
            targets: ["GrammaireCore"]
        ),
        .executable(
            name: "GrammaireValidator",
            targets: ["GrammaireValidator"]
        ),
        .executable(
            name: "GrammairePreview",
            targets: ["GrammairePreview"]
        )
    ],
    targets: [
        .target(
            name: "GrammaireCore",
            path: "Sources/GrammaireCore"
        ),
        .executableTarget(
            name: "GrammaireValidator",
            dependencies: ["GrammaireCore"],
            path: "Sources/GrammaireValidator"
        ),
        .executableTarget(
            name: "GrammairePreview",
            dependencies: ["GrammaireCore"],
            path: "GrammaireActive/App",
            exclude: ["Info.plist", "Assets.xcassets"],
            resources: [
                .copy("Resources")
            ],
            swiftSettings: [.define("MAC_PREVIEW")]
        ),
        .testTarget(
            name: "GrammaireCoreTests",
            dependencies: ["GrammaireCore"],
            path: "Tests/GrammaireCoreTests"
        )
    ]
)
