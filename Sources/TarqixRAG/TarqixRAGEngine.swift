//
// TarqixRAGEngine.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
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
    public let embeddingIdentity: TarqixEmbeddingIdentity?
    public let chunking: String

    public init(
        id: String,
        namespace: String = "default",
        title: String,
        content: String,
        metadata: [String: String] = [:],
        embeddingIdentity: TarqixEmbeddingIdentity? = nil,
        chunking: String = ""
    ) {
        self.id = id
        self.namespace = namespace
        self.title = title
        self.content = content
        let digest = SHA256.hash(data: Data(content.utf8))
        self.contentHash = digest.map { String(format: "%02x", $0) }.joined()
        self.metadata = metadata
        self.embeddingIdentity = embeddingIdentity
        self.chunking = chunking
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
    var revision: String { get }
    var normalization: String { get }
    func isAvailable() async -> Bool
    func embed(_ text: String) async throws -> [Float]
}

public extension TarqixEmbeddingProvider {
    var revision: String { "unspecified" }
    var normalization: String { "none" }
}

public struct TarqixEmbeddingIdentity: Sendable, Codable, Equatable {
    public let modelID: String
    public let revision: String
    public let dimensions: Int
    public let normalization: String

    public init(_ provider: any TarqixEmbeddingProvider) {
        modelID = provider.modelID
        revision = provider.revision
        dimensions = provider.dimensions
        normalization = provider.normalization
    }
}

public struct TarqixNaturalLanguageEmbeddingProvider: TarqixEmbeddingProvider {
    public let modelID: String
    public let dimensions: Int
    public let revision: String
    private let language: NLLanguage

    public init(language: NLLanguage = .english) {
        self.language = language
        modelID = "apple.nl.sentence.\(language.rawValue)"
        let model = NLEmbedding.sentenceEmbedding(for: language)
        dimensions = model?.dimension ?? 0
        revision = model.map { String($0.revision) } ?? "unavailable"
    }

    public func isAvailable() async -> Bool {
        dimensions > 0 && NLEmbedding.sentenceEmbedding(for: language)?.revision.description == revision
    }

    public func embed(_ text: String) async throws -> [Float] {
        try Task.checkCancellation()
        guard let model = NLEmbedding.sentenceEmbedding(for: language),
              String(model.revision) == revision, let vector = model.vector(for: text) else {
            throw TarqixError.providerUnavailable(modelID)
        }
        return try validated(vector.map(Float.init), dimensions: dimensions)
    }
}

@discardableResult
func validated(_ vector: [Float], dimensions: Int) throws -> [Float] {
    guard dimensions > 0, vector.count == dimensions, vector.allSatisfy(\.isFinite),
          vector.contains(where: { $0 != 0 }) else {
        throw TarqixError.invalidInput("Invalid vector or incompatible dimensions")
    }
    return vector
}

func cosine(_ a: [Float], _ b: [Float]) -> Double {
    let lhs = a.map(Double.init), rhs = b.map(Double.init)
    return vDSP.dot(lhs, rhs) / (sqrt(vDSP.sumOfSquares(lhs)) * sqrt(vDSP.sumOfSquares(rhs)))
}

func ranked(_ a: TarqixRetrievalResult, _ b: TarqixRetrievalResult) -> Bool {
    a.score == b.score ? a.chunk.id < b.chunk.id : a.score > b.score
}

func validateBatch(_ document: TarqixDocument, _ chunks: [TarqixDocumentChunk]) throws {
    guard Set(chunks.map(\.id)).count == chunks.count else {
        throw TarqixError.invalidInput("Duplicate chunk ID")
    }
    for chunk in chunks {
        guard chunk.namespace.utf8.elementsEqual(document.namespace.utf8),
              chunk.documentID.utf8.elementsEqual(document.id.utf8) else {
            throw TarqixError.invalidInput("Chunk does not belong to document")
        }
        if let vector = chunk.embedding {
            try validated(vector, dimensions: document.embeddingIdentity?.dimensions ?? vector.count)
        }
    }
}

public protocol TarqixVectorStore: Sendable {
    func shouldReindex(document: TarqixDocument) async throws -> Bool
    func upsert(document: TarqixDocument, chunks: [TarqixDocumentChunk]) async throws
    func delete(documentID: String, namespace: String) async throws
    func vectorSearch(queryVector: [Float], namespace: String, topK: Int,
                      metadata: [String: String], identity: TarqixEmbeddingIdentity?) async throws -> [TarqixRetrievalResult]
}

public protocol TarqixHybridVectorStore: TarqixVectorStore {
    func hybridSearch(query: String, queryVector: [Float], namespace: String, topK: Int,
                      rrfK: Double, metadata: [String: String], identity: TarqixEmbeddingIdentity?,
                      minimumScore: Double) async throws -> [TarqixRetrievalResult]
}

// Byte equality agrees with SQLite BINARY, including canonically equivalent Unicode tenant IDs.
private struct DocumentKey: Hashable {
    let namespace: Data
    let id: Data

    init(_ namespace: String, _ id: String) {
        self.namespace = Data(namespace.utf8)
        self.id = Data(id.utf8)
    }
}

