// swift-tools-version:5.10

import PackageDescription

let package = Package(
    name: "AshkanplayerCore",
    platforms: [
        .iOS("18.0"),
        .macOS(.v14)
    ],
    products: [
        .library(name: "AshkanplayerCore", targets: ["AshkanplayerCore"]),
        .library(name: "PluginEngine", targets: ["PluginEngine"]),
        .library(name: "AudioEngine", targets: ["AudioEngine"]),
        .library(name: "SpotifyImporter", targets: ["SpotifyImporter"])
    ],
    targets: [
        .target(
            name: "AshkanplayerCore",
            path: "Sources/AshkanplayerCore"
        ),
        .target(
            name: "PluginEngine",
            dependencies: ["AshkanplayerCore"],
            path: "Sources/PluginEngine"
        ),
        .target(
            name: "AudioEngine",
            dependencies: ["AshkanplayerCore", "PluginEngine"],
            path: "Sources/AudioEngine"
        ),
        .target(
            name: "SpotifyImporter",
            dependencies: ["AshkanplayerCore", "PluginEngine"],
            path: "Sources/SpotifyImporter"
        ),
        .testTarget(
            name: "AshkanplayerCoreTests",
            dependencies: ["AshkanplayerCore"],
            path: "Tests/AshkanplayerCoreTests"
        ),
        .testTarget(
            name: "PluginEngineTests",
            dependencies: ["AshkanplayerCore", "PluginEngine"],
            path: "Tests/PluginEngineTests"
        ),
        .testTarget(
            name: "AudioEngineTests",
            dependencies: ["AshkanplayerCore", "PluginEngine", "AudioEngine"],
            path: "Tests/AudioEngineTests"
        ),
        .testTarget(
            name: "SpotifyImporterTests",
            dependencies: ["AshkanplayerCore", "PluginEngine", "SpotifyImporter"],
            path: "Tests/SpotifyImporterTests"
        )
    ]
)
