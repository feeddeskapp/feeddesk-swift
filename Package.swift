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
        .library(name: "FeedDesk", targets: ["FeedDesk"]),
        .library(name: "FeedDeskRevenueCat", targets: ["FeedDeskRevenueCat"])
    ],
    dependencies: [
        .package(url: "https://github.com/RevenueCat/purchases-ios-spm.git", from: "5.0.0")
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
        .target(
            name: "FeedDeskRevenueCat",
            dependencies: [
                "FeedDesk",
                .product(name: "RevenueCat", package: "purchases-ios-spm"),
                .product(name: "RevenueCatUI", package: "purchases-ios-spm")
            ],
            swiftSettings: concurrencySettings
        ),
        .testTarget(
            name: "FeedDeskTests",
            dependencies: ["FeedDesk", "FeedDeskCore", "FeedDeskRevenueCat"],
            swiftSettings: concurrencySettings
        )
    ]
)
