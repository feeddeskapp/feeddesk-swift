// swift-tools-version:5.9
import PackageDescription

let concurrencySettings: [SwiftSetting] = [
    .enableExperimentalFeature("StrictConcurrency")
]

let package = Package(
    name: "FeedDesk",
    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],
    products: [
        .library(name: "FeedDesk", targets: ["FeedDesk"])
    ],
    targets: [
        .target(
            name: "FeedDeskCore",
            swiftSettings: concurrencySettings
        ),
        .target(
            name: "FeedDesk",
            dependencies: ["FeedDeskCore"],
            resources: [.copy("Resources/i18n")],
            swiftSettings: concurrencySettings
        ),
        .testTarget(
            name: "FeedDeskTests",
            dependencies: ["FeedDesk", "FeedDeskCore"],
            swiftSettings: concurrencySettings
        )
    ]
)
