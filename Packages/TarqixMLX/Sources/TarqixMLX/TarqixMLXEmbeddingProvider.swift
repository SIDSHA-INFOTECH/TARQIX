//
// TarqixMLXEmbeddingProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import MLX
import MLXEmbedders
import TarqixCore
import TarqixRAG

public actor TarqixMLXEmbeddingProvider: TarqixEmbeddingProvider {
    public nonisolated let modelID: String
    public nonisolated let dimensions: Int
    public nonisolated let revision: String
    public nonisolated let normalization = "l2"
    private let directory: URL
    private let tokenLimit: Int
    private var container: EmbedderModelContainer?
    private var active = false
    private var generation = UUID()

    public init(modelID: String, revision: String, dimensions: Int, directory: URL, tokenLimit: Int = 512) {
        self.modelID = modelID
        self.revision = revision
        self.dimensions = dimensions
        self.directory = directory
        self.tokenLimit = tokenLimit
    }

    public func isAvailable() async -> Bool {
        container != nil || (try? LocalTokenizer.validate(directory, modelID: modelID)) != nil
    }

    public func unload() { generation = UUID(); container = nil }

    public func handleMemoryPressure() {
        unload()
        Memory.clearCache()
    }

    public func embed(_ text: String) async throws -> [Float] {
        try await embedBatch([text])[0]
    }

    /// Bounded microbatches keep padded attention tensors within a predictable limit.
    public func embedBatch(_ texts: [String], batchSize: Int = 4) async throws -> [[Float]] {
        try Task.checkCancellation()
        guard (1...16).contains(batchSize), (1...2048).contains(tokenLimit), dimensions > 0,
              !revision.isEmpty, !modelID.isEmpty else { throw TarqixError.invalidInput("Invalid embedding configuration.") }
        if texts.isEmpty { return [] }
        guard !active else { throw TarqixError.providerUnavailable(modelID) }
        active = true
        defer { active = false }
        let epoch = generation
        if container == nil {
            let location = try LocalTokenizer.validate(directory, modelID: modelID)
            let model = try await EmbedderModelFactory.shared.loadContainer(from: location, using: LocalTokenizer())
            try Task.checkCancellation()
            guard generation == epoch else { throw CancellationError() }
            container = model
        }
        guard let container else { throw TarqixError.providerUnavailable(modelID) }
        var results: [[Float]] = []
        for start in stride(from: 0, to: texts.count, by: batchSize) {
            try Task.checkCancellation()
            let batch = texts[start..<min(start + batchSize, texts.count)]
            let rows = try await container.perform { [tokenLimit, dimensions] context -> [[Float]] in
                let ids = try batch.map { text in
                    try Task.checkCancellation()
                    let tokens = context.tokenizer.encode(text: text, addSpecialTokens: true)
                    guard !tokens.isEmpty, tokens.count <= tokenLimit else {
                        throw TarqixError.invalidInput("Empty or oversized token sequence.")
                    }
                    return tokens
                }
                let width = ids.map(\.count).max() ?? 0
                let pad = context.tokenizer.convertTokenToId("[PAD]") ?? context.tokenizer.eosTokenId ?? 0
                let tensor = stacked(ids.map { MLXArray($0 + Array(repeating: pad, count: width - $0.count)) })
                let mask = stacked(ids.map { row in MLXArray((0..<width).map { $0 < row.count ? 1 : 0 }) })
                let output = context.model(tensor, positionIds: nil, tokenTypeIds: .zeros(like: tensor), attentionMask: mask)
                let pooled = context.pooling(output, mask: mask, normalize: true)
                guard pooled.shape == [batch.count, dimensions] else {
                    throw TarqixError.invalidInput("Incompatible pooling configuration or embedding dimensions.")
                }
                pooled.eval()
                try Task.checkCancellation()
                return try pooled.map { value in
                    let vector = value.asArray(Float.self)
                    guard vector.allSatisfy(\.isFinite), vector.contains(where: { $0 != 0 }) else {
                        throw TarqixError.invalidInput("Invalid MLX embedding.")
                    }
                    return vector
                }
            }
            guard generation == epoch else { throw CancellationError() }
            results.append(contentsOf: rows)
        }
        return results
    }
}
