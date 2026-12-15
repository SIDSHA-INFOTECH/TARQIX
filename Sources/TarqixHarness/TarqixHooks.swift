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
    case requireConfirmation(reason: String)
    case block(reason: String)
}

/// Deterministic runtime hook definition.
public struct TarqixRuntimeHook: Sendable {
    public let id: String
    public let event: TarqixLifecycleHookEvent
    public let priority: Int
    public let timeoutSeconds: TimeInterval?
    private let handler: @Sendable (_ context: [String: String]) async -> TarqixHookDecision

    public init(
        id: String,
        event: TarqixLifecycleHookEvent,
        priority: Int = 0,
        timeoutSeconds: TimeInterval? = nil,
        handler: @escaping @Sendable (_ context: [String: String]) async -> TarqixHookDecision
    ) {
        self.id = id
        self.event = event
        self.priority = priority
        self.timeoutSeconds = timeoutSeconds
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

    /// Registers a hook for its event, preventing duplicate IDs per event by replacing any existing hook with the same ID,
    /// and maintains deterministic priority ordering (highest priority first, insertion order on ties).
    public func register(_ hook: TarqixRuntimeHook) {
        var list = hooks[hook.event, default: []]
        list.removeAll { $0.id == hook.id }
        list.append(hook)
        list.sort { $0.priority > $1.priority }
        hooks[hook.event] = list
    }

    /// Removes a hook by ID (for a specific event, or across all events when `event` is `nil`).
    @discardableResult
    public func unregister(id: String, event: TarqixLifecycleHookEvent? = nil) -> Bool {
        var removed = false
        if let event {
            let before = hooks[event]?.count ?? 0
            hooks[event]?.removeAll { $0.id == id }
            removed = (hooks[event]?.count ?? 0) < before
        } else {
            for key in hooks.keys {
                let before = hooks[key]?.count ?? 0
                hooks[key]?.removeAll { $0.id == id }
                if (hooks[key]?.count ?? 0) < before { removed = true }
            }
        }
        return removed
    }

    /// Returns registered hook IDs for an event in execution order.
    public func hookIDs(for event: TarqixLifecycleHookEvent) -> [String] {
        hooks[event, default: []].map(\.id)
    }

    /// Evaluates all hooks for an event; fails closed if any hook returns `.block` or if a security-critical hook times out.
    public func evaluate(
        event: TarqixLifecycleHookEvent,
        context: [String: String] = [:]
    ) async -> TarqixHookDecision {
        let registered = hooks[event, default: []]
        var pendingConfirmation: TarqixHookDecision?
        for hook in registered {
            let decision = await evaluateWithDeadline(hook: hook, event: event, context: context)
            switch decision {
            case .block:
                return decision
            case .requireConfirmation:
                if pendingConfirmation == nil {
                    pendingConfirmation = decision
                }
            case .proceed:
                break
            }
        }
        return pendingConfirmation ?? .proceed
    }

    private func evaluateWithDeadline(
        hook: TarqixRuntimeHook,
        event: TarqixLifecycleHookEvent,
        context: [String: String]
    ) async -> TarqixHookDecision {
        guard let timeout = hook.timeoutSeconds, timeout > 0 else {
            return await hook.evaluate(context: context)
        }
        let isSecurityCritical = Self.isSecurityCritical(event)
        return await withTaskGroup(of: TarqixHookDecision?.self) { group in
            group.addTask {
                await hook.evaluate(context: context)
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(timeout))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            if let decision = first {
                return decision
            }
            return isSecurityCritical
                ? .block(reason: "Hook '\(hook.id)' timed out after \(timeout)s.")
                : .proceed
        }
    }

    private static func isSecurityCritical(_ event: TarqixLifecycleHookEvent) -> Bool {
        switch event {
        case .beforeRequest, .beforeRefinement, .beforeReasoning, .afterPlanGeneration,
             .beforeAuthorization, .beforeToolExecution, .beforeRemoteDelegation, .beforeResponse:
            return true
        case .afterToolExecution, .afterRemoteDelegation, .afterCompletion, .onCancellation, .onFailure:
            return false
        }
    }
}
