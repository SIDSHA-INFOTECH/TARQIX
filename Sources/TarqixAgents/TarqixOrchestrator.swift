//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import TarqixCore
import TarqixTools

/// A single planned step in an agentic execution plan.
public struct TarqixExecutionStep: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let index: Int
    public let intent: TarqixIntent
    public let toolName: String
    public let arguments: [String: String]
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
        self.requiresConfirmation = requiresConfirmation
    }
}

/// Ordered multi-step execution plan.
public struct TarqixExecutionPlan: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let steps: [TarqixExecutionStep]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        steps: [TarqixExecutionStep],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.steps = steps
        self.createdAt = createdAt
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

/// Executes `TarqixExecutionPlan`s with bounded steps, permission checks, and confirmation resumption.
public actor TarqixOrchestrator {
    private let registry: TarqixToolRegistry
    private let configuration: TarqixConfiguration
    private var pendingConfirmations: [UUID: (plan: TarqixExecutionPlan, nextIndex: Int, priorResults: [TarqixToolCallResult], expiresAt: Date)] = [:]

    public init(
        registry: TarqixToolRegistry,
        configuration: TarqixConfiguration = .offlineFirst
    ) {
        self.registry = registry
        self.configuration = configuration
    }

    public func execute(
        plan: TarqixExecutionPlan,
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll
    ) async throws -> [TarqixToolCallResult] {
        try await executeFrom(
            plan: plan,
            startIndex: 0,
            priorResults: [],
            skipConfirmationForStepID: nil,
            permissionEvaluator: permissionEvaluator
        )
    }

    public func confirmAndResume(
        planID: UUID,
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll
    ) async throws -> [TarqixToolCallResult] {
        guard let pending = pendingConfirmations.removeValue(forKey: planID) else {
            throw TarqixError.confirmationExpired(toolName: "plan:\(planID.uuidString)")
        }

        guard Date() <= pending.expiresAt else {
            let toolName = pending.plan.steps[pending.nextIndex].toolName
            throw TarqixError.confirmationExpired(toolName: toolName)
        }

        let stepID = pending.plan.steps[pending.nextIndex].id
        return try await executeFrom(
            plan: pending.plan,
            startIndex: pending.nextIndex,
            priorResults: pending.priorResults,
            skipConfirmationForStepID: stepID,
            permissionEvaluator: permissionEvaluator
        )
    }

    private func executeFrom(
        plan: TarqixExecutionPlan,
        startIndex: Int,
        priorResults: [TarqixToolCallResult],
        skipConfirmationForStepID: UUID?,
        permissionEvaluator: TarqixToolPermissionEvaluator
    ) async throws -> [TarqixToolCallResult] {
        guard plan.steps.count <= configuration.maxExecutionSteps else {
            throw TarqixError.invalidInput("Execution plan exceeds maxExecutionSteps (\(configuration.maxExecutionSteps)).")
        }

        var results = priorResults
        for index in startIndex..<plan.steps.count {
            try Task.checkCancellation()
            let step = plan.steps[index]

            if step.requiresConfirmation && step.id != skipConfirmationForStepID {
                let expiresAt = Date().addingTimeInterval(300)
                pendingConfirmations[plan.id] = (plan, index, results, expiresAt)
                throw TarqixError.confirmationRequired(
                    toolName: step.toolName,
                    summary: "Confirm execution of '\(step.toolName)'"
                )
            }

            let result = try await registry.execute(
                toolName: step.toolName,
                arguments: step.arguments,
                permissionEvaluator: permissionEvaluator
            )
            results.append(result)
        }

        return results
    }
}
