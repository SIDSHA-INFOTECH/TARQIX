//
// TarqixLocalProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Configurable deterministic rule for mapping natural-language prefixes to an intent and tool.
public struct TarqixLocalIntentRule: Sendable, Equatable {
    public let intentName: String
    public let toolName: String
    public let prefixes: [String]
    public let argumentKey: String
    public let confidence: Double

    public init(
        intentName: String,
        toolName: String,
        prefixes: [String],
        argumentKey: String,
        confidence: Double = 0.95
    ) {
        self.intentName = intentName
        self.toolName = toolName
        self.prefixes = prefixes
        self.argumentKey = argumentKey
        self.confidence = confidence
    }
}

/// Result of local deterministic intent recognition.
public struct TarqixLocalMatch: Sendable, Equatable {
    public let intent: TarqixIntent
    public let toolName: String
    public let arguments: [String: String]

    public init(intent: TarqixIntent, toolName: String, arguments: [String: String]) {
        self.intent = intent
        self.toolName = toolName
        self.arguments = arguments
    }
}

/// Deterministic, offline-first local intelligence provider.
public actor TarqixLocalProvider: TarqixProvider {
    public nonisolated let id: String = "tarqix.local"
    public nonisolated let capabilities = TarqixProviderCapabilities(
        supportsStreaming: true,
        supportsToolCalling: true,
        supportsStructuredOutput: true,
        isOfflineCapable: true
    )

    private var rules: [TarqixLocalIntentRule]

    public init(rules: [TarqixLocalIntentRule] = []) {
        self.rules = rules
    }

    public func isAvailable() async -> Bool {
        true
    }

    public func registerRule(_ rule: TarqixLocalIntentRule) {
        rules.append(rule)
    }

    public func recognize(input: String) -> TarqixLocalMatch? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let normalized = trimmed
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let lowercased = normalized.lowercased()

        for rule in rules {
            for prefix in rule.prefixes {
                let lowerPrefix = prefix.lowercased()
                if lowercased.hasPrefix(lowerPrefix) {
                    let dropCount = lowerPrefix.count
                    let rawValue = String(normalized.dropFirst(dropCount))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
                        .trimmingCharacters(in: .whitespacesAndNewlines)

                    let isExactZeroArgMatch = rawValue.isEmpty && (
                        lowercased == lowerPrefix ||
                        lowercased.trimmingCharacters(in: CharacterSet(charactersIn: ".!?")) == lowerPrefix
                    )
                    guard !rawValue.isEmpty || isExactZeroArgMatch else { continue }

                    let entities = rawValue.isEmpty ? [:] : [rule.argumentKey: rawValue]
                    let intent = TarqixIntent(
                        name: rule.intentName,
                        confidence: rule.confidence,
                        entities: entities,
                        rawInput: input,
                        normalizedInput: normalized
                    )
                    return TarqixLocalMatch(
                        intent: intent,
                        toolName: rule.toolName,
                        arguments: entities
                    )
                }
            }
        }

        return nil
    }
}
