// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScrollBreakCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ScrollBreakCore",
            targets: ["ScrollBreakCore"]
        )
    ],
    targets: [
        .target(
            name: "ScrollBreakCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "ScrollBreakCoreTests",
            dependencies: ["ScrollBreakCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
