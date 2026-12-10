//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Accelerate
import CryptoKit
import Foundation
import NaturalLanguage
import TarqixCore

/// A source document ingested into the TARQIX RAG pipeline.
public struct TarqixDocument: Sendable, Equatable, Identifiable {
    public let id: String
    public let namespace: String
    public let title: String
    public let content: String
    public let contentHash: String
    public let metadata: [String: String]

    public init(
        id: String,
        namespace: String = "default",
        title: String,
        content: String,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.namespace = namespace
        self.title = title
        self.content = content
        let digest = SHA256.hash(data: Data(content.utf8))
        self.contentHash = digest.map { String(format: "%02x", $0) }.joined()
        self.metadata = metadata
    }
}

/// A chunked segment of a `TarqixDocument` with an optional embedding vector.
public struct TarqixDocumentChunk: Sendable, Equatable, Identifiable {
    public let id: String
    public let documentID: String
    public let namespace: String
    public let index: Int
    public let content: String
    public let embedding: [Float]?

    public init(
        id: String,
        documentID: String,
        namespace: String,
        index: Int,
        content: String,
        embedding: [Float]? = nil
    ) {
        self.id = id
        self.documentID = documentID
        self.namespace = namespace
        self.index = index
        self.content = content
        self.embedding = embedding
    }
}

/// A ranked retrieval result with source attribution.
public struct TarqixRetrievalResult: Sendable, Equatable {
    public let chunk: TarqixDocumentChunk
    public let score: Double

    public init(chunk: TarqixDocumentChunk, score: Double) {
        self.chunk = chunk
        self.score = score
    }
}

/// Replaceable embedding provider contract.
public protocol TarqixEmbeddingProvider: Sendable {
    var modelID: String { get }
    var dimensions: Int { get }
    func isAvailable() async -> Bool
    func embed(_ text: String) async throws -> [Float]
}

/// Native Apple `NaturalLanguage` sentence embedding provider.
public struct TarqixNaturalLanguageEmbeddingProvider: TarqixEmbeddingProvider, Sendable {
    public let modelID: String = "apple.nl.sentence"
    public let dimensions: Int = 512
    private let language: NLLanguage

    public init(language: NLLanguage = .english) {
        self.language = language
    }

    public func isAvailable() async -> Bool {
        NLEmbedding.sentenceEmbedding(for: language) != nil
    }

    public func embed(_ text: String) async throws -> [Float] {
        guard let model = NLEmbedding.sentenceEmbedding(for: language),
              let vector = model.vector(for: text) else {
            throw TarqixError.providerUnavailable(modelID)
        }
        return vector.map { Float($0) }
    }
}

/// In-memory vector store using Accelerate (`vDSP`) cosine similarity and namespace isolation.
public actor TarqixInMemoryVectorStore {
    private var chunksByID: [String: TarqixDocumentChunk] = [:]
    private var documentHashes: [String: String] = [:]

    public init() {}

    public func shouldReindex(document: TarqixDocument) -> Bool {
        documentHashes[document.id] != document.contentHash
    }

    public func upsert(document: TarqixDocument, chunks: [TarqixDocumentChunk]) {
        delete(documentID: document.id)
        documentHashes[document.id] = document.contentHash
        for chunk in chunks {
            chunksByID[chunk.id] = chunk
        }
    }

    public func delete(documentID: String) {
        documentHashes.removeValue(forKey: documentID)
        chunksByID = chunksByID.filter { $0.value.documentID != documentID }
    }

    public func search(
        queryVector: [Float],
        namespace: String = "default",
        topK: Int = 5
    ) -> [TarqixRetrievalResult] {
        guard !queryVector.isEmpty, topK > 0 else { return [] }

        var results: [TarqixRetrievalResult] = []
        for chunk in chunksByID.values where chunk.namespace == namespace {
            guard let vec = chunk.embedding, vec.count == queryVector.count else { continue }
            let score = cosineSimilarity(queryVector, vec)
            if score.isFinite {
                results.append(TarqixRetrievalResult(chunk: chunk, score: score))
            }
        }

        return results.sorted { $0.score > $1.score }.prefix(topK).map { $0 }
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
}

/// Native offline-first RAG engine coordinating chunking, embedding, incremental indexing, and retrieval.
public actor TarqixRAGEngine {
    private let embeddingProvider: TarqixEmbeddingProvider
    private let vectorStore: TarqixInMemoryVectorStore

    public init(
        embeddingProvider: TarqixEmbeddingProvider = TarqixNaturalLanguageEmbeddingProvider(),
        vectorStore: TarqixInMemoryVectorStore = TarqixInMemoryVectorStore()
    ) {
        self.embeddingProvider = embeddingProvider
        self.vectorStore = vectorStore
    }

    /// Incrementally indexes a document (skips re-embedding if content hash is unchanged).
    public func index(_ document: TarqixDocument, chunkSize: Int = 400) async throws {
        guard await vectorStore.shouldReindex(document: document) else { return }

        let parts = chunkText(document.content, maxLength: max(50, chunkSize))
        var chunks: [TarqixDocumentChunk] = []

        for (idx, part) in parts.enumerated() {
            try Task.checkCancellation()
            let vector = try await embeddingProvider.embed(part)
            chunks.append(
                TarqixDocumentChunk(
                    id: "\(document.id)#\(idx)",
                    documentID: document.id,
                    namespace: document.namespace,
                    index: idx,
                    content: part,
                    embedding: vector
                )
            )
        }

        await vectorStore.upsert(document: document, chunks: chunks)
    }

    public func delete(documentID: String) async {
        await vectorStore.delete(documentID: documentID)
    }

    public func retrieve(
        query: String,
        namespace: String = "default",
        topK: Int = 5
    ) async throws -> [TarqixRetrievalResult] {
        let queryVector = try await embeddingProvider.embed(query)
        return await vectorStore.search(queryVector: queryVector, namespace: namespace, topK: topK)
    }

    private func chunkText(_ text: String, maxLength: Int) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var chunks: [String] = []
        var start = trimmed.startIndex
        while start < trimmed.endIndex {
            let end = trimmed.index(start, offsetBy: maxLength, limitedBy: trimmed.endIndex) ?? trimmed.endIndex
            chunks.append(String(trimmed[start..<end]))
            start = end
        }
        return chunks
    }
}
