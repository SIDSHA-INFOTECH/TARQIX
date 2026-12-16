//
// TarqixOrchestrator.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore
import TarqixTools
import TarqixHarness

/// A single planned step in an agentic execution plan.
public struct TarqixExecutionStep: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let index: Int
    public let intent: TarqixIntent
    public let toolName: String
    public let arguments: [String: String]
    public let structuredArguments: [String: TarqixJSONValue]
    public let requiresConfirmation: Bool

    public init(
        id: UUID = UUID(),
        index: Int,
        intent: TarqixIntent,
        toolName: String,
        arguments: [String: String],
        requiresConfirmation: Bool = false
    ) {
        self.id = id
        self.index = index
        self.intent = intent
        self.toolName = toolName
        self.arguments = arguments
        self.structuredArguments = arguments.mapValues { .string($0) }
        self.requiresConfirmation = requiresConfirmation
    }

    public init(
        id: UUID = UUID(),
        index: Int,
        intent: TarqixIntent,
        toolName: String,
        structuredArguments: [String: TarqixJSONValue],
        requiresConfirmation: Bool = false
    ) {
        self.id = id
        self.index = index
        self.intent = intent
        self.toolName = toolName
        self.structuredArguments = structuredArguments
        self.arguments = structuredArguments.compactMapValues { value in
            if case .string(let s) = value { return s }
            return nil
        }
        self.requiresConfirmation = requiresConfirmation
    }
}

/// Ordered multi-step execution plan.
public struct TarqixExecutionPlan: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let steps: [TarqixExecutionStep]
    public let createdAt: Date
    public let sessionID: String?

    public init(
        id: UUID = UUID(),
        steps: [TarqixExecutionStep],
        createdAt: Date = Date(),
        sessionID: String? = nil
    ) {
        self.id = id
        self.steps = steps
        self.createdAt = createdAt
        self.sessionID = sessionID
    }
}

/// Pending confirmation bound to a specific plan step.
public struct TarqixConfirmationRequest: Sendable, Equatable {
    public let planID: UUID
    public let stepID: UUID
    public let toolName: String
    public let arguments: [String: String]
    public let summary: String
    public let expiresAt: Date

    public init(
        planID: UUID,
        stepID: UUID,
        toolName: String,
        arguments: [String: String],
        summary: String,
        expiresAt: Date
    ) {
        self.planID = planID
        self.stepID = stepID
        self.toolName = toolName
        self.arguments = arguments
        self.summary = summary
        self.expiresAt = expiresAt
    }
}

