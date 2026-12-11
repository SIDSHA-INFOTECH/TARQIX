//
// StorageTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import SQLite3
import Testing
import TarqixRAG
import TarqixSQLiteVec

private struct FixtureEmbedder: TarqixEmbeddingProvider {
    let modelID = "test"
    let dimensions = 2
    var revision = "one"
    func isAvailable() async -> Bool { true }
    func embed(_ text: String) async throws -> [Float] {
        text == "bad" ? [.nan, 1] : (text.contains("alpha") ? [1, 0] : [0, 1])
    }
}

@Suite("RAG storage invariants")
struct StorageTests {
    private func url() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
    }

    @Test(arguments: ["memory", "sqlite", "vec"])
    func collisionsAndReplacement(_ backend: String) async throws {
        let file = url()
        defer { try? FileManager.default.removeItem(at: file) }
        let store: any TarqixVectorStore
        switch backend {
        case "memory": store = TarqixInMemoryVectorStore()
        case "sqlite": store = try TarqixSQLiteVectorStore(databaseURL: file)
        default: store = TarqixSQLiteVecStore(databaseURL: file)
        }
        let engine = TarqixRAGEngine(embeddingProvider: FixtureEmbedder(), vectorStore: store)
        for namespace in ["A", "B"] {
            try await engine.index(.init(id: "one", namespace: namespace, title: namespace, content: "alpha",
                                         metadata: ["access": namespace]))
        }
        try await engine.index(.init(id: "one", namespace: "A", title: "new", content: "123456"), chunkSize: 4, overlap: 2)
        let revised = try await engine.retrieve(query: "alpha", namespace: "A")
        #expect(revised.map(\.chunk.content) == ["1234", "3456"])
        #expect(try await engine.retrieve(query: "alpha", namespace: "B", metadata: ["access": "A"]).isEmpty)
        try await engine.delete(documentID: "one", namespace: "A")
        #expect(try await engine.retrieve(query: "alpha", namespace: "A").isEmpty)
        #expect(try await engine.retrieve(query: "alpha", namespace: "B", metadata: ["access": "B"]).first?.chunk.content == "alpha")
        let other = TarqixRAGEngine(embeddingProvider: FixtureEmbedder(revision: "two"), vectorStore: store)
        #expect(try await other.retrieve(query: "alpha", namespace: "B").isEmpty)
        await #expect(throws: (any Error).self) {
            try await engine.index(.init(id: "one", namespace: "B", title: "bad", content: "bad"))
        }
        #expect(try await engine.retrieve(query: "alpha", namespace: "B").first?.chunk.content == "alpha")
    }

    @Test func vecBatchRollbackAndReopen() async throws {
        let file = url()
        defer { try? FileManager.default.removeItem(at: file) }
        func item(_ id: String, _ scope: String, _ vector: [Float]) -> (TarqixDocument, [TarqixDocumentChunk]) {
            let doc = TarqixDocument(id: id, namespace: scope, title: id, content: scope,
                                     metadata: ["tag": id])
            return (doc, [.init(id: id + "#0", documentID: id, namespace: scope, index: 0, content: scope, embedding: vector)])
        }
        do {
            let vec = TarqixSQLiteVecStore(databaseURL: file)
            try await vec.upsertBatch([item("A", "first", [1, 0]), item("A", "second", [0, 1]), item("B", "first", [0, 1])])
            await #expect(throws: (any Error).self) {
                try await vec.upsertBatch([item("A", "first", [0, 1]), item("C", "first", [1, 2, 3])])
            }
        }
        let vec = TarqixSQLiteVecStore(databaseURL: file)
        let results = try await vec.vectorSearch(queryVector: [1, 0], namespace: "first", topK: 1)
        #expect(results.map(\.chunk.documentID) == ["A"])
        #expect(results.first?.score == 1)
        #expect(try await vec.vectorSearch(queryVector: [1, 0], namespace: "first", topK: 1,
                                           metadata: ["tag": "B"]).first?.chunk.documentID == "B")
        let exact = try await vec.hybridSearch(query: "B", queryVector: [1, 0], namespace: "first", topK: 1)
        #expect(exact.first?.chunk.documentID == "B")
        let db = try await vec.open()
        #expect(try await db.lexicalSearch(query: "first", namespace: "second").isEmpty)
        try await vec.delete(documentID: "A", namespace: "first")
        #expect(try await db.lexicalSearch(query: "second", namespace: "second").count == 1)
        #expect(try await db.lexicalSearch(query: "first", namespace: "first").map(\.chunk.documentID) == ["B"])
    }

    @Test func migrationRetainsScopedRows() async throws {
        let file = url()
        defer { try? FileManager.default.removeItem(at: file) }
        var old: OpaquePointer?
        try #require(sqlite3_open(file.path, &old) == SQLITE_OK)
        let code = sqlite3_exec(old, """
            CREATE TABLE documents(id TEXT PRIMARY KEY,namespace TEXT,title TEXT,content_hash TEXT);
            CREATE TABLE chunks(id TEXT PRIMARY KEY,document_id TEXT,namespace TEXT,chunk_index INTEGER,content TEXT,embedding BLOB);
            INSERT INTO documents VALUES('d','ns','Title','hash');
            INSERT INTO chunks VALUES('c','d','ns',0,'legacy',NULL);
            """, nil, nil, nil)
        sqlite3_close(old)
        try #require(code == SQLITE_OK)
        let db = try TarqixSQLiteVectorStore(databaseURL: file)
        #expect(try await db.lexicalSearch(query: "legacy", namespace: "ns").first?.chunk.id == "c")
        #expect(try await db.lexicalSearch(query: "legacy", namespace: "other").isEmpty)
    }
}

