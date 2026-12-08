// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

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
            dependencies: ["TarqixCore", "TarqixTools"],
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
            dependencies: ["TarqixCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
        .target(
            name: "TarqixKit",
            dependencies: ["TarqixCore", "TarqixTools", "TarqixLocal", "TarqixPrompt", "TarqixAgents"],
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
            dependencies: ["TarqixKit", "TarqixCore", "TarqixTools", "TarqixLocal"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ]
        ),
    ]
)
