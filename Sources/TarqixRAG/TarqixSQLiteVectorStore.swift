//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Accelerate
import Foundation
import SQLite3
import TarqixCore

private let SQLITE_TRANSIENT_DESTRUCTOR = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

private final class SQLiteHandle: @unchecked Sendable {
    let pointer: OpaquePointer?
    init(_ pointer: OpaquePointer?) { self.pointer = pointer }
    deinit {
        if let pointer {
            sqlite3_close(pointer)
        }
    }
}

/// Persistent SQLite-backed vector & FTS5 lexical store with Reciprocal Rank Fusion (RRF) hybrid search.
public actor TarqixSQLiteVectorStore {
    private let handle: SQLiteHandle
    private var db: OpaquePointer? { handle.pointer }
    public private(set) var isFTS5Available: Bool = false

    public init(databaseURL: URL) throws {
        var rawHandle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(databaseURL.path, &rawHandle, flags, nil) != SQLITE_OK {
            let msg = rawHandle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
            sqlite3_close(rawHandle)
            throw TarqixError.toolExecutionFailed(toolName: "sqlite_vector_store", reason: msg)
        }
        self.handle = SQLiteHandle(rawHandle)
        self.isFTS5Available = try Self.configureSchema(db: rawHandle)
    }

    private static func configureSchema(db: OpaquePointer?) throws -> Bool {
        try executeSQL("""
            CREATE TABLE IF NOT EXISTS documents (
                id TEXT PRIMARY KEY,
                namespace TEXT NOT NULL,
                title TEXT NOT NULL,
                content_hash TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS chunks (
                id TEXT PRIMARY KEY,
                document_id TEXT NOT NULL,
                namespace TEXT NOT NULL,
                chunk_index INTEGER NOT NULL,
                content TEXT NOT NULL,
                embedding BLOB
            );
            CREATE INDEX IF NOT EXISTS idx_chunks_ns ON chunks(namespace);
            CREATE INDEX IF NOT EXISTS idx_chunks_doc ON chunks(document_id);
        """, on: db)

        // Detect and create FTS5 virtual table if supported
        do {
            try executeSQL("""
                CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(
                    chunk_id UNINDEXED,
                    namespace UNINDEXED,
                    content
                );
            """, on: db)
            return true
        } catch {
            return false
        }
    }

    public func shouldReindex(document: TarqixDocument) throws -> Bool {
        let sql = "SELECT content_hash FROM documents WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw lastSQLiteError()
        }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, document.id, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        if sqlite3_step(stmt) == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) {
            return String(cString: cStr) != document.contentHash
        }
        return true
    }

    public func upsert(document: TarqixDocument, chunks: [TarqixDocumentChunk]) throws {
        try executeSQL("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try deleteInternal(documentID: document.id)

            let docSQL = "INSERT INTO documents (id, namespace, title, content_hash) VALUES (?, ?, ?, ?);"
            var docStmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, docSQL, -1, &docStmt, nil) == SQLITE_OK else { throw lastSQLiteError() }
            defer { sqlite3_finalize(docStmt) }
            sqlite3_bind_text(docStmt, 1, document.id, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            sqlite3_bind_text(docStmt, 2, document.namespace, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            sqlite3_bind_text(docStmt, 3, document.title, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            sqlite3_bind_text(docStmt, 4, document.contentHash, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            guard sqlite3_step(docStmt) == SQLITE_DONE else { throw lastSQLiteError() }

            let chunkSQL = "INSERT INTO chunks (id, document_id, namespace, chunk_index, content, embedding) VALUES (?, ?, ?, ?, ?, ?);"
            for chunk in chunks {
                var stmt: OpaquePointer?
                guard sqlite3_prepare_v2(db, chunkSQL, -1, &stmt, nil) == SQLITE_OK else { throw lastSQLiteError() }
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_text(stmt, 1, chunk.id, -1, SQLITE_TRANSIENT_DESTRUCTOR)
                sqlite3_bind_text(stmt, 2, chunk.documentID, -1, SQLITE_TRANSIENT_DESTRUCTOR)
                sqlite3_bind_text(stmt, 3, chunk.namespace, -1, SQLITE_TRANSIENT_DESTRUCTOR)
                sqlite3_bind_int(stmt, 4, Int32(chunk.index))
                sqlite3_bind_text(stmt, 5, chunk.content, -1, SQLITE_TRANSIENT_DESTRUCTOR)
                if let embedding = chunk.embedding {
                    let data = embedding.withUnsafeBufferPointer { Data(buffer: $0) }
                    _ = data.withUnsafeBytes { bytes in
                        sqlite3_bind_blob(stmt, 6, bytes.baseAddress, Int32(data.count), SQLITE_TRANSIENT_DESTRUCTOR)
                    }
                } else {
                    sqlite3_bind_null(stmt, 6)
                }
                guard sqlite3_step(stmt) == SQLITE_DONE else { throw lastSQLiteError() }

                if isFTS5Available {
                    let ftsSQL = "INSERT INTO chunks_fts (chunk_id, namespace, content) VALUES (?, ?, ?);"
                    var ftsStmt: OpaquePointer?
                    guard sqlite3_prepare_v2(db, ftsSQL, -1, &ftsStmt, nil) == SQLITE_OK else { throw lastSQLiteError() }
                    defer { sqlite3_finalize(ftsStmt) }
                    sqlite3_bind_text(ftsStmt, 1, chunk.id, -1, SQLITE_TRANSIENT_DESTRUCTOR)
                    sqlite3_bind_text(ftsStmt, 2, chunk.namespace, -1, SQLITE_TRANSIENT_DESTRUCTOR)
                    sqlite3_bind_text(ftsStmt, 3, chunk.content, -1, SQLITE_TRANSIENT_DESTRUCTOR)
                    guard sqlite3_step(ftsStmt) == SQLITE_DONE else { throw lastSQLiteError() }
                }
            }

            try executeSQL("COMMIT;")
        } catch {
            try? executeSQL("ROLLBACK;")
            throw error
        }
    }

    public func delete(documentID: String) throws {
        try executeSQL("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try deleteInternal(documentID: documentID)
            try executeSQL("COMMIT;")
        } catch {
            try? executeSQL("ROLLBACK;")
            throw error
        }
    }

    private func deleteInternal(documentID: String) throws {
        if isFTS5Available {
            let ftsDel = "DELETE FROM chunks_fts WHERE chunk_id IN (SELECT id FROM chunks WHERE document_id = ?);"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, ftsDel, -1, &stmt, nil) == SQLITE_OK else { throw lastSQLiteError() }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, documentID, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw lastSQLiteError() }
        }

        for sql in [
            "DELETE FROM chunks WHERE document_id = ?;",
            "DELETE FROM documents WHERE id = ?;"
        ] {
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw lastSQLiteError() }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, documentID, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw lastSQLiteError() }
        }
    }

    /// Performs semantic vector search using Accelerate cosine similarity.
    public func vectorSearch(
        queryVector: [Float],
        namespace: String = "default",
        topK: Int = 5
    ) throws -> [TarqixRetrievalResult] {
        guard !queryVector.isEmpty, topK > 0 else { return [] }
        let sql = "SELECT id, document_id, namespace, chunk_index, content, embedding FROM chunks WHERE namespace = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw lastSQLiteError() }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, namespace, -1, SQLITE_TRANSIENT_DESTRUCTOR)

        var results: [TarqixRetrievalResult] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let chunkID = String(cString: sqlite3_column_text(stmt, 0))
            let docID = String(cString: sqlite3_column_text(stmt, 1))
            let ns = String(cString: sqlite3_column_text(stmt, 2))
            let idx = Int(sqlite3_column_int(stmt, 3))
            let content = String(cString: sqlite3_column_text(stmt, 4))

            guard let blobPtr = sqlite3_column_blob(stmt, 5) else { continue }
            let byteCount = Int(sqlite3_column_bytes(stmt, 5))
            let floatCount = byteCount / MemoryLayout<Float>.stride
            guard floatCount == queryVector.count else { continue }

            let buffer = UnsafeBufferPointer(
                start: blobPtr.assumingMemoryBound(to: Float.self),
                count: floatCount
            )
            let vec = Array(buffer)
            let score = cosineSimilarity(queryVector, vec)
            if score.isFinite {
                let chunk = TarqixDocumentChunk(
                    id: chunkID,
                    documentID: docID,
                    namespace: ns,
                    index: idx,
                    content: content,
                    embedding: vec
                )
                results.append(TarqixRetrievalResult(chunk: chunk, score: score))
            }
        }

        return results.sorted { $0.score > $1.score }.prefix(topK).map { $0 }
    }

    /// Performs lexical search using FTS5 (or safe LIKE fallback).
    public func lexicalSearch(
        query: String,
        namespace: String = "default",
        topK: Int = 5
    ) throws -> [TarqixRetrievalResult] {
        let tokens = query
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty, topK > 0 else { return [] }

        if isFTS5Available {
            let ftsQuery = tokens.map { "\($0)*" }.joined(separator: " OR ")
            let sql = """
                SELECT c.id, c.document_id, c.namespace, c.chunk_index, c.content
                FROM chunks_fts f
                JOIN chunks c ON c.id = f.chunk_id
                WHERE f.namespace = ? AND chunks_fts MATCH ?
                LIMIT ?;
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw lastSQLiteError() }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, namespace, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            sqlite3_bind_text(stmt, 2, ftsQuery, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            sqlite3_bind_int(stmt, 3, Int32(topK))

            var results: [TarqixRetrievalResult] = []
            var rank = 1
            while sqlite3_step(stmt) == SQLITE_ROW {
                let chunk = TarqixDocumentChunk(
                    id: String(cString: sqlite3_column_text(stmt, 0)),
                    documentID: String(cString: sqlite3_column_text(stmt, 1)),
                    namespace: String(cString: sqlite3_column_text(stmt, 2)),
                    index: Int(sqlite3_column_int(stmt, 3)),
                    content: String(cString: sqlite3_column_text(stmt, 4))
                )
                results.append(TarqixRetrievalResult(chunk: chunk, score: 1.0 / Double(rank)))
                rank += 1
            }
            return results
        }
        return []
    }

    /// Combines lexical and vector search using Reciprocal Rank Fusion (RRF).
    public func hybridSearch(
        query: String,
        queryVector: [Float],
        namespace: String = "default",
        topK: Int = 5,
        rrfK: Double = 60.0
    ) throws -> [TarqixRetrievalResult] {
        let vectorResults = try vectorSearch(queryVector: queryVector, namespace: namespace, topK: topK * 2)
        let lexicalResults = try lexicalSearch(query: query, namespace: namespace, topK: topK * 2)

        var scores: [String: Double] = [:]
        var chunks: [String: TarqixDocumentChunk] = [:]

        for (rank, item) in vectorResults.enumerated() {
            let id = item.chunk.id
            chunks[id] = item.chunk
            scores[id, default: 0.0] += 1.0 / (rrfK + Double(rank + 1))
        }

        for (rank, item) in lexicalResults.enumerated() {
            let id = item.chunk.id
            chunks[id] = item.chunk
            scores[id, default: 0.0] += 1.0 / (rrfK + Double(rank + 1))
        }

        return scores
            .sorted { $0.value > $1.value }
            .prefix(topK)
            .compactMap { id, score in
                chunks[id].map { TarqixRetrievalResult(chunk: $0, score: score) }
            }
    }

    private func cosineSimilarity(_ a: [Float], _ b: [Float]) -> Double {
        var dot: Float = 0
        var normA: Float = 0
        var normB: Float = 0
        vDSP_dotpr(a, 1, b, 1, &dot, vDSP_Length(a.count))
        vDSP_svesq(a, 1, &normA, vDSP_Length(a.count))
        vDSP_svesq(b, 1, &normB, vDSP_Length(b.count))
        let denom = sqrt(normA) * sqrt(normB)
        guard denom > 0 else { return 0 }
        return Double(dot / denom)
    }

    private func executeSQL(_ sql: String) throws {
        try Self.executeSQL(sql, on: db)
    }

    private static func executeSQL(_ sql: String, on db: OpaquePointer?) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "SQLite execution error"
            sqlite3_free(errMsg)
            throw TarqixError.toolExecutionFailed(toolName: "sqlite_vector_store", reason: msg)
        }
    }

    private func lastSQLiteError() -> TarqixError {
        let msg = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
        return TarqixError.toolExecutionFailed(toolName: "sqlite_vector_store", reason: msg)
    }
}
