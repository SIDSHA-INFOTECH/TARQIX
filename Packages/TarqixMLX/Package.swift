// swift-tools-version: 6.3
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
    name: "TarqixMLX",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "TarqixMLX", targets: ["TarqixMLX"])],
    dependencies: [
        .package(name: "TARQIX", path: "../.."),
        .package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.32.3"),
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", exact: "3.32.3"),
        .package(url: "https://github.com/huggingface/swift-transformers", exact: "1.4.0")
    ],
    targets: [
        .target(name: "TarqixMLX", dependencies: [
            .product(name: "TarqixCore", package: "TARQIX"),
            .product(name: "TarqixRAG", package: "TARQIX"),
            .product(name: "MLX", package: "mlx-swift"),
            .product(name: "MLXLLM", package: "mlx-swift-lm"),
            .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
            .product(name: "MLXEmbedders", package: "mlx-swift-lm"),
            .product(name: "Tokenizers", package: "swift-transformers")
        ]),
        .testTarget(name: "TarqixMLXTests", dependencies: ["TarqixMLX"])
    ]
)