public actor TarqixInMemoryVectorStore: TarqixVectorStore {
    private var entries: [DocumentKey: (TarqixDocument, [TarqixDocumentChunk])] = [:]

    public init() {}

    public func shouldReindex(document: TarqixDocument) -> Bool {
        entries[DocumentKey(document.namespace, document.id)]?.0 != document
    }

    public func upsert(document: TarqixDocument, chunks: [TarqixDocumentChunk]) {
        guard (try? validateBatch(document, chunks)) != nil, !Task.isCancelled else { return }
        entries[DocumentKey(document.namespace, document.id)] = (document, chunks)
    }

    public func delete(documentID: String, namespace: String = "default") {
        entries.removeValue(forKey: DocumentKey(namespace, documentID))
    }

    public func search(queryVector: [Float], namespace: String = "default",
                       topK: Int = 5) -> [TarqixRetrievalResult] {
        (try? vectorSearch(queryVector: queryVector, namespace: namespace, topK: topK,
                           metadata: [:], identity: nil)) ?? []
    }

    public func vectorSearch(queryVector: [Float], namespace: String = "default", topK: Int = 5,
                             metadata: [String: String] = [:],
                             identity: TarqixEmbeddingIdentity? = nil) throws -> [TarqixRetrievalResult] {
        guard topK > 0 else { return [] }
        try validated(queryVector, dimensions: identity?.dimensions ?? queryVector.count)
        var results: [TarqixRetrievalResult] = []
        let scope = Data(namespace.utf8)
        for (key, entry) in entries where key.namespace == scope {
            try Task.checkCancellation()
            guard entry.0.embeddingIdentity == identity,
                  metadata.allSatisfy({ entry.0.metadata[$0.key] == $0.value }) else { continue }
            for chunk in entry.1 {
                guard let vector = chunk.embedding, vector.count == queryVector.count else { continue }
                results.append(.init(chunk: chunk, score: cosine(queryVector, vector)))
            }
        }
        return Array(results.sorted(by: ranked).prefix(topK))
    }
}

public actor TarqixRAGEngine {
    private let embeddingProvider: any TarqixEmbeddingProvider
    private let vectorStore: any TarqixVectorStore
    private var pending: [DocumentKey: UUID] = [:]

    public init(embeddingProvider: any TarqixEmbeddingProvider = TarqixNaturalLanguageEmbeddingProvider(),
                vectorStore: any TarqixVectorStore = TarqixInMemoryVectorStore()) {
        self.embeddingProvider = embeddingProvider
        self.vectorStore = vectorStore
    }

    public func index(_ source: TarqixDocument, chunkSize: Int = 400, overlap: Int = 0) async throws {
        try Task.checkCancellation()
        guard chunkSize > 0, overlap >= 0, overlap < chunkSize else {
            throw TarqixError.invalidInput("Require 0 <= overlap < chunkSize")
        }
        let identity = TarqixEmbeddingIdentity(embeddingProvider)
        let document = TarqixDocument(id: source.id, namespace: source.namespace, title: source.title,
                                      content: source.content, metadata: source.metadata,
                                      embeddingIdentity: identity, chunking: "\(chunkSize):\(overlap)")
        let key = DocumentKey(document.namespace, document.id)
        let token = UUID()
        pending[key] = token
        defer { if pending[key] == token { pending[key] = nil } }
        guard try await vectorStore.shouldReindex(document: document) else { return }

        let text = document.content.trimmingCharacters(in: .whitespacesAndNewlines)
        var start = text.startIndex
        var chunks: [TarqixDocumentChunk] = []
        while start < text.endIndex {
            try Task.checkCancellation()
            guard pending[key] == token else { throw CancellationError() }
            let end = text.index(start, offsetBy: chunkSize, limitedBy: text.endIndex) ?? text.endIndex
            let part = String(text[start..<end])
            let vector = try await embeddingProvider.embed(part)
            try validated(vector, dimensions: identity.dimensions)
            chunks.append(.init(id: "\(document.id)#\(chunks.count)", documentID: document.id,
                                namespace: document.namespace, index: chunks.count, content: part, embedding: vector))
            if end == text.endIndex { break }
            start = text.index(end, offsetBy: -overlap)
        }
        try Task.checkCancellation()
        guard pending[key] == token else { throw CancellationError() }
        try await vectorStore.upsert(document: document, chunks: chunks)
    }

    /// Compatibility convenience for the default namespace. Use the scoped overload for errors.
    public func delete(documentID: String) async {
        try? await delete(documentID: documentID, namespace: "default")
    }

    public func delete(documentID: String, namespace: String) async throws {
        pending[DocumentKey(namespace, documentID)] = nil
        try await vectorStore.delete(documentID: documentID, namespace: namespace)
    }

    public func retrieve(query: String, namespace: String = "default", topK: Int = 5,
                         metadata: [String: String] = [:]) async throws -> [TarqixRetrievalResult] {
        guard topK > 0 else { return [] }
        try Task.checkCancellation()
        let identity = TarqixEmbeddingIdentity(embeddingProvider)
        let vector = try await embeddingProvider.embed(query)
        try Task.checkCancellation()
        try validated(vector, dimensions: identity.dimensions)
        return try await vectorStore.vectorSearch(queryVector: vector, namespace: namespace, topK: topK,
                                                  metadata: metadata, identity: identity)
    }

    /// Combines scoped exact, FTS5 and semantic retrieval on a persistent hybrid store.
    public func retrieveHybrid(query: String, namespace: String = "default", topK: Int = 5,
                               metadata: [String: String] = [:], minimumScore: Double = 0) async throws -> [TarqixRetrievalResult] {
        guard topK > 0 else { return [] }
        guard let hybrid = vectorStore as? any TarqixHybridVectorStore else {
            throw TarqixError.providerUnavailable("Hybrid vector store")
        }
        try Task.checkCancellation()
        let identity = TarqixEmbeddingIdentity(embeddingProvider)
        let vector = try await embeddingProvider.embed(query)
        try Task.checkCancellation()
        try validated(vector, dimensions: identity.dimensions)
        return try await hybrid.hybridSearch(query: query, queryVector: vector, namespace: namespace, topK: topK,
                                             rrfK: 60, metadata: metadata, identity: identity, minimumScore: minimumScore)
    }
}
