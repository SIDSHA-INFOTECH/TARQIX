//
// TarqixSQLiteVectorStore.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import SQLite3
import TarqixCore

private enum Binding {
    case text(String), number(Int64), blob(Data), null
}

// Owned exclusively by one store actor. No statement or borrowed SQLite buffer escapes.
private final class Database {
    let handle: OpaquePointer
    let useVec: Bool

    init(url: URL, bootstrap: (@Sendable (OpaquePointer) -> Int32)?) throws {
        var raw: OpaquePointer?
        guard sqlite3_open_v2(url.path, &raw, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let raw else {
            sqlite3_close(raw)
            throw TarqixError.providerUnavailable("SQLite database")
        }
        handle = raw
        useVec = bootstrap != nil
        sqlite3_busy_timeout(raw, 3000)
        if let bootstrap, bootstrap(raw) != SQLITE_OK { throw failure }
        try migrate()
    }

    deinit { sqlite3_close(handle) }

    var failure: TarqixError {
        .toolExecutionFailed(toolName: "sqlite_vector_store", reason: String(cString: sqlite3_errmsg(handle)))
    }

    func run(_ sql: String, _ values: [Binding] = [], row: (OpaquePointer) throws -> Void = { _ in }) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw failure }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let code: Int32
            switch value {
            case let .text(string):
                guard !string.utf8.contains(0) else { throw TarqixError.invalidInput("Unexpected NUL") }
                code = sqlite3_bind_text(statement, index, string, -1, transient)
            case let .number(number):
                code = sqlite3_bind_int64(statement, index, number)
            case let .blob(data):
                code = data.withUnsafeBytes { sqlite3_bind_blob64(statement, index, $0.baseAddress, UInt64($0.count), transient) }
            case .null:
                code = sqlite3_bind_null(statement, index)
            }
            guard code == SQLITE_OK else { throw failure }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: try row(statement)
            case SQLITE_DONE: return
            default: throw failure
            }
        }
    }

    func transaction(_ work: () throws -> Void) throws {
        try run("BEGIN IMMEDIATE")
        do {
            try work()
            try Task.checkCancellation()
            try run("COMMIT")
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    private func migrate() throws {
        try transaction {
            var version = 0
            try run("PRAGMA user_version") { version = Int(sqlite3_column_int($0, 0)) }
            if version != 0 {
                guard version == (useVec ? 3 : 2) else {
                    throw TarqixError.invalidInput("Unsupported index version or wrong storage backend")
                }
                return
            }
            var legacy = false
            try run("SELECT 1 FROM sqlite_master WHERE type='table' AND name='documents'") { _ in legacy = true }
            if legacy {
                guard !useVec else { throw TarqixError.invalidInput("Reindex native documents in a separate vec database") }
                try run("ALTER TABLE documents RENAME TO documents_v1")
                try run("ALTER TABLE chunks RENAME TO chunks_v1")
                try run("DROP TABLE IF EXISTS chunks_fts")
            }
            try run("""
                CREATE TABLE documents(namespace TEXT NOT NULL, id TEXT NOT NULL, title TEXT NOT NULL,
                content_hash TEXT NOT NULL, metadata TEXT NOT NULL, identity TEXT NOT NULL, chunking TEXT NOT NULL,
                PRIMARY KEY(namespace,id))
                """)
            try run("""
                CREATE TABLE chunks(key INTEGER PRIMARY KEY, namespace TEXT NOT NULL, id TEXT NOT NULL,
                document_id TEXT NOT NULL, chunk_index INTEGER NOT NULL, content TEXT NOT NULL, embedding BLOB,
                UNIQUE(namespace,id))
                """)
            try run("CREATE INDEX scoped_chunks ON chunks(namespace,document_id)")
            try run("CREATE VIRTUAL TABLE chunks_fts USING fts5(content)")
            if legacy {
                try run("INSERT INTO documents SELECT namespace,id,title,content_hash,'{}','','' FROM documents_v1")
                try run("""
                    INSERT INTO chunks(namespace,id,document_id,chunk_index,content,embedding)
                    SELECT c.namespace,c.id,c.document_id,c.chunk_index,c.content,c.embedding FROM chunks_v1 c
                    JOIN documents d ON d.id=c.document_id AND d.namespace=c.namespace
                    """)
                try run("INSERT INTO chunks_fts(rowid,content) SELECT key,content FROM chunks")
                try run("DROP TABLE chunks_v1")
                try run("DROP TABLE documents_v1")
            }
            if useVec { try run("CREATE TABLE vec_config(dimension INTEGER NOT NULL)") }
            try run(useVec ? "PRAGMA user_version=3" : "PRAGMA user_version=2")
        }
    }

    func dimension() throws -> Int? {
        var result: Int?
        try run("SELECT dimension FROM vec_config") { result = Int(sqlite3_column_int64($0, 0)) }
        return result
    }

    func prepareVec(_ count: Int) throws {
        if let dimension = try dimension() {
            guard dimension == count else { throw TarqixError.invalidInput("Wrong sqlite-vec dimensions") }
            return
        }
        // count is the validated vector length, never user-supplied SQL.
        try run("CREATE VIRTUAL TABLE vectors USING vec0(embedding float[\(count)] distance_metric=cosine)")
        try run("INSERT INTO vec_config VALUES (?)", [.number(Int64(count))])
    }
}

private func field(_ row: OpaquePointer, _ index: Int32) -> String {
    String(cString: sqlite3_column_text(row, index))
}

private func json(_ value: some Encodable) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

private func identityKey(_ identity: TarqixEmbeddingIdentity?) throws -> String {
    try identity.map { try json($0) } ?? ""
}

public actor TarqixSQLiteVectorStore: TarqixHybridVectorStore {
    private let db: Database
    public let isFTS5Available = true

    public init(databaseURL: URL) throws {
        db = try Database(url: databaseURL, bootstrap: nil)
    }

    package init(databaseURL: URL, bootstrap: @escaping @Sendable (OpaquePointer) -> Int32) throws {
        db = try Database(url: databaseURL, bootstrap: bootstrap)
    }

    public func documentIDs(namespace: String) throws -> [String] {
        var ids: [String] = []
        try db.run("SELECT id FROM documents WHERE namespace=? ORDER BY id", [.text(namespace)]) { row in
            try Task.checkCancellation()
            ids.append(field(row, 0))
        }
        return ids
    }

    public func shouldReindex(document: TarqixDocument) throws -> Bool {
        var match = false
        try db.run("""
            SELECT 1 FROM documents WHERE namespace=? AND id=? AND title=? AND content_hash=?
            AND metadata=? AND identity=? AND chunking=?
            """, try bindings(document)) { _ in match = true }
        return !match
    }

    private func bindings(_ doc: TarqixDocument) throws -> [Binding] {
        [.text(doc.namespace), .text(doc.id), .text(doc.title), .text(doc.contentHash),
         .text(try json(doc.metadata)), .text(try identityKey(doc.embeddingIdentity)), .text(doc.chunking)]
    }

    public func upsert(document: TarqixDocument, chunks: [TarqixDocumentChunk]) throws {
        try upsertBatch([(document, chunks)])
    }

    public func upsertBatch(_ batch: [(TarqixDocument, [TarqixDocumentChunk])]) throws {
        try db.transaction {
            var preparedDimension: Int?
            for (document, chunks) in batch {
                try Task.checkCancellation()
                try validateBatch(document, chunks)
                try remove(document.id, document.namespace)
                try db.run("INSERT INTO documents VALUES (?,?,?,?,?,?,?)", try bindings(document))
                for chunk in chunks {
                    try Task.checkCancellation()
                    let blob = chunk.embedding.map { vector in vector.withUnsafeBytes { Binding.blob(Data($0)) } } ?? .null
                    try db.run("""
                        INSERT INTO chunks(namespace,id,document_id,chunk_index,content,embedding)
                        VALUES (?,?,?,?,?,?)
                        """, [.text(chunk.namespace), .text(chunk.id), .text(chunk.documentID),
                              .number(Int64(chunk.index)), .text(chunk.content), db.useVec ? .null : blob])
                    let key = Binding.number(sqlite3_last_insert_rowid(db.handle))
                    try db.run("INSERT INTO chunks_fts(rowid,content) VALUES (?,?)", [key, .text(chunk.content)])
                    if db.useVec, let vector = chunk.embedding {
                        if preparedDimension != vector.count {
                            try db.prepareVec(vector.count)
                            preparedDimension = vector.count
                        }
                        try db.run("INSERT INTO vectors(rowid,embedding) VALUES (?,?)", [key, blob])
                    }
                }
            }
        }
    }

    public func delete(documentID: String, namespace: String = "default") throws {
        try db.transaction { try remove(documentID, namespace) }
    }

    private func remove(_ id: String, _ namespace: String) throws {
        let args: [Binding] = [.text(namespace), .text(id)]
        // Avoid evaluating virtual table DELETE plans for every new document.
        var existing = false
        try db.run("SELECT 1 FROM documents WHERE namespace=? AND id=?", args) { _ in existing = true }
        guard existing else { return }
        let keys = "SELECT key FROM chunks WHERE namespace=? AND document_id=?"
        if db.useVec, try db.dimension() != nil {
            try db.run("DELETE FROM vectors WHERE rowid IN (\(keys))", args)
        }
        try db.run("DELETE FROM chunks_fts WHERE rowid IN (\(keys))", args)
        try db.run("DELETE FROM chunks WHERE namespace=? AND document_id=?", args)
        try db.run("DELETE FROM documents WHERE namespace=? AND id=?", args)
    }

    private func chunk(_ row: OpaquePointer, embedding: [Float]? = nil) -> TarqixDocumentChunk {
        .init(id: field(row, 0), documentID: field(row, 1), namespace: field(row, 2),
              index: Int(sqlite3_column_int64(row, 3)), content: field(row, 4), embedding: embedding)
    }

    private func filter(_ metadata: [String: String]) throws -> Binding {
        .text(try json(metadata))
    }

    private let scoped = """
        FROM chunks c JOIN documents d ON d.namespace=c.namespace AND d.id=c.document_id
        """
    private let authorized = """
        c.namespace=? AND NOT EXISTS (
        SELECT 1 FROM json_each(?) f WHERE NOT EXISTS (
        SELECT 1 FROM json_each(d.metadata) m WHERE m.key=f.key AND m.value=f.value))
        """

    public func vectorSearch(queryVector: [Float], namespace: String = "default", topK: Int = 5,
                             metadata: [String: String] = [:],
                             identity: TarqixEmbeddingIdentity? = nil) throws -> [TarqixRetrievalResult] {
        guard topK > 0 else { return [] }
        try Task.checkCancellation()
        try validated(queryVector, dimensions: identity?.dimensions ?? queryVector.count)
        var results: [TarqixRetrievalResult] = []
        let args: [Binding] = [.text(namespace), try filter(metadata), .text(try identityKey(identity))]
        let select = "SELECT c.id,c.document_id,c.namespace,c.chunk_index,c.content,"
        if db.useVec {
            guard let dimension = try db.dimension() else { return [] }
            guard dimension == queryVector.count else { throw TarqixError.invalidInput("Wrong sqlite-vec dimensions") }
            // Rank only authorized candidates. Global KNN followed by filtering loses valid results.
            let sql = """
                \(select) 1-vec_distance_cosine(v.embedding,?) AS score
                \(scoped) JOIN vectors v ON v.rowid=c.key WHERE \(authorized) AND d.identity=?
                ORDER BY score DESC,c.id LIMIT ?
                """
            let blob = queryVector.withUnsafeBytes { Binding.blob(Data($0)) }
            try db.run(sql, [blob] + args + [.number(Int64(topK))]) { row in
                try Task.checkCancellation()
                guard sqlite3_column_type(row, 5) != SQLITE_NULL else { throw TarqixError.invalidInput("Invalid vec score") }
                results.append(.init(chunk: chunk(row), score: sqlite3_column_double(row, 5)))
            }
        } else {
            try db.run("\(select) c.embedding \(scoped) WHERE \(authorized) AND d.identity=?", args) { row in
                try Task.checkCancellation()
                guard let pointer = sqlite3_column_blob(row, 5),
                      sqlite3_column_bytes(row, 5) == queryVector.count * MemoryLayout<Float>.stride else { return }
                var vector = [Float](repeating: 0, count: queryVector.count)
                vector.withUnsafeMutableBytes { $0.copyMemory(from: UnsafeRawBufferPointer(start: pointer, count: $0.count)) }
                try validated(vector, dimensions: queryVector.count)
                results.append(.init(chunk: chunk(row, embedding: vector), score: cosine(queryVector, vector)))
            }
        }
        return Array(results.sorted(by: ranked).prefix(topK))
    }

    public func lexicalSearch(query: String, namespace: String = "default", topK: Int = 5,
                              metadata: [String: String] = [:]) throws -> [TarqixRetrievalResult] {
        guard topK > 0 else { return [] }
        let tokens = query.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        var results: [TarqixRetrievalResult] = []
        let select = "SELECT c.id,c.document_id,c.namespace,c.chunk_index,c.content \(scoped)"
        let args: [Binding] = [.text(namespace), try filter(metadata), .text(query), .text(query), .number(Int64(topK))]
        try db.run("\(select) WHERE \(authorized) AND (c.id=? OR d.id=?) ORDER BY c.chunk_index,c.id LIMIT ?", args) { row in
            try Task.checkCancellation()
            results.append(.init(chunk: chunk(row), score: 1))
        }
        if !tokens.isEmpty, results.count < topK {
            let match = tokens.prefix(64).map { "\"\($0)\"*" }.joined(separator: " OR ")
            try db.run("""
                \(select) JOIN chunks_fts ON chunks_fts.rowid=c.key
                WHERE \(authorized) AND c.id<>? AND d.id<>? AND chunks_fts MATCH ?
                ORDER BY rank,c.id LIMIT ?
                """, Array(args.dropLast()) + [.text(match), .number(Int64(topK - results.count))]) { row in
                    try Task.checkCancellation()
                    results.append(.init(chunk: chunk(row), score: 1 / Double(results.count + 1)))
                }
        }
        return results
    }

    public func hybridSearch(query: String, queryVector: [Float], namespace: String = "default", topK: Int = 5,
                             rrfK: Double = 60, metadata: [String: String] = [:],
                             identity: TarqixEmbeddingIdentity? = nil, minimumScore: Double = 0) throws -> [TarqixRetrievalResult] {
        guard topK > 0, rrfK >= 0, rrfK.isFinite else { return [] }
        let semantic = try vectorSearch(queryVector: queryVector, namespace: namespace, topK: Int.max,
                                        metadata: metadata, identity: identity)
        let lexical = try lexicalSearch(query: query, namespace: namespace, topK: Int.max, metadata: metadata)
        var scores: [String: Double] = [:]
        var chunks: [String: TarqixDocumentChunk] = [:]
        for list in [lexical, semantic] {
            var seen = Set<String>()
            for result in list {
                let id = result.chunk.documentID
                guard seen.insert(id).inserted else { continue }
                scores[id, default: 0] += 1 / (rrfK + Double(seen.count))
                if chunks[id] == nil { chunks[id] = result.chunk }
            }
        }
        let matches = chunks.compactMap { id, chunk -> TarqixRetrievalResult? in
            guard let score = scores[id], score >= minimumScore else { return nil }
            return .init(chunk: chunk, score: score)
        }.sorted { a, b in
            let exactA = a.chunk.documentID == query || a.chunk.id == query
            let exactB = b.chunk.documentID == query || b.chunk.id == query
            return exactA == exactB ? ranked(a, b) : exactA
        }
        return Array(matches.prefix(topK))
    }
}