private actor SuspendedEmbedder: TarqixEmbeddingProvider {
    let modelID = "suspended"
    let dimensions = 1
    private var suspended: CheckedContinuation<Void, Never>?
    private var waiter: CheckedContinuation<Void, Never>?

    func isAvailable() async -> Bool { true }

    func waitUntilSuspended() async {
        guard suspended == nil else { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func release() {
        suspended?.resume()
        suspended = nil
    }

    func embed(_ text: String) async throws -> [Float] {
        await withCheckedContinuation {
            suspended = $0
            waiter?.resume()
            waiter = nil
        }
        return [1]
    }
}

extension StorageTests {
    @Test func deletingDuringEmbeddingPreventsResurrection() async throws {
        let embedder = SuspendedEmbedder()
        let store = TarqixInMemoryVectorStore()
        let engine = TarqixRAGEngine(embeddingProvider: embedder, vectorStore: store)
        let indexing = Task {
            try await engine.index(.init(id: "stale", title: "Title", content: "body"))
        }
        await embedder.waitUntilSuspended()
        try await engine.delete(documentID: "stale", namespace: "default")
        await embedder.release()
        await #expect(throws: CancellationError.self) { try await indexing.value }
        #expect(try await store.vectorSearch(queryVector: [1], identity: .init(embedder)).isEmpty)
    }

    @Test func hybridDeduplicatesSourcesAndFiltersBeforeRanking() async throws {
        let file = url()
        defer { try? FileManager.default.removeItem(at: file) }
        let engine = TarqixRAGEngine(embeddingProvider: FixtureEmbedder(), vectorStore: TarqixSQLiteVecStore(databaseURL: file))
        try await engine.index(.init(id: "public", title: "Public", content: "alpha alpha",
                                     metadata: ["tag": "allow"]), chunkSize: 6)
        try await engine.index(.init(id: "private", title: "Private", content: "alpha"))
        let results = try await engine.retrieveHybrid(query: "alpha", metadata: ["tag": "allow"])
        #expect(results.map(\.chunk.documentID) == ["public"])
        #expect(try await engine.retrieveHybrid(query: "alpha", minimumScore: 1).isEmpty)
    }
}
