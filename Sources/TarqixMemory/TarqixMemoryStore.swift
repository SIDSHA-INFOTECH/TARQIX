//
// TarqixMemoryStore.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Role of a conversation memory entry.
public enum TarqixMemoryRole: String, Sendable, Codable, Equatable {
    case user
    case assistant
    case tool
}

/// A single entry stored in session memory.
public struct TarqixMemoryEntry: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let sessionID: String
    public let role: TarqixMemoryRole
    public let content: String
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        sessionID: String,
        role: TarqixMemoryRole,
        content: String,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.sessionID = sessionID
        self.role = role
        self.content = content
        self.timestamp = timestamp
    }
}

/// Retention and context-limit policy for session memory.
public struct TarqixRetentionPolicy: Sendable, Equatable {
    public let maxEntriesPerSession: Int

    public init(maxEntriesPerSession: Int = 50) {
        self.maxEntriesPerSession = max(1, maxEntriesPerSession)
    }

    public static let `default` = TarqixRetentionPolicy()
}

/// Replaceable persistence contract for conversation history and context.
public protocol TarqixMemoryStore: Sendable {
    func append(_ entry: TarqixMemoryEntry) async throws
    func entries(for sessionID: String) async throws -> [TarqixMemoryEntry]
    func clear(sessionID: String) async throws
    func export(sessionID: String) async throws -> Data
}

/// Default in-memory `actor` implementation of `TarqixMemoryStore`.
public actor TarqixInMemoryStore: TarqixMemoryStore {
    private var sessions: [String: [TarqixMemoryEntry]] = [:]
    private let policy: TarqixRetentionPolicy

    public init(policy: TarqixRetentionPolicy = .default) {
        self.policy = policy
    }

    public func append(_ entry: TarqixMemoryEntry) async throws {
        var list = sessions[entry.sessionID, default: []]
        list.append(entry)
        if list.count > policy.maxEntriesPerSession {
            list.removeFirst(list.count - policy.maxEntriesPerSession)
        }
        sessions[entry.sessionID] = list
    }

    public func entries(for sessionID: String) async throws -> [TarqixMemoryEntry] {
        sessions[sessionID, default: []]
    }

    public func clear(sessionID: String) async throws {
        sessions.removeValue(forKey: sessionID)
    }

    public func export(sessionID: String) async throws -> Data {
        let list = sessions[sessionID, default: []]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(list)
    }
}

import TarqixCore
import TarqixRAG

/// Open one store per host account. Authorization is checked on every operation,
/// including exports. Use a single writer per file.
public actor TarqixFileMemoryStore: TarqixMemoryStore {
    private let file: URL
    private let policy: TarqixRetentionPolicy
    private let authorize: @Sendable (String) -> Bool

    public init(file: URL, policy: TarqixRetentionPolicy = .default,
                authorize: @escaping @Sendable (String) -> Bool) throws {
        guard file.isFileURL else { throw TarqixError.invalidInput("Expected a local memory file") }
        self.file = file
        self.policy = policy
        self.authorize = authorize
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    private func read() throws -> [String: [TarqixMemoryEntry]] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        return try JSONDecoder().decode([String: [TarqixMemoryEntry]].self, from: Data(contentsOf: file))
    }

    private func persist(_ sessions: [String: [TarqixMemoryEntry]]) throws {
        try JSONEncoder().encode(sessions).write(to: file, options: [.atomic, .completeFileProtection])
    }

    private func check(_ id: String) throws {
        guard authorize(id) else { throw TarqixError.permissionDenied(toolName: "memory", reason: "Session unavailable") }
    }

    public func append(_ entry: TarqixMemoryEntry) throws {
        try check(entry.sessionID)
        var sessions = try read()
        var list = sessions[entry.sessionID, default: []]
        list.removeAll { $0.id == entry.id }
        list.append(entry)
        sessions[entry.sessionID] = Array(list.suffix(policy.maxEntriesPerSession))
        try persist(sessions)
    }

    public func entries(for sessionID: String) throws -> [TarqixMemoryEntry] {
        try check(sessionID)
        return try read()[sessionID, default: []].filter { $0.sessionID == sessionID }
    }

    public func clear(sessionID: String) throws {
        try check(sessionID)
        var sessions = try read()
        sessions[sessionID] = nil
        try persist(sessions)
    }

    public func export(sessionID: String) throws -> Data {
        try JSONEncoder().encode(entries(for: sessionID))
    }

    /// The transient index exists only for this authorized search. Recheck the
    /// original entries after embedding so deletion and retention win races.
    public func search(_ query: String, sessionID: String, limit: Int = 5,
                       provider: any TarqixEmbeddingProvider = TarqixNaturalLanguageEmbeddingProvider()) async throws -> [TarqixMemoryEntry] {
        let snapshot = try entries(for: sessionID)
        guard !snapshot.isEmpty, limit > 0 else { return [] }
        let engine = TarqixRAGEngine(embeddingProvider: provider)
        for entry in snapshot {
            try check(sessionID)
            try await engine.index(.init(id: entry.id.uuidString, namespace: sessionID, title: "", content: entry.content),
                                   chunkSize: max(1, entry.content.count))
        }
        let hits = try await engine.retrieve(query: query, namespace: sessionID, topK: limit)
        let current = try entries(for: sessionID)
        return hits.compactMap { hit in
            snapshot.first { $0.id.uuidString == hit.chunk.documentID && current.contains($0) }
        }
    }
}
