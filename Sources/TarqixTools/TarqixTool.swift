//
// TarqixTool.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Type-erased representation of a registered tool.
public struct TarqixAnyTool: Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let sideEffect: TarqixToolSideEffect
    public let confirmationPolicy: TarqixToolConfirmationPolicy
    public let requiredArguments: [String]
    public let inputSchema: TarqixJSONSchema
    public let timeoutSeconds: Double
    package let registrationID = UUID()
    public var requiresConfirmation: Bool {
        confirmationPolicy == .always || (confirmationPolicy == .destructiveOnly && sideEffect == .destructive)
    }
    typealias Invocation = @Sendable () async throws -> (outputJSON: String, summary: String)
    private var prepareHandler: @Sendable (Data) throws -> Invocation

    /// Discovery exposes the schema without transferring execution authority.
    var descriptor: TarqixAnyTool {
        var copy = self
        copy.prepareHandler = { [name] _ in
            throw TarqixError.permissionDenied(toolName: name, reason: "Invoke registered tools through the runtime.")
        }
        return copy
    }

    public init<Input: Codable & Sendable, Output: Codable & Sendable>(
        _ tool: TarqixTool<Input, Output>
    ) {
        self.id = tool.id
        self.name = tool.name
        self.description = tool.description
        self.sideEffect = tool.sideEffect
        self.confirmationPolicy = tool.confirmationPolicy
        self.requiredArguments = tool.requiredArguments
        self.inputSchema = tool.inputSchema
        self.timeoutSeconds = tool.timeoutSeconds
        self.prepareHandler = { data in
            let decoder = JSONDecoder()
            let input: Input
            do {
                input = try decoder.decode(Input.self, from: data)
            } catch {
                throw TarqixError.invalidToolArguments(
                    toolName: tool.name,
                    reason: error.localizedDescription
                )
            }

            return {
                let output: Output
                do {
                    output = try await tool.handler(input)
                } catch is CancellationError {
                    throw CancellationError()
                } catch let tarqixError as TarqixError {
                    throw tarqixError
                } catch {
                    throw TarqixError.toolExecutionFailed(
                        toolName: tool.name,
                        reason: error.localizedDescription
                    )
                }

                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                let encoded = try encoder.encode(output)
                let json = String(data: encoded, encoding: .utf8) ?? "{}"
                let summary = tool.summaryBuilder?(output) ?? "Executed \(tool.name) successfully."
                return (json, summary)
            }
        }
    }

    public func invoke(argumentsData: Data) async throws -> (outputJSON: String, summary: String) {
        guard !requiresConfirmation else {
            throw TarqixError.confirmationRequired(toolName: name, summary: "Confirm execution of '\(name)'")
        }
        try Task.checkCancellation()
        return try await prepare(argumentsData)()
    }

    func prepare(_ data: Data) throws -> Invocation {
        try prepareHandler(data)
    }
}

/// Strongly typed tool definition with `Codable` and `Sendable` input/output models.
public struct TarqixTool<Input: Codable & Sendable, Output: Codable & Sendable>: Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let sideEffect: TarqixToolSideEffect
    public let confirmationPolicy: TarqixToolConfirmationPolicy
    public let requiredArguments: [String]
    public let inputSchema: TarqixJSONSchema
    public let timeoutSeconds: Double
    public let handler: @Sendable (Input) async throws -> Output
    public let summaryBuilder: (@Sendable (Output) -> String)?

    public init(
        id: String? = nil,
        name: String,
        description: String,
        sideEffect: TarqixToolSideEffect = .localMutation,
        confirmationPolicy: TarqixToolConfirmationPolicy = .none,
        requiredArguments: [String] = [],
        inputSchema: TarqixJSONSchema? = nil,
        timeoutSeconds: Double = 15.0,
        summaryBuilder: (@Sendable (Output) -> String)? = nil,
        handler: @escaping @Sendable (Input) async throws -> Output
    ) {
        self.id = id ?? name
        self.name = name
        self.description = description
        self.sideEffect = sideEffect
        self.confirmationPolicy = confirmationPolicy
        self.requiredArguments = requiredArguments
        self.inputSchema = inputSchema ?? TarqixJSONSchema(
            type: "object",
            schemaProperties: Dictionary(uniqueKeysWithValues: requiredArguments.map { ($0, TarqixJSONSchema(type: "string")) }),
            required: requiredArguments
        )
        self.timeoutSeconds = timeoutSeconds.isFinite ? min(86_400, max(0.5, timeoutSeconds)) : 15
        self.summaryBuilder = summaryBuilder
        self.handler = handler
    }
}
