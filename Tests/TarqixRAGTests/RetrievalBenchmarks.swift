//
// RetrievalBenchmarks.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import Testing
import TarqixRAG
import TarqixSQLiteVec

/// TARQIX_BENCHMARK=1 swift test -c release --filter retrievalBenchmarks
/// Optional TARQIX_BENCHMARK_MAX limits the largest corpus. Times are wall-clock
/// milliseconds. Fixtures are deterministic synthetic vectors, not model outputs.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TARQIX_BENCHMARK"] == "1"))
func retrievalBenchmarks() async throws {
    let limit = Int(ProcessInfo.processInfo.environment["TARQIX_BENCHMARK_MAX"] ?? "") ?? 50_000
    let clock = ContinuousClock()
    func milliseconds(_ start: ContinuousClock.Instant) -> Double {
        let elapsed = start.duration(to: clock.now).components
        return Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
    }
    func distribution(_ times: [Double]) -> String {
        let sorted = times.sorted()
        return String(format: "p50_ms=%.3f p95_ms=%.3f", sorted[(times.count - 1) / 2], sorted[(times.count * 95 + 99) / 100 - 1])
    }

    let nl = TarqixNaturalLanguageEmbeddingProvider()
    if await nl.isAvailable() {
        let store = TarqixInMemoryVectorStore()
        let engine = TarqixRAGEngine(embeddingProvider: nl, vectorStore: store)
        let start = clock.now
        for i in 0..<100 {
            try await engine.index(.init(id: String(i), title: "Test", content: "A guide to Swift concurrency, chapter \(i)."))
        }
        print("TARQIX_BENCH nl=\(nl.modelID) revision=\(nl.revision) dim=\(nl.dimensions) n=100 docs_per_s=\(100000 / milliseconds(start))")
        var embeddings: [Double] = [], lookups: [Double] = []
        for i in 0..<21 {
            let start = clock.now
            let query = try await nl.embed("Swift concurrency chapter \(i)")
            let embeddingTime = milliseconds(start)
            let searchStart = clock.now
            let hits = try await store.vectorSearch(queryVector: query, topK: 5, identity: .init(nl))
            let searchTime = milliseconds(searchStart)
            try #require(hits.count == 5)
            if i > 0 {
                embeddings.append(embeddingTime)
                lookups.append(searchTime)
            }
        }
        print("TARQIX_BENCH nl_embed \(distribution(embeddings)) accelerate \(distribution(lookups))")
    } else {
        print("TARQIX_BENCH nl unavailable")
    }

    for count in [100, 1000, 10_000, 50_000] where count <= limit {
        var batch: [(TarqixDocument, [TarqixDocumentChunk])] = []
        for i in 0..<count {
            let id = "document-\(i)"
            let doc = TarqixDocument(id: id, title: id, content: "Reference record \(i)")
            var vector = [Float]()
            for j in 0..<64 {
                let v = ((i + 3) * (j + 17) + j * j) % 65521
                vector.append(Float(v) / 32768 - 1)
            }
            batch.append((doc, [.init(id: id + "#0", documentID: id, namespace: "default",
                                      index: 0, content: doc.content, embedding: vector)]))
        }
        for backend in ["native", "vec"] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
            defer { try? FileManager.default.removeItem(at: url) }
            let store: TarqixSQLiteVectorStore
            if backend == "native" {
                store = try TarqixSQLiteVectorStore(databaseURL: url)
            } else {
                store = try await TarqixSQLiteVecStore(databaseURL: url).open()
            }
            let begin = clock.now
            try await store.upsertBatch(batch)
            let rate = Double(count) * 1000 / milliseconds(begin)
            try #require(try await store.documentIDs(namespace: "default").count == count)
            var samples: [Double] = []
            for i in 0..<21 {
                let vector = try #require(batch[(i * 3917) % count].1.first?.embedding)
                let start = clock.now
                let hits = try await store.vectorSearch(queryVector: vector, topK: 5)
                let elapsed = milliseconds(start)
                try #require(hits.count == 5)
                if i > 0 { samples.append(elapsed) }
            }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
            print("TARQIX_BENCH backend=\(backend) n=\(count) docs_per_s=\(Int(rate)) bytes=\(size) \(distribution(samples))")
        }
    }
}
