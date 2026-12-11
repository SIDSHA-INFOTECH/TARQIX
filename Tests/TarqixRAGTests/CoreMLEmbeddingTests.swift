//
// CoreMLEmbeddingTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import CoreML
import Foundation
import Testing
@testable import TarqixRAG

@Suite("Core ML embedding tensor contracts")
struct CoreMLEmbeddingTests {
    @Test func paddingAndMask() throws {
        let (tokens, mask, types) = try TarqixCoreMLEmbeddingProvider.tensors(ids: [7, 0, 8], length: 4, paddingID: 5)
        #expect(tokens.shape == [1, 4])
        #expect((0..<4).map { tokens[$0].intValue } == [7, 0, 8, 5])
        #expect((0..<4).map { mask[$0].intValue } == [1, 1, 1, 0])
        #expect((0..<4).allSatisfy { types[$0] == 0 })
        #expect(throws: (any Error).self) {
            try TarqixCoreMLEmbeddingProvider.tensors(ids: [7, 8], length: 1, paddingID: 0)
        }
    }

    @Test func maskedPoolingAndValidation() throws {
        let output = try MLMultiArray(shape: [1, 3, 2], dataType: .float32)
        for (i, value) in [6, 0, 0, 8, 100, 100].enumerated() { output[i] = NSNumber(value: value) }
        let pooled = try TarqixCoreMLEmbeddingProvider.pool(output, dimensions: 2, tokens: 2, pooling: .maskedMean, normalize: true)
        #expect(pooled == [0.6, 0.8])
        #expect(try TarqixCoreMLEmbeddingProvider.pool(output, dimensions: 2, tokens: 2, pooling: .firstToken, normalize: false) == [6, 0])
        output[0] = NSNumber(value: Float.nan)
        #expect(throws: (any Error).self) {
            try TarqixCoreMLEmbeddingProvider.pool(output, dimensions: 2, tokens: 2, pooling: .maskedMean, normalize: true)
        }
    }

    @Test func rejectsRemoteModel() async {
        let provider = TarqixCoreMLEmbeddingProvider(modelURL: URL(string: "https://example.invalid/model.mlmodelc"))
        #expect(await !provider.isAvailable())
    }
}

extension CoreMLEmbeddingTests {
    @Test func compiledEmbeddingLookup() async throws {
        // Self-contained Core ML v4 NeuralNetwork protobuf. One EmbeddingND layer,
        // Int32 [1,1] -> Float32 [1,2], with vocabulary rows [0,0], [3,4], [0,1].
        // This tests model execution and cache reuse, not semantic model quality.
        let bytes = try #require(Data(base64Encoded:
            "CAQSMwoXCglpbnB1dF9pZHMaCioICgIBARCggAhSGAoKZW1iZWRkaW5ncxoKKggKAgECEKCABKIfRwpDCgZsb29rdXASCWlucHV0X2lkcxoKZW1iZWRkaW5nc4JBIQgDEAKiARoKGAAAAAAAAEBAAAAAAAAAAAAAAIBAAACAPygB"))
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mlmodel")
        try bytes.write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }
        let compiled = try await MLModel.compileModel(at: source)
        defer { try? FileManager.default.removeItem(at: compiled) }
        let provider = TarqixCoreMLEmbeddingProvider(
            modelID: "lookup", dimensions: 2, modelURL: compiled, revision: "1",
            tokenizer: { [$0 == "one" ? 1 : 2] }
        )
        #expect(await provider.isAvailable())
        #expect(try await provider.embed("one") == [0.6, 0.8])
        #expect(try await provider.embed("two") == [0, 1])
        await provider.unload()
        #expect(try await provider.embed("one") == [0.6, 0.8])
    }
}
