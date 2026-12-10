//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
@_exported import TarqixCore
@_exported import TarqixTools
@_exported import TarqixLocal
@_exported import TarqixPrompt
@_exported import TarqixAgents

/// Primary public facade for TarqixKit.
/// Coordinates input validation, prompt refinement, intent recognition, permission checks, and orchestrated tool execution.
public actor TarqixAgent {
    public let configuration: TarqixConfiguration
    private let registry: TarqixToolRegistry
    private let localProvider: TarqixLocalProvider
    private let promptRefiner: TarqixPromptRefiner
    private let orchestrator: TarqixOrchestrator
    private var permissionEvaluator: TarqixToolPermissionEvaluator

    public init(
        configuration: TarqixConfiguration = .offlineFirst,
        localRules: [TarqixLocalIntentRule] = [],
        promptContext: TarqixPromptContext = TarqixPromptContext(),
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll
    ) {
        self.configuration = configuration
        let registry = TarqixToolRegistry()
        self.registry = registry
        self.localProvider = TarqixLocalProvider(rules: localRules)
        self.promptRefiner = TarqixPromptRefiner(context: promptContext)
        self.orchestrator = TarqixOrchestrator(registry: registry, configuration: configuration)
        self.permissionEvaluator = permissionEvaluator
    }

    /// Registers a typed host tool.
    public func register<Input: Codable & Sendable, Output: Codable & Sendable>(
        _ tool: TarqixTool<Input, Output>
    ) async throws {
        try await registry.register(tool)
    }

    /// Registers a deterministic local intent rule.
    public func registerIntentRule(_ rule: TarqixLocalIntentRule) async {
        await localProvider.registerRule(rule)
    }

    /// Updates the host permission evaluator.
    public func setPermissionEvaluator(_ evaluator: TarqixToolPermissionEvaluator) {
        self.permissionEvaluator = evaluator
    }

    /// Returns all registered tools.
    public func registeredTools() async -> [TarqixAnyTool] {
        await registry.allTools()
    }

    /// Executes a natural-language command through the offline-first agentic pipeline.
    public func execute(_ input: String) async throws -> TarqixResponse {
        try await execute(TarqixRequest(input: input))
    }

    /// Executes a structured `TarqixRequest` (supporting single and multi-intent commands).
    public func execute(_ request: TarqixRequest) async throws -> TarqixResponse {
        let start = ContinuousClock.now
        try Task.checkCancellation()

        let refined = try promptRefiner.refine(request.input)
        var steps: [TarqixExecutionStep] = []

        for (index, segment) in refined.segments.enumerated() {
            guard let match = await localProvider.recognize(input: segment.normalizedSegment) else {
                throw TarqixError.unsupportedIntent(segment.normalizedSegment)
            }
            let tool = await registry.tool(named: match.toolName)
            let requiresConfirmation = (tool?.confirmationPolicy == .always)
                || (tool?.confirmationPolicy == .destructiveOnly && tool?.sideEffect == .destructive)

            steps.append(
                TarqixExecutionStep(
                    index: index,
                    intent: match.intent,
                    toolName: match.toolName,
                    arguments: match.arguments,
                    requiresConfirmation: requiresConfirmation
                )
            )
        }

        try Task.checkCancellation()

        let plan = TarqixExecutionPlan(steps: steps)
        let toolResults = try await orchestrator.execute(
            plan: plan,
            permissionEvaluator: permissionEvaluator
        )

        let elapsed = start.duration(to: ContinuousClock.now)
        let ms = Double(elapsed.components.seconds) * 1000.0
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0

        let combinedText = toolResults.map(\.summary).joined(separator: "\n")

        return TarqixResponse(
            requestID: request.id,
            text: combinedText,
            intent: steps.first?.intent,
            toolResults: toolResults,
            providerID: localProvider.id,
            state: .completed,
            durationMilliseconds: ms
        )
    }

    /// Streams execution lifecycle events for a natural-language command.
    public nonisolated func stream(_ input: String) -> AsyncThrowingStream<TarqixExecutionEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    continuation.yield(.stateChanged(.validating))
                    let response = try await self.execute(input)
                    if let intent = response.intent {
                        continuation.yield(.intentRecognized(intent))
                    }
                    for result in response.toolResults {
                        continuation.yield(.toolStarted(result.toolName))
                        continuation.yield(.toolCompleted(result))
                    }
                    continuation.yield(.textDelta(response.text))
                    continuation.yield(.stateChanged(.completed))
                    continuation.yield(.completed(response))
                    continuation.finish()
                } catch let error as TarqixError {
                    continuation.yield(.failed(error))
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
