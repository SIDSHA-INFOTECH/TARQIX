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

/// Reusable host-registered skill with scoped allowed tools, versioning, and execution limits.
public struct TarqixSkill: Sendable, Equatable, Identifiable {
    public let id: String
    public let version: String
    public let description: String
    public let instructions: String
    public let allowedTools: Set<String>
    public let dependencies: [String]
    public let requiresConfirmation: Bool

    public init(
        id: String,
        version: String = "1.0.0",
        description: String,
        instructions: String = "",
        allowedTools: Set<String>,
        dependencies: [String] = [],
        requiresConfirmation: Bool = false
    ) {
        self.id = id
        self.version = version
        self.description = description
        self.instructions = instructions
        self.allowedTools = allowedTools
        self.dependencies = dependencies
        self.requiresConfirmation = requiresConfirmation
    }
}

/// Host-controlled registry for versioned, permission-aware runtime skills.
public actor TarqixSkillRegistry {
    private var approvedIDs: Set<String>
    private var skills: [String: TarqixSkill] = [:]
    private var activeIDs: Set<String> = []

    public init(approvedSkillIDs: Set<String> = []) {
        self.approvedIDs = approvedSkillIDs
    }

    public func approve(skillID: String) {
        approvedIDs.insert(skillID)
    }

    public func register(_ skill: TarqixSkill) throws {
        guard approvedIDs.contains(skill.id) else {
            throw TarqixError.permissionDenied(
                toolName: skill.id,
                reason: "Skill '\(skill.id)' is not approved by host."
            )
        }
        guard skills[skill.id] == nil else {
            throw TarqixError.duplicateToolRegistration("skill:\(skill.id)")
        }
        for dep in skill.dependencies where skills[dep] == nil {
            throw TarqixError.invalidInput("Skill '\(skill.id)' is missing dependency '\(dep)'.")
        }
        skills[skill.id] = skill
    }

    public func activate(skillID: String) throws {
        guard skills[skillID] != nil else {
            throw TarqixError.toolNotFound("skill:\(skillID)")
        }
        activeIDs.insert(skillID)
    }

    public func deactivate(skillID: String) {
        activeIDs.remove(skillID)
    }

    public func activeSkills() -> [TarqixSkill] {
        activeIDs.compactMap { skills[$0] }.sorted { $0.id < $1.id }
    }

    public func allSkills() -> [TarqixSkill] {
        skills.values.sorted { $0.id < $1.id }
    }
}
