//
// MLXProviderTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import Testing
@testable import TarqixMLX

@Suite("MLX offline boundaries")
struct MLXProviderTests {
    @Test func noImplicitDownload() async {
        let model = TarqixMLXProvider()
        #expect(await !model.isAvailable())
        await #expect(throws: (any Error).self) { try await model.generate(prompt: "hello") }
        let remote = URL(string: "https://example.invalid/model")!
        let embedder = TarqixMLXEmbeddingProvider(modelID: "test", revision: "1", dimensions: 3, directory: remote)
        #expect(await !embedder.isAvailable())
        await #expect(throws: (any Error).self) { try await embedder.embed("hello") }
    }

    @Test func validatesCitations() throws {
        let response = #"{"text":"An answer","sourceIDs":["a"]}"#
        #expect(try TarqixMLXProvider.parse(response, allowed: ["a"]).sourceIDs == ["a"])
        #expect(throws: (any Error).self) { try TarqixMLXProvider.parse(response, allowed: ["b"]) }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["TARQIX_MLX_DIRECTORY"] != nil))
    func installedGeneration() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["TARQIX_MLX_DIRECTORY"])
        let model = TarqixMLXProvider(directory: URL(filePath: path))
        let start = ContinuousClock.now
        try await model.load()
        let elapsed = start.duration(to: .now)
        let response = try await model.stream(prompt: "What is 41 + 1? Reply with only the integer. /no_think", maxTokens: 32) { _ in }
        let metrics = await model.lastMetrics
        let stats = try #require(metrics)
        print("MLX load \(elapsed), first chunk \(stats.firstChunk), \(stats.generatedTokens) tokens in \(stats.generationSeconds)s")
        #expect(response.contains("42"))
        #expect(!response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let grounded = try await model.answer(
            question: "What is the archive code?",
            sources: ["record": "The archive code is SEA-729."]
        )
        #expect(grounded.sourceIDs == ["record"])
        #expect(grounded.text.contains("SEA-729"))

        let cancelled = Task {
            try await model.stream(prompt: "Count from one to a hundred.") { _ in
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(await model.isLoaded)
        await #expect(throws: CancellationError.self) {
            try await model.stream(prompt: "Count from one to a hundred.") { _ in
                await model.handleMemoryPressure()
            }
        }
        #expect(await !model.isLoaded)
        try await model.load()
        #expect(await model.isLoaded)
        await model.unload()
        #expect(await !model.isLoaded)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["TARQIX_EMBEDDER_DIRECTORY"] != nil))
    func installedEmbeddings() async throws {
        let env = ProcessInfo.processInfo.environment
        let path = try #require(env["TARQIX_EMBEDDER_DIRECTORY"])
        let dimensions = try #require(env["TARQIX_EMBEDDER_DIMENSIONS"].flatMap(Int.init))
        let model = TarqixMLXEmbeddingProvider(modelID: "fixture", revision: "local", dimensions: dimensions, directory: URL(filePath: path))
        let rows = try await model.embedBatch(["Swift language", "Mountains"])
        #expect(rows.count == 2)
        #expect(rows[0] != rows[1])
        for vector in rows {
            #expect(vector.count == dimensions)
            #expect(abs(vector.reduce(Float.zero) { $0 + $1 * $1 } - 1) < 0.01)
        }
        await model.unload()
    }
}
