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
    dependencies: [
        .package(
            url: "https://github.com/SimplyDanny/SwiftLintPlugins",
            from: "0.65.0"
        )
    ],
    targets: [
        .target(
            name: "Playback",
            plugins: [
                .plugin(
                    name: "SwiftLintBuildToolPlugin",
                    package: "SwiftLintPlugins"
                )
            ]
        ),
        .testTarget(
            name: "PlaybackTests",
            dependencies: ["Playback"]
        )
    ],
    swiftLanguageModes: [.v6]
)
