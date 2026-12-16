//
// TarqixToolRegistry.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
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
        tools[name]?.descriptor
    }

    /// Returns all registered tools sorted by name.
    public func allTools() -> [TarqixAnyTool] {
        tools.values.map(\.descriptor).sorted { $0.name < $1.name }
    }

    /// Executes a registered tool with JSON-encoded arguments after validating permissions.
    public func execute(
        toolName: String,
        arguments: [String: String],
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll
    ) async throws -> TarqixToolCallResult {
        try await execute(
            toolName: toolName,
            structuredArguments: arguments.mapValues { .string($0) },
            permissionEvaluator: permissionEvaluator
        )
    }

    public func execute(
        toolName: String,
        structuredArguments: [String: TarqixJSONValue],
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll
    ) async throws -> TarqixToolCallResult {
        try await dispatch(
            toolName: toolName,
            structuredArguments: structuredArguments,
            permissionEvaluator: permissionEvaluator
        ) { tool in
            guard !tool.requiresConfirmation else {
                throw TarqixError.confirmationRequired(toolName: toolName, summary: "Confirm execution of '\(toolName)'")
            }
            return nil
        }
    }

    /// The package dispatcher binds host approval to an immutable registration snapshot.
    package func dispatch(
        toolName: String,
        arguments: [String: String],
        permissionEvaluator: TarqixToolPermissionEvaluator,
        authorize: @Sendable (TarqixAnyTool) async throws -> TarqixToolCallResult?
    ) async throws -> TarqixToolCallResult {
        try await dispatch(
            toolName: toolName,
            structuredArguments: arguments.mapValues { .string($0) },
            permissionEvaluator: permissionEvaluator,
            authorize: authorize
        )
    }

    /// Structured JSON dispatcher preserving `TarqixJSONValue` types and enforcing `tool.inputSchema`.
    package func dispatch(
        toolName: String,
        structuredArguments: [String: TarqixJSONValue],
        permissionEvaluator: TarqixToolPermissionEvaluator,
        authorize: @Sendable (TarqixAnyTool) async throws -> TarqixToolCallResult?
    ) async throws -> TarqixToolCallResult {
        try Task.checkCancellation()

        guard let tool = tools[toolName] else {
            throw TarqixError.toolNotFound(toolName)
        }

        for required in tool.requiredArguments {
            if let value = structuredArguments[required] {
                if case .string(let s) = value, s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    throw TarqixError.invalidToolArguments(
                        toolName: toolName,
                        reason: "Missing required argument '\(required)'."
                    )
                }
                continue
            }
            throw TarqixError.invalidToolArguments(
                toolName: toolName,
                reason: "Missing required argument '\(required)'."
            )
        }

        if !tool.inputSchema.schemaProperties.isEmpty || !tool.inputSchema.required.isEmpty {
            let schemaErrors = tool.inputSchema.validate(.object(structuredArguments))
            if !schemaErrors.isEmpty {
                throw TarqixError.invalidToolArguments(
                    toolName: toolName,
                    reason: schemaErrors.joined(separator: "; ")
                )
            }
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

        try Task.checkCancellation()
        // Decode before reserving an idempotency key or asking the host for approval.
        let invocation = try tool.prepare(JSONEncoder().encode(structuredArguments))
        if let reconciled = try await authorize(tool.descriptor) { return reconciled }
        try Task.checkCancellation()
        guard tools[toolName]?.registrationID == tool.registrationID else {
            throw TarqixError.toolNotFound(toolName)
        }
        let start = ContinuousClock.now
        let (outputJSON, summary) = try await withThrowingTaskGroup(of: (String, String).self) { group in
            defer { group.cancelAll() }
            group.addTask {
                try Task.checkCancellation()
                return try await invocation()
            }
            group.addTask {
                try await Task.sleep(for: .seconds(tool.timeoutSeconds))
                throw TarqixError.timeout(seconds: tool.timeoutSeconds)
            }
            return try await group.next()!
        }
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
