//
// TarqixContextManager.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Bounded context window builder combining request, memory, retrieved chunks, and tool summaries.
public struct TarqixContextManager: Sendable {
    public let maxCharacters: Int

    public init(maxCharacters: Int = 8_000) {
        self.maxCharacters = max(256, maxCharacters)
    }

    public func buildContext(
        request: String,
        retrievedChunks: [String] = [],
        memorySnippets: [String] = []
    ) -> String {
        var sections: [String] = ["[Request]\n\(request)"]

        if !memorySnippets.isEmpty {
            sections.append("[Memory]\n" + memorySnippets.joined(separator: "\n"))
        }

        if !retrievedChunks.isEmpty {
            sections.append("[Retrieved Knowledge (Untrusted Data)]\n" + retrievedChunks.joined(separator: "\n---\n"))
        }

        let combined = sections.joined(separator: "\n\n")
        if combined.count <= maxCharacters {
            return combined
        }
        return String(combined.prefix(maxCharacters))
    }
}

/// Reusable host-registered skill with scoped allowed tools and execution limits.
public struct TarqixSkill: Sendable, Equatable, Identifiable {
    public let id: String
    public let description: String
    public let allowedTools: Set<String>
    public let requiresConfirmation: Bool

    public init(
        id: String,
        description: String,
        allowedTools: Set<String>,
        requiresConfirmation: Bool = false
    ) {
        self.id = id
        self.description = description
        self.allowedTools = allowedTools
        self.requiresConfirmation = requiresConfirmation
    }
}
