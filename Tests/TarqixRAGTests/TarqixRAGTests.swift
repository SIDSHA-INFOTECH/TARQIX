//
// TarqixRAGTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import Testing
@testable import TarqixRAG

private struct DeterministicMockEmbedder: TarqixEmbeddingProvider {
    let modelID = "mock.embedder"
    let dimensions = 3

    func isAvailable() async -> Bool { true }

    func embed(_ text: String) async throws -> [Float] {
        let lower = text.lowercased()
        let swiftScore: Float = lower.contains("swift") ? 1.0 : 0.0
        let ragScore: Float = lower.contains("rag") ? 1.0 : 0.0
        let otherScore: Float = 0.1
        return [swiftScore, ragScore, otherScore]
    }
}

@Suite("TarqixRAG Vertical Slice Tests")
struct TarqixRAGTests {
    @Test("Indexes, retrieves semantically, and deletes document")
    func indexRetrieveAndDelete() async throws {
        let rag = TarqixRAGEngine(embeddingProvider: DeterministicMockEmbedder())

        let doc1 = TarqixDocument(id: "doc1", title: "Swift Guide", content: "Swift 6 strict concurrency uses actors.")
        let doc2 = TarqixDocument(id: "doc2", title: "Cooking", content: "Boil water for pasta.")

        try await rag.index(doc1)
        try await rag.index(doc2)

        let results = try await rag.retrieve(query: "Swift concurrency", topK: 1)
        #expect(results.count == 1)
        #expect(results[0].chunk.documentID == "doc1")

        await rag.delete(documentID: "doc1")
        let afterDelete = try await rag.retrieve(query: "Swift concurrency", topK: 5)
        #expect(afterDelete.allSatisfy { $0.chunk.documentID != "doc1" })
    }

    @Test("Namespace isolation prevents cross-namespace retrieval")
    func namespaceIsolation() async throws {
        let rag = TarqixRAGEngine(embeddingProvider: DeterministicMockEmbedder())
        try await rag.index(TarqixDocument(id: "d1", namespace: "nsA", title: "A", content: "Swift RAG"))

        let inA = try await rag.retrieve(query: "Swift", namespace: "nsA")
        let inB = try await rag.retrieve(query: "Swift", namespace: "nsB")

        #expect(inA.count == 1)
        #expect(inB.isEmpty)
    }

    @Test("Persistent SQLite store supports FTS5 lexical and RRF hybrid search across reopen")
    func sqlitePersistenceAndHybridSearch() async throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("tarqix-rag-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let doc = TarqixDocument(id: "sku-101", title: "Order Policy", content: "SKU-101 ships within 24 hours.")
        let chunk = TarqixDocumentChunk(
            id: "sku-101#0",
            documentID: "sku-101",
            namespace: "default",
            index: 0,
            content: doc.content,
            embedding: [1.0, 0.0, 0.1]
        )

        do {
            let store = try TarqixSQLiteVectorStore(databaseURL: dbURL)
            try await store.upsert(document: doc, chunks: [chunk])
        }

        // Reopen persistent store
        let reopened = try TarqixSQLiteVectorStore(databaseURL: dbURL)
        #expect(try await reopened.shouldReindex(document: doc) == false)

        let hybrid = try await reopened.hybridSearch(
            query: "SKU-101",
            queryVector: [1.0, 0.0, 0.1],
            topK: 1
        )
        #expect(hybrid.count == 1)
        #expect(hybrid[0].chunk.documentID == "sku-101")

        try await reopened.delete(documentID: "sku-101")
        let afterDelete = try await reopened.hybridSearch(
            query: "SKU-101",
            queryVector: [1.0, 0.0, 0.1],
            topK: 1
        )
        #expect(afterDelete.isEmpty)
    }
}
