//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import TarqixCore
import TarqixTools

/// Configurable execution budgets for the Runtime Agent Harness.
public struct TarqixHarnessBudget: Sendable, Equatable {
    public let maxReasoningIterations: Int
    public let maxRetrievalIterations: Int
    public let maxExecutionSteps: Int
    public let maxToolCalls: Int
    public let maxRetries: Int
    public let maxDurationSeconds: Double

    public init(
        maxReasoningIterations: Int = 6,
        maxRetrievalIterations: Int = 3,
        maxExecutionSteps: Int = 8,
        maxToolCalls: Int = 8,
        maxRetries: Int = 2,
        maxDurationSeconds: Double = 30.0
    ) {
        self.maxReasoningIterations = max(1, maxReasoningIterations)
        self.maxRetrievalIterations = max(1, maxRetrievalIterations)
        self.maxExecutionSteps = max(1, maxExecutionSteps)
        self.maxToolCalls = max(1, maxToolCalls)
        self.maxRetries = max(0, maxRetries)
        self.maxDurationSeconds = max(1.0, maxDurationSeconds)
    }

    public static let `default` = TarqixHarnessBudget()
}

/// Structured decision produced during bounded Harness reasoning.
public enum TarqixHarnessDecision: Sendable, Equatable {
    case respond(String)
    case retrieveKnowledge(query: String)
    case requestClarification(String)
    case invokeTool(toolName: String, arguments: [String: String])
    case awaitConfirmation(toolName: String, summary: String)
    case complete(String)
    case fail(TarqixError)
}

/// Runtime Agent Harness coordinating state transitions, budgets, loop detection, and tool dispatch.
public actor TarqixHarnessEngine {
    public private(set) var state: TarqixExecutionState = .idle
    public let budget: TarqixHarnessBudget
    private let registry: TarqixToolRegistry

    public init(
        registry: TarqixToolRegistry,
        budget: TarqixHarnessBudget = .default
    ) {
        self.registry = registry
        self.budget = budget
    }

    /// Executes a bounded reasoning loop driven by a decision provider.
    public func run(
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll,
        decide: @Sendable (_ iteration: Int, _ history: [TarqixToolCallResult]) async throws -> TarqixHarnessDecision
    ) async throws -> (text: String, toolResults: [TarqixToolCallResult]) {
        state = .validating
        var history: [TarqixToolCallResult] = []
        var toolCallCount = 0
        var lastActionSignature: String?

        for iteration in 0..<budget.maxReasoningIterations {
            try Task.checkCancellation()
            state = .planning

            let decision = try await decide(iteration, history)
            switch decision {
            case .respond(let text), .complete(let text):
                state = .completed
                return (text, history)

            case .requestClarification(let prompt):
                state = .completed
                return (prompt, history)

            case .retrieveKnowledge:
                state = .resolvingContext
                continue

            case .awaitConfirmation(let toolName, let summary):
                state = .awaitingConfirmation
                throw TarqixError.confirmationRequired(toolName: toolName, summary: summary)

            case .fail(let error):
                state = .failed
                throw error

            case .invokeTool(let toolName, let arguments):
                let signature = "\(toolName):\(arguments.sorted(by: { $0.key < $1.key }).description)"
                if signature == lastActionSignature {
                    state = .failed
                    throw TarqixError.invalidInput("Repeated-action loop detected for tool '\(toolName)'.")
                }
                lastActionSignature = signature

                toolCallCount += 1
                guard toolCallCount <= budget.maxToolCalls else {
                    state = .failed
                    throw TarqixError.invalidInput("Tool call budget exceeded (\(budget.maxToolCalls)).")
                }

                state = .executing
                let result = try await registry.execute(
                    toolName: toolName,
                    arguments: arguments,
                    permissionEvaluator: permissionEvaluator
                )
                state = .verifying
                history.append(result)
            }
        }

        state = .failed
        throw TarqixError.invalidInput("Reasoning iteration budget exceeded (\(budget.maxReasoningIterations)).")
    }
}
