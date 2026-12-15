//
// TarqixError.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation

/// Errors thrown by TarqixKit during configuration, validation, planning, or execution.
public enum TarqixError: Error, Sendable, Equatable, LocalizedError {
    case invalidInput(String)
    case unsupportedIntent(String)
    case toolNotFound(String)
    case duplicateToolRegistration(String)
    case invalidToolArguments(toolName: String, reason: String)
    case permissionDenied(toolName: String, reason: String)
    case confirmationRequired(toolName: String, summary: String)
    case confirmationExpired(toolName: String)
    case toolExecutionFailed(toolName: String, reason: String)
    case responseGenerationFailed(reason: String, completedToolResults: [TarqixToolCallResult])
    case providerUnavailable(String)
    case cancelled
    case timeout(seconds: Double)

    public var errorDescription: String? {
        switch self {
        case .invalidInput(let reason):
            return "Invalid input: \(reason)"
        case .unsupportedIntent(let input):
            return "No local capability or provider could handle: \(input)"
        case .toolNotFound(let name):
            return "Tool '\(name)' is not registered."
        case .duplicateToolRegistration(let name):
            return "Tool '\(name)' is already registered."
        case .invalidToolArguments(let toolName, let reason):
            return "Invalid arguments for tool '\(toolName)': \(reason)"
        case .permissionDenied(let toolName, let reason):
            return "Permission denied for tool '\(toolName)': \(reason)"
        case .confirmationRequired(let toolName, let summary):
            return "Confirmation required for tool '\(toolName)': \(summary)"
        case .confirmationExpired(let toolName):
            return "Confirmation expired for tool '\(toolName)'."
        case .toolExecutionFailed(let toolName, let reason):
            return "Tool '\(toolName)' failed: \(reason)"
        case .responseGenerationFailed(let reason, let completed):
            return "Response generation failed (\(reason)) after \(completed.count) tool(s) completed."
        case .providerUnavailable(let id):
            return "Provider '\(id)' is unavailable."
        case .cancelled:
            return "Execution was cancelled."
        case .timeout(let seconds):
            return "Execution timed out after \(seconds) seconds."
        }
    }
}
