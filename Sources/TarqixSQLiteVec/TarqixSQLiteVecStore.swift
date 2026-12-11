//
// TarqixSQLiteVecStore.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import CSQLiteVec
import SQLiteVecStore
import TarqixRAG

/// Uses SQLiteVecKit's statically linked sqlite-vec extension on the same system
/// SQLite connection as the document catalog, FTS index and transactions.
public actor TarqixSQLiteVecStore: TarqixHybridVectorStore {
    public let databaseURL: URL
    private var cached: TarqixSQLiteVectorStore?

    public init(databaseURL: URL) {
        self.databaseURL = databaseURL
    }

    public func open() throws -> TarqixSQLiteVectorStore {
        if let cached { return cached }
        let store = try TarqixSQLiteVectorStore(databaseURL: databaseURL, bootstrap: { sqlite_vec_bootstrap($0) })
        cached = store
        return store
    }

    public func shouldReindex(document: TarqixDocument) async throws -> Bool {
        try await open().shouldReindex(document: document)
    }

    public func upsert(document: TarqixDocument, chunks: [TarqixDocumentChunk]) async throws {
        try await open().upsert(document: document, chunks: chunks)
    }

    public func upsertBatch(_ batch: [(TarqixDocument, [TarqixDocumentChunk])]) async throws {
        try await open().upsertBatch(batch)
    }

    public func delete(documentID: String, namespace: String = "default") async throws {
        try await open().delete(documentID: documentID, namespace: namespace)
    }

    public func vectorSearch(queryVector: [Float], namespace: String = "default", topK: Int = 5,
                             metadata: [String: String] = [:],
                             identity: TarqixEmbeddingIdentity? = nil) async throws -> [TarqixRetrievalResult] {
        try await open().vectorSearch(queryVector: queryVector, namespace: namespace, topK: topK,
                                      metadata: metadata, identity: identity)
    }

    public func hybridSearch(query: String, queryVector: [Float], namespace: String = "default", topK: Int = 5,
                             rrfK: Double = 60, metadata: [String: String] = [:],
                             identity: TarqixEmbeddingIdentity? = nil, minimumScore: Double = 0) async throws -> [TarqixRetrievalResult] {
        try await open().hybridSearch(query: query, queryVector: queryVector, namespace: namespace, topK: topK,
                                      rrfK: rrfK, metadata: metadata, identity: identity, minimumScore: minimumScore)
    }
}
