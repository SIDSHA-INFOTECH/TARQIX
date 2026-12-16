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
    name: "TarqixUIKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "TarqixUIKitExample", targets: ["TarqixUIKitExample"])
    ],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .target(
            name: "TarqixUIKitExample",
            dependencies: [
                .product(name: "TarqixKit", package: "TARQIX")
            ],
            path: ".",
            exclude: ["Package.swift"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
