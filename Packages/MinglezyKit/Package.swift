// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "MinglezyKit",
    defaultLocalization: "fr",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "MinglezyCore", targets: ["MinglezyCore"]),
        .library(name: "MinglezySync", targets: ["MinglezySync"]),
        .library(name: "MinglezyEditor", targets: ["MinglezyEditor"]),
        .library(name: "MinglezyFeatures", targets: ["MinglezyFeatures"]),
        .library(name: "MinglezyUI", targets: ["MinglezyUI"]),
        .library(name: "MinglezyStore", targets: ["MinglezyStore"]),
        .library(name: "MinglezyAI", targets: ["MinglezyAI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.12.0")
    ],
    targets: [
        .target(
            name: "MinglezyCore",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")]
        ),
        .target(
            name: "MinglezySync",
            dependencies: [
                "MinglezyCore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .target(name: "MinglezyUI"),
        .target(
            name: "MinglezyStore",
            dependencies: ["MinglezyCore", "MinglezyUI"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "MinglezyAI",
            dependencies: ["MinglezyCore"]
        ),
        .target(
            name: "MinglezyEditor",
            dependencies: ["MinglezyCore", "MinglezyUI"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "MinglezyFeatures",
            dependencies: ["MinglezyCore", "MinglezyUI", "MinglezyEditor", "MinglezyStore"],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "MinglezyEditorTests",
            dependencies: ["MinglezyEditor", "MinglezyCore"]
        ),
        .testTarget(
            name: "MinglezySyncTests",
            dependencies: [
                "MinglezySync",
                "MinglezyCore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(
            name: "MinglezyAITests",
            dependencies: ["MinglezyAI", "MinglezyCore"]
        ),
        .testTarget(
            name: "MinglezyFeaturesTests",
            dependencies: ["MinglezyFeatures", "MinglezyCore"]
        ),
        .testTarget(
            name: "MinglezyCoreTests",
            dependencies: [
                "MinglezyCore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
    ]
)
