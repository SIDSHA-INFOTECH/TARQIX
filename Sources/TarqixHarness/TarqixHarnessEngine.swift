//
// TarqixHarnessEngine.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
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
        self.maxDurationSeconds = maxDurationSeconds.isFinite ? min(86_400, max(1.0, maxDurationSeconds)) : 30
    }

    public static let `default` = TarqixHarnessBudget()
}

/// Structured decision produced during bounded Harness reasoning.
public enum TarqixHarnessDecision: Sendable, Equatable {
    case respond(String)
    case retrieveKnowledge(query: String)
    case requestClarification(String)
    case invokeTool(toolName: String, arguments: [String: String])
    case invokeStructuredTool(toolName: String, arguments: [String: TarqixJSONValue])
    case awaitConfirmation(toolName: String, summary: String)
    case complete(String)
    case fail(TarqixError)
}

public struct TarqixKnowledgeSource: Sendable, Equatable {
    public let id: String
    public let text: String
    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

public typealias TarqixEventSink = @Sendable (TarqixExecutionEvent) -> Void
public typealias TarqixRetriever = @Sendable (String) async throws -> [TarqixKnowledgeSource]

/// One active execution per engine. Independent agent requests each receive their own engine.
public actor TarqixHarnessEngine {
    public private(set) var state: TarqixExecutionState = .idle
    public let budget: TarqixHarnessBudget
    private let registry: TarqixToolRegistry
    private let journal: TarqixMutationJournal
    private let routingPolicy: TarqixRoutingPolicy
    private var running = false

    public init(
        registry: TarqixToolRegistry,
        budget: TarqixHarnessBudget = .default,
        routingPolicy: TarqixRoutingPolicy = .localOnly,
        journal: TarqixMutationJournal = TarqixMutationJournal()
    ) {
        self.registry = registry
        self.budget = budget
        self.routingPolicy = routingPolicy
        self.journal = journal
    }

    public typealias Result = (text: String, toolResults: [TarqixToolCallResult])
    public typealias Decision = @Sendable (Int, [TarqixToolCallResult], [TarqixKnowledgeSource]) async throws -> TarqixHarnessDecision
    package typealias Approval = @Sendable (TarqixAnyTool, [TarqixToolCallResult]) async throws -> Bool

    public func run(
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll,
        decide: @escaping @Sendable (Int, [TarqixToolCallResult]) async throws -> TarqixHarnessDecision
    ) async throws -> Result {
        try await runWithContext(permissionEvaluator: permissionEvaluator) { iteration, history, _ in
            try await decide(iteration, history)
        }
    }

    public func runWithContext(
        requestID: UUID = UUID(),
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll,
        skill: TarqixSkill? = nil,
        retrieve: TarqixRetriever? = nil,
        emit: @escaping TarqixEventSink = { _ in },
        decide: @escaping Decision
    ) async throws -> Result {
        try await execute(requestID: requestID, priorResults: [], permissionEvaluator: permissionEvaluator,
                          skill: skill, retrieve: retrieve, emit: emit, approve: { _, _ in false }, decide: decide)
    }

    private func transition(_ next: TarqixExecutionState, _ emit: TarqixEventSink) {
        // Only the loop may advance active states. Terminal error exits are legal
        // at any suspension point, including immediately after validation.
        switch (state, next) {
        case (.idle, .validating), (.completed, .validating), (.failed, .validating),
             (.cancelled, .validating), (.awaitingConfirmation, .validating),
             (.validating, .planning), (.planning, .resolvingContext), (.resolvingContext, .planning),
             (.planning, .executing), (.executing, .executing), (.executing, .verifying),
             (.verifying, .planning), (.planning, .completed),
             (_, .failed), (_, .cancelled), (_, .awaitingConfirmation):
            state = next
            emit(.stateChanged(next))
        default:
            assertionFailure("Invalid execution state transition.")
        }
    }

    package func execute(
        requestID: UUID, priorResults: [TarqixToolCallResult], permissionEvaluator: TarqixToolPermissionEvaluator,
        skill: TarqixSkill? = nil, retrieve: TarqixRetriever? = nil, emit: @escaping TarqixEventSink,
        approve: @escaping Approval, decide: @escaping Decision
    ) async throws -> Result {
        guard !running else { throw TarqixError.invalidInput("Harness already running.") }
        running = true
        defer { running = false }
        transition(.validating, emit)
        do {
            let result = try await withThrowingTaskGroup(of: Result.self) { group in
                defer { group.cancelAll() }
                group.addTask {
                    try await self.loop(requestID: requestID, priorResults: priorResults,
                                        permissionEvaluator: permissionEvaluator, skill: skill, retrieve: retrieve,
                                        emit: emit, approve: approve, decide: decide)
                }
                group.addTask { [budget] in
                    try await Task.sleep(for: .seconds(budget.maxDurationSeconds))
                    throw TarqixError.timeout(seconds: budget.maxDurationSeconds)
                }
                return try await group.next()!
            }
            try Task.checkCancellation()
            transition(.completed, emit)
            return result
        } catch {
            switch error {
            case TarqixError.confirmationRequired: transition(.awaitingConfirmation, emit)
            case is CancellationError, TarqixError.cancelled: transition(.cancelled, emit)
            default: transition(.failed, emit)
            }
            throw error
        }
    }

    private func loop(
        requestID: UUID, priorResults: [TarqixToolCallResult], permissionEvaluator: TarqixToolPermissionEvaluator,
        skill: TarqixSkill?, retrieve: TarqixRetriever?, emit: @escaping TarqixEventSink,
        approve: @escaping Approval, decide: @escaping Decision
    ) async throws -> Result {
        var history = priorResults
        var calls = history.count
        var steps = history.count
        var retries = 0
        var queries = Set<String>()
        var sources: [TarqixKnowledgeSource] = []
        var seen = Set<Data>()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        for iteration in 0..<budget.maxReasoningIterations {
            try Task.checkCancellation()
            transition(.planning, emit)
            let decision = try await decide(iteration, history, sources)
            try Task.checkCancellation()
            switch decision {
            case .respond(let text), .complete(let text), .requestClarification(let text):
                return (text, history)
            case .awaitConfirmation(let name, let summary):
                throw TarqixError.confirmationRequired(toolName: name, summary: summary)
            case .fail(let error): throw error
            case .retrieveKnowledge(let query):
                guard let retrieve else { throw TarqixError.providerUnavailable("retrieval") }
                guard steps < budget.maxExecutionSteps, queries.count < budget.maxRetrievalIterations,
                      queries.insert(query).inserted else {
                    throw TarqixError.invalidInput("Repeated query or retrieval budget exceeded.")
                }
                steps += 1
                transition(.resolvingContext, emit)
                for source in try await retrieve(query) where !sources.contains(where: { $0.id == source.id }) {
                    sources.append(source)
                }
            case .invokeTool(let name, let arguments):
                let structured = arguments.mapValues { TarqixJSONValue.string($0) }
                guard steps < budget.maxExecutionSteps else { throw TarqixError.invalidInput("Step budget exceeded.") }
                guard seen.insert(try encoder.encode([name: structured])).inserted else {
                    throw TarqixError.invalidInput("Repeated-action loop detected for tool '\(name)'.")
                }
                guard skill?.allowedTools.contains(name) ?? true else {
                    throw TarqixError.permissionDenied(toolName: name, reason: "Tool outside skill scope.")
                }
                guard let registered = await registry.tool(named: name) else { throw TarqixError.toolNotFound(name) }
                if routingPolicy == .localOnly && registered.sideEffect == .externalMutation {
                    throw TarqixError.permissionDenied(toolName: name, reason: "External mutation forbidden offline.")
                }
                steps += 1
                while true {
                    try Task.checkCancellation()
                    guard calls < budget.maxToolCalls else { throw TarqixError.invalidInput("Tool call budget exceeded.") }
                    calls += 1
                    transition(.executing, emit)
                    do {
                        let result = try await registry.dispatch(toolName: name, structuredArguments: structured,
                                                                 permissionEvaluator: permissionEvaluator) { [history, journal] tool in
                            guard tool.registrationID == registered.registrationID else { throw TarqixError.toolNotFound(name) }
                            let confirmed = try await approve(tool, history)
                            if (tool.requiresConfirmation || skill?.requiresConfirmation == true) && !confirmed {
                                throw TarqixError.confirmationRequired(toolName: name, summary: "Confirm execution of '\(name)'")
                            }
                            try Task.checkCancellation()
                            if tool.sideEffect != .readOnly,
                               let prior = try await journal.reserve(requestID: requestID, step: history.count,
                                                                     name: name, structuredArguments: structured) {
                                return prior
                            }
                            emit(.toolStarted(name))
                            return nil
                        }
                        try Task.checkCancellation()
                        transition(.verifying, emit)
                        guard result.success, result.toolName == name else {
                            throw TarqixError.toolExecutionFailed(toolName: name, reason: "Result verification failed.")
                        }
                        history.append(result)
                        emit(.toolCompleted(result))
                        break
                    } catch TarqixError.toolExecutionFailed where registered.sideEffect == .readOnly && retries < budget.maxRetries {
                        retries += 1
                    }
                }
            case .invokeStructuredTool(let name, let structured):
                guard steps < budget.maxExecutionSteps else { throw TarqixError.invalidInput("Step budget exceeded.") }
                guard seen.insert(try encoder.encode([name: structured])).inserted else {
                    throw TarqixError.invalidInput("Repeated-action loop detected for tool '\(name)'.")
                }
                guard skill?.allowedTools.contains(name) ?? true else {
                    throw TarqixError.permissionDenied(toolName: name, reason: "Tool outside skill scope.")
                }
                guard let registered = await registry.tool(named: name) else { throw TarqixError.toolNotFound(name) }
                if routingPolicy == .localOnly && registered.sideEffect == .externalMutation {
                    throw TarqixError.permissionDenied(toolName: name, reason: "External mutation forbidden offline.")
                }
                steps += 1
                while true {
                    try Task.checkCancellation()
                    guard calls < budget.maxToolCalls else { throw TarqixError.invalidInput("Tool call budget exceeded.") }
                    calls += 1
                    transition(.executing, emit)
                    do {
                        let result = try await registry.dispatch(toolName: name, structuredArguments: structured,
                                                                 permissionEvaluator: permissionEvaluator) { [history, journal] tool in
                            guard tool.registrationID == registered.registrationID else { throw TarqixError.toolNotFound(name) }
                            let confirmed = try await approve(tool, history)
                            if (tool.requiresConfirmation || skill?.requiresConfirmation == true) && !confirmed {
                                throw TarqixError.confirmationRequired(toolName: name, summary: "Confirm execution of '\(name)'")
                            }
                            try Task.checkCancellation()
                            if tool.sideEffect != .readOnly,
                               let prior = try await journal.reserve(requestID: requestID, step: history.count,
                                                                     name: name, structuredArguments: structured) {
                                return prior
                            }
                            emit(.toolStarted(name))
                            return nil
                        }
                        try Task.checkCancellation()
                        transition(.verifying, emit)
                        guard result.success, result.toolName == name else {
                            throw TarqixError.toolExecutionFailed(toolName: name, reason: "Result verification failed.")
                        }
                        history.append(result)
                        emit(.toolCompleted(result))
                        break
                    } catch TarqixError.toolExecutionFailed where registered.sideEffect == .readOnly && retries < budget.maxRetries {
                        retries += 1
                    }
                }
            }
        }
        throw TarqixError.invalidInput("Reasoning iteration budget exceeded (\(budget.maxReasoningIterations)).")
    }
}
