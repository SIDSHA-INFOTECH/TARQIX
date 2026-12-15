// TarqixHooks.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Lifecycle events emitted to deterministic runtime hooks.
public enum TarqixLifecycleHookEvent: String, Sendable, Equatable {
    case beforeRequest
    case beforeRefinement
    case beforeReasoning
    case afterPlanGeneration
    case beforeAuthorization
    case beforeToolExecution
    case afterToolExecution
    case beforeRemoteDelegation
    case afterRemoteDelegation
    case beforeResponse
    case afterCompletion
    case onCancellation
    case onFailure
}

/// Decision returned by a runtime hook.
public enum TarqixHookDecision: Sendable, Equatable {
    case proceed
    case block(reason: String)
}

/// Deterministic runtime hook definition.
public struct TarqixRuntimeHook: Sendable {
    public let id: String
    public let event: TarqixLifecycleHookEvent
    private let handler: @Sendable (_ context: [String: String]) async -> TarqixHookDecision

    public init(
        id: String,
        event: TarqixLifecycleHookEvent,
        handler: @escaping @Sendable (_ context: [String: String]) async -> TarqixHookDecision
    ) {
        self.id = id
        self.event = event
        self.handler = handler
    }

    public func evaluate(context: [String: String]) async -> TarqixHookDecision {
        await handler(context)
    }
}

/// Thread-safe registry for deterministic runtime hooks.
public actor TarqixHookRegistry {
    private var hooks: [TarqixLifecycleHookEvent: [TarqixRuntimeHook]] = [:]

    public init() {}

    public func register(_ hook: TarqixRuntimeHook) {
        hooks[hook.event, default: []].append(hook)
    }

    /// Evaluates all hooks for an event; fails closed if any hook returns `.block`.
    public func evaluate(
        event: TarqixLifecycleHookEvent,
        context: [String: String] = [:]
    ) async -> TarqixHookDecision {
        let registered = hooks[event, default: []]
        for hook in registered {
            let decision = await hook.evaluate(context: context)
            if case .block = decision {
                return decision
            }
        }
        return .proceed
    }
}
