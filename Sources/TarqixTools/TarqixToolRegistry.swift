//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import TarqixCore

/// Thread-safe actor managing registered tools and enforcing validation and permission policies.
public actor TarqixToolRegistry {
    private var tools: [String: TarqixAnyTool] = [:]

    public init() {}

    /// Registers a typed tool. Throws `TarqixError.duplicateToolRegistration` if a tool with the same name exists.
    public func register<Input: Codable & Sendable, Output: Codable & Sendable>(
        _ tool: TarqixTool<Input, Output>
    ) throws {
        guard tools[tool.name] == nil else {
            throw TarqixError.duplicateToolRegistration(tool.name)
        }
        tools[tool.name] = TarqixAnyTool(tool)
    }

    /// Unregisters a tool by name.
    public func unregister(name: String) {
        tools.removeValue(forKey: name)
    }

    /// Returns a registered tool by name, if present.
    public func tool(named name: String) -> TarqixAnyTool? {
        tools[name]
    }

    /// Returns all registered tools sorted by name.
    public func allTools() -> [TarqixAnyTool] {
        tools.values.sorted { $0.name < $1.name }
    }

    /// Executes a registered tool with JSON-encoded arguments after validating permissions.
    public func execute(
        toolName: String,
        arguments: [String: String],
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll
    ) async throws -> TarqixToolCallResult {
        try Task.checkCancellation()

        guard let tool = tools[toolName] else {
            throw TarqixError.toolNotFound(toolName)
        }

        for required in tool.requiredArguments {
            if let value = arguments[required], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            throw TarqixError.invalidToolArguments(
                toolName: toolName,
                reason: "Missing required argument '\(required)'."
            )
        }

        let permitted = await permissionEvaluator.isPermitted(
            toolName: toolName,
            sideEffect: tool.sideEffect
        )
        guard permitted else {
            throw TarqixError.permissionDenied(
                toolName: toolName,
                reason: "Host permission policy denied execution."
            )
        }

        let start = ContinuousClock.now
        let data = try JSONEncoder().encode(arguments)
        let (outputJSON, summary) = try await tool.invoke(argumentsData: data)
        let elapsed = start.duration(to: ContinuousClock.now)
        let ms = Double(elapsed.components.seconds) * 1000.0
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0

        return TarqixToolCallResult(
            toolName: toolName,
            success: true,
            outputJSON: outputJSON,
            summary: summary,
            durationMilliseconds: ms
        )
    }
}
