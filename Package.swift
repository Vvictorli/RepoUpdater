// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RepoUpdater",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "RepoUpdater", targets: ["RepoUpdater"])
    ],
    targets: [
        .executableTarget(
            name: "RepoUpdater",
            path: "Sources/RepoUpdater"
        ),
        .testTarget(
            name: "RepoUpdaterTests",
            dependencies: ["RepoUpdater"],
            path: "Tests/RepoUpdaterTests"
        )
    ]
)
