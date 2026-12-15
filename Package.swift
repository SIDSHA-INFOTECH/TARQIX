// swift-tools-version: 6.0
//
// Package.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import PackageDescription

let package = Package(
    name: "TarqixKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TarqixKit",
            targets: ["TarqixKit"]
        ),
        .library(
            name: "TarqixCore",
            targets: ["TarqixCore"]
        ),
        .library(
            name: "TarqixTools",
            targets: ["TarqixTools"]
        ),
        .library(
            name: "TarqixLocal",
            targets: ["TarqixLocal"]
        ),
        .library(
            name: "TarqixPrompt",
            targets: ["TarqixPrompt"]
        ),
        .library(
            name: "TarqixAgents",
            targets: ["TarqixAgents"]
        ),
        .library(
            name: "TarqixFoundationModels",
            targets: ["TarqixFoundationModels"]
        ),
        .library(
            name: "TarqixGemini",
            targets: ["TarqixGemini"]
        ),
        .library(
            name: "TarqixOpenAI",
            targets: ["TarqixOpenAI"]
        ),
        .library(
            name: "TarqixAnthropic",
            targets: ["TarqixAnthropic"]
        ),
        .library(
            name: "TarqixVoice",
            targets: ["TarqixVoice"]
        ),
        .library(
            name: "TarqixUI",
            targets: ["TarqixUI"]
        ),
        .library(
            name: "TarqixMemory",
            targets: ["TarqixMemory"]
        ),
        .library(
            name: "TarqixHarness",
            targets: ["TarqixHarness"]
        ),
        .library(
            name: "TarqixRAG",
            targets: ["TarqixRAG"]
        ),
        .library(
            name: "TarqixModelManager",
            targets: ["TarqixModelManager"]
        ),
        .library(
            name: "TarqixSQLiteVec",
            targets: ["TarqixSQLiteVec"]
        ),
        .library(
            name: "TarqixEvaluations",
            targets: ["TarqixEvaluations"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/carlosypunto/SQLiteVecKit.git", revision: "07c446657c25a521ab88475fa1bb899b4d19f5eb")
    ],
    targets: [
        .target(
            name: "TarqixCore",
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixTools",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixPrompt",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixLocal",
            dependencies: ["TarqixCore", "TarqixTools"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixAgents",
            dependencies: ["TarqixCore", "TarqixTools", "TarqixHarness"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixFoundationModels",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixGemini",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixOpenAI",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixAnthropic",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixVoice",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixUI",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixMemory",
            dependencies: ["TarqixCore", "TarqixRAG"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixHarness",
            dependencies: ["TarqixCore", "TarqixTools"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixRAG",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixModelManager",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixSQLiteVec",
            dependencies: [
                "TarqixCore",
                "TarqixRAG",
                .product(name: "SQLiteVecStore", package: "SQLiteVecKit")
            ],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixEvaluations",
            dependencies: ["TarqixCore", "TarqixRAG", "TarqixHarness"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixKit",
            dependencies: ["TarqixCore", "TarqixTools", "TarqixLocal", "TarqixPrompt", "TarqixAgents", "TarqixHarness", "TarqixRAG", "TarqixModelManager", "TarqixMemory"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixCoreTests",
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixToolsTests",
            dependencies: ["TarqixTools", "TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixLocalTests",
            dependencies: ["TarqixLocal", "TarqixCore", "TarqixTools"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixPromptTests",
            dependencies: ["TarqixPrompt", "TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixAgentsTests",
            dependencies: ["TarqixAgents", "TarqixCore", "TarqixTools"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixHarnessTests",
            dependencies: ["TarqixHarness", "TarqixCore", "TarqixTools"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixEvaluationsTests",
            dependencies: ["TarqixEvaluations", "TarqixCore", "TarqixRAG", "TarqixHarness"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixModelManagerTests",
            dependencies: ["TarqixModelManager", "TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixRAGTests",
            dependencies: ["TarqixRAG", "TarqixCore", "TarqixSQLiteVec"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixMemoryTests",
            dependencies: ["TarqixMemory", "TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixVoiceTests",
            dependencies: ["TarqixVoice", "TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixProviderTests",
            dependencies: [
                "TarqixCore",
                "TarqixFoundationModels",
                "TarqixGemini",
                "TarqixOpenAI",
                "TarqixAnthropic"
            ],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .testTarget(
            name: "TarqixKitTests",
            dependencies: ["TarqixKit", "TarqixCore", "TarqixTools", "TarqixLocal", "TarqixRAG"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
    ]
)
