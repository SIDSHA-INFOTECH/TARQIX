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
    name: "TarqixAI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .executableTarget(
            name: "TarqixAI",
            dependencies: [
                .product(name: "TarqixKit", package: "TARQIX"),
                .product(name: "TarqixUI", package: "TARQIX"),
                .product(name: "TarqixVoice", package: "TARQIX")
            ],
            exclude: ["Info.plist"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency")
            ],
            linkerSettings: [
                .unsafeFlags(
                    ["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "Sources/TarqixAI/Info.plist"],
                    .when(platforms: [.macOS])
                )
            ]
        )
    ]
)
