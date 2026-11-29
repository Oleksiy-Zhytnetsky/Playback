// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Playback",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "Playback",
            targets: ["Playback"]
        )
    ],
    targets: [
        .target(name: "Playback"),
        .testTarget(
            name: "PlaybackTests",
            dependencies: ["Playback"]
        )
    ],
    swiftLanguageModes: [.v6]
)
