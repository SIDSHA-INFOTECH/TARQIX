//
// TarqixToolPolicy.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation

/// Side-effect classification for a registered tool.
public enum TarqixToolSideEffect: String, Sendable, Codable, Equatable {
    case readOnly
    case localMutation
    case externalMutation
    case destructive
    case sensitive
}

/// Confirmation requirement for a tool invocation.
public enum TarqixToolConfirmationPolicy: String, Sendable, Codable, Equatable {
    case none
    case always
    case destructiveOnly
}

/// Host-controlled permission evaluator for tool execution.
public struct TarqixToolPermissionEvaluator: Sendable {
    private let evaluateHandler: @Sendable (String, TarqixToolSideEffect) async -> Bool

    public init(_ handler: @escaping @Sendable (String, TarqixToolSideEffect) async -> Bool) {
        self.evaluateHandler = handler
    }

    public func isPermitted(toolName: String, sideEffect: TarqixToolSideEffect) async -> Bool {
        await evaluateHandler(toolName, sideEffect)
    }

    /// Permits all registered tools.
    public static let allowAll = TarqixToolPermissionEvaluator { _, _ in true }

    /// Denies all tool executions.
    public static let denyAll = TarqixToolPermissionEvaluator { _, _ in false }
}
