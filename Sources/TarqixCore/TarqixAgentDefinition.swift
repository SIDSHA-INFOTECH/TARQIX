// TarqixAgentDefinition.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation

/// Lightweight JSON Schema descriptor for tool inputs/outputs.
public struct TarqixJSONSchema: Sendable, Codable, Equatable {
    public let type: String
    public let properties: [String: String]
    public let required: [String]

    public init(
        type: String = "object",
        properties: [String: String] = [:],
        required: [String] = []
    ) {
        self.type = type
        self.properties = properties
        self.required = required
    }
}

/// Declarative definition for a local or specialist agent.
public struct TarqixAgentDefinition: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let instructions: String
    public let allowedTools: Set<String>
    public let maxSteps: Int

    public init(
        id: String,
        name: String,
        instructions: String,
        allowedTools: Set<String> = [],
        maxSteps: Int = 8
    ) {
        self.id = id
        self.name = name
        self.instructions = instructions
        self.allowedTools = allowedTools
        self.maxSteps = max(1, maxSteps)
    }
}