/// Executes immutable plans through per-request harnesses. Approval applies to exactly one
/// step and one registration, even if the plan contains duplicate step identifiers.
public actor TarqixOrchestrator {
    private struct Action: Encodable {
        let tool: String
        let arguments: [String: TarqixJSONValue]
        let confirmation: Bool
        let effect: TarqixToolSideEffect
    }

    private struct PlanIdentity: Encodable {
        let sessionID: String?
        let actions: [Action]
    }

    private struct Pending {
        let plan: TarqixExecutionPlan
        let prior: [TarqixToolCallResult]
        let registration: UUID
        let request: TarqixConfirmationRequest
    }

    private let registry: TarqixToolRegistry
    private let configuration: TarqixConfiguration
    private let journal: TarqixMutationJournal
    private let hookRegistry: TarqixHookRegistry
    private var pending: [UUID: Pending] = [:]
    private var active = Set<UUID>()

    public init(registry: TarqixToolRegistry, configuration: TarqixConfiguration = .offlineFirst,
                journal: TarqixMutationJournal = TarqixMutationJournal(),
                hookRegistry: TarqixHookRegistry = TarqixHookRegistry()) {
        self.registry = registry
        self.configuration = configuration
        self.journal = journal
        self.hookRegistry = hookRegistry
    }

    public func checkpoint(for planID: UUID) async throws -> TarqixExecutionCheckpoint? {
        try await journal.checkpoint(for: planID)
    }

    public func confirmation(for planID: UUID) -> TarqixConfirmationRequest? {
        guard let item = pending[planID], item.request.expiresAt > Date() else { return nil }
        return item.request
    }

    public func execute(
        plan: TarqixExecutionPlan,
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll,
        emit: @escaping TarqixEventSink = { _ in }
    ) async throws -> [TarqixToolCallResult] {
        pending = pending.filter { $0.value.request.expiresAt > Date() }
        guard pending[plan.id] == nil else { throw TarqixError.invalidInput("Plan is awaiting confirmation.") }
        return try await executeFrom(plan, approved: nil, permissionEvaluator: permissionEvaluator, emit: emit)
    }

    /// Prefer this overload for UI callbacks. A stale confirmation cannot approve a later
    /// step or another request reusing the same plan ID.
    public func confirmAndResume(
        _ confirmation: TarqixConfirmationRequest,
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll,
        emit: @escaping TarqixEventSink = { _ in }
    ) async throws -> [TarqixToolCallResult] {
        guard pending[confirmation.planID]?.request == confirmation else {
            throw TarqixError.confirmationExpired(toolName: confirmation.toolName)
        }
        return try await confirmAndResume(planID: confirmation.planID, permissionEvaluator: permissionEvaluator, emit: emit)
    }

    public func confirmAndResume(
        planID: UUID,
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll,
        emit: @escaping TarqixEventSink = { _ in }
    ) async throws -> [TarqixToolCallResult] {
        guard !active.contains(planID), let item = pending.removeValue(forKey: planID) else {
            throw TarqixError.confirmationExpired(toolName: "plan:\(planID.uuidString)")
        }
        return try await executeFrom(item.plan, approved: item, permissionEvaluator: permissionEvaluator, emit: emit)
    }

    private func approval(for plan: TarqixExecutionPlan, tool: TarqixAnyTool,
                          history: [TarqixToolCallResult], approved: Pending?,
                          extraConfirmationReason: String? = nil) throws -> Bool {
        let step = plan.steps[history.count]
        if let approved, history.count == approved.prior.count {
            guard approved.registration == tool.registrationID, approved.request.expiresAt > Date() else {
                throw TarqixError.confirmationExpired(toolName: tool.name)
            }
            return true
        }
        guard step.requiresConfirmation || tool.requiresConfirmation || extraConfirmationReason != nil else { return false }
        let summary = extraConfirmationReason ?? "Confirm execution of '\(tool.name)'"
        let request = TarqixConfirmationRequest(planID: plan.id, stepID: step.id, toolName: tool.name,
            arguments: step.arguments, summary: summary, expiresAt: Date().addingTimeInterval(300))
        pending[plan.id] = Pending(plan: plan, prior: history, registration: tool.registrationID, request: request)
        throw TarqixError.confirmationRequired(toolName: tool.name, summary: request.summary)
    }

    private func executeFrom(_ plan: TarqixExecutionPlan, approved: Pending?,
                             permissionEvaluator: TarqixToolPermissionEvaluator,
                             emit: @escaping TarqixEventSink) async throws -> [TarqixToolCallResult] {
        guard plan.steps.count <= configuration.maxExecutionSteps, plan.steps.count <= configuration.maxToolCalls else {
            throw TarqixError.invalidInput("Execution plan exceeds the configured step or tool call budget.")
        }
        guard active.insert(plan.id).inserted else { throw TarqixError.invalidInput("Plan already executing.") }
        defer { active.remove(plan.id) }
        let budget = TarqixHarnessBudget(maxReasoningIterations: plan.steps.count + 1,
                                        maxExecutionSteps: configuration.maxExecutionSteps,
                                        maxToolCalls: configuration.maxToolCalls, maxRetries: 0,
                                        maxDurationSeconds: configuration.defaultTimeoutSeconds)
        let engine = TarqixHarnessEngine(registry: registry, budget: budget,
                                         routingPolicy: configuration.routingPolicy, journal: journal)
        var actions: [Action] = []
        for step in plan.steps {
            guard let registered = await registry.tool(named: step.toolName) else {
                throw TarqixError.toolNotFound(step.toolName)
            }
            actions.append(Action(tool: step.toolName, arguments: step.structuredArguments,
                                  confirmation: step.requiresConfirmation || registered.requiresConfirmation,
                                  effect: registered.sideEffect))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let fingerprintInput = try encoder.encode(PlanIdentity(sessionID: plan.sessionID, actions: actions))
        let initialCount = approved?.prior.count ?? 0
        try await journal.save(requestID: plan.id, plan: fingerprintInput, state: .validating, completedSteps: initialCount)
        do {
            let result = try await engine.execute(
                requestID: plan.id, priorResults: approved?.prior ?? [],
                permissionEvaluator: permissionEvaluator, emit: emit,
                approve: { [actions, hookRegistry] tool, history in
                    let action = actions[history.count]
                    guard action.effect == tool.sideEffect,
                          action.confirmation == (tool.requiresConfirmation || plan.steps[history.count].requiresConfirmation) else {
                        throw TarqixError.invalidInput("Registered tool policy changed during execution.")
                    }
                    let authHook = await hookRegistry.evaluate(
                        event: .beforeAuthorization,
                        context: ["tool": tool.name, "planID": plan.id.uuidString]
                    )
                    if case .block(let reason) = authHook {
                        throw TarqixError.permissionDenied(toolName: tool.name, reason: reason)
                    }
                    let hookDecision = await hookRegistry.evaluate(
                        event: .beforeToolExecution,
                        context: ["tool": tool.name, "planID": plan.id.uuidString]
                    )
                    if case .block(let reason) = hookDecision {
                        throw TarqixError.permissionDenied(toolName: tool.name, reason: reason)
                    }
                    let hookRequestedConfirmation: String? = switch (authHook, hookDecision) {
                    case (.requireConfirmation(let r), _), (_, .requireConfirmation(let r)): r
                    default: nil
                    }
                    return try await self.approval(
                        for: plan,
                        tool: tool,
                        history: history,
                        approved: approved,
                        extraConfirmationReason: hookRequestedConfirmation
                    )
                }
            ) { [journal, hookRegistry] _, history, _ in
                if let last = history.last {
                    _ = await hookRegistry.evaluate(
                        event: .afterToolExecution,
                        context: ["tool": last.toolName, "success": String(last.success), "planID": plan.id.uuidString]
                    )
                }
                guard history.count < plan.steps.count else { return .complete("") }
                try await journal.save(requestID: plan.id, plan: fingerprintInput,
                                       state: .executing, completedSteps: history.count)
                let step = plan.steps[history.count]
                return .invokeStructuredTool(toolName: step.toolName, arguments: step.structuredArguments)
            }
            try await journal.save(requestID: plan.id, plan: fingerprintInput,
                                   state: .completed, completedSteps: result.toolResults.count)
            _ = await hookRegistry.evaluate(event: .afterCompletion, context: ["planID": plan.id.uuidString])
            return result.toolResults
        } catch is CancellationError {
            _ = await hookRegistry.evaluate(event: .onCancellation, context: ["planID": plan.id.uuidString])
            let state = await engine.state
            let cursor = try await journal.checkpoint(for: plan.id)?.completedSteps ?? initialCount
            try await journal.save(requestID: plan.id, plan: fingerprintInput, state: state, completedSteps: cursor)
            throw CancellationError()
        } catch {
            _ = await hookRegistry.evaluate(event: .onFailure, context: ["planID": plan.id.uuidString, "error": error.localizedDescription])
            let state = await engine.state
            let cursor = try await journal.checkpoint(for: plan.id)?.completedSteps ?? initialCount
            try await journal.save(requestID: plan.id, plan: fingerprintInput, state: state, completedSteps: cursor)
            throw error
        }
    }
}

/// Supervisor coordinating bounded delegation across local specialist agents without unbounded recursion.
public actor TarqixAgentSupervisor {
    public typealias SpecialistHandler = @Sendable (_ input: String) async throws -> String

    private struct SpecialistEntry {
        let definition: TarqixAgentDefinition
        let handler: SpecialistHandler
    }

    private var specialists: [String: SpecialistEntry] = [:]
    private let maxDelegationDepth: Int

    public init(maxDelegationDepth: Int = 3) {
        self.maxDelegationDepth = max(1, maxDelegationDepth)
    }

    public func registerSpecialist(
        definition: TarqixAgentDefinition,
        handler: @escaping SpecialistHandler
    ) throws {
        guard specialists[definition.id] == nil else {
            throw TarqixError.duplicateToolRegistration("specialist:\(definition.id)")
        }
        specialists[definition.id] = SpecialistEntry(definition: definition, handler: handler)
    }

    public func registeredSpecialists() -> [TarqixAgentDefinition] {
        specialists.values.map(\.definition).sorted { $0.id < $1.id }
    }

    public func delegate(
        to specialistID: String,
        input: String,
        depth: Int = 0,
        visited: Set<String> = []
    ) async throws -> String {
        try Task.checkCancellation()
        guard depth < maxDelegationDepth else {
            throw TarqixError.invalidInput("Delegation depth (\(depth)) exceeded maxDelegationDepth (\(maxDelegationDepth)).")
        }
        guard !visited.contains(specialistID) else {
            throw TarqixError.invalidInput("Recursive specialist delegation cycle detected for '\(specialistID)'.")
        }
        guard let entry = specialists[specialistID] else {
            throw TarqixError.toolNotFound("specialist:\(specialistID)")
        }
        return try await entry.handler(input)
    }
}
