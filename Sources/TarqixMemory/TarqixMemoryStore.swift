//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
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
