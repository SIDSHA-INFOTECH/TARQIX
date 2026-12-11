//
// TarqixPromptRefiner.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Injectable environment configuration for deterministic prompt refinement.
public struct TarqixPromptContext: Sendable {
    public let locale: Locale
    public let calendar: Calendar
    public let timeZone: TimeZone
    public let now: @Sendable () -> Date
    public let vocabulary: [String: String]

    public init(
        locale: Locale = .current,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current,
        now: @escaping @Sendable () -> Date = { Date() },
        vocabulary: [String: String] = Self.defaultVocabulary
    ) {
        self.locale = locale
        self.calendar = calendar
        self.timeZone = timeZone
        self.now = now
        self.vocabulary = vocabulary
    }

    public static let defaultVocabulary: [String: String] = [
        "tmrw": "tomorrow",
        "tom": "tomorrow",
        "tdy": "today",
        "appt": "appointment",
        "mtg": "meeting",
        "pls": "please",
        "plz": "please",
        "rem": "remind"
    ]
}

/// A single segmented intent clause extracted from user input.
public struct TarqixPromptSegment: Sendable, Equatable {
    public let rawSegment: String
    public let normalizedSegment: String
    public let isNegated: Bool
    public let dateExpressions: [String]
    public let quantities: [Int]

    public init(
        rawSegment: String,
        normalizedSegment: String,
        isNegated: Bool,
        dateExpressions: [String],
        quantities: [Int]
    ) {
        self.rawSegment = rawSegment
        self.normalizedSegment = normalizedSegment
        self.isNegated = isNegated
        self.dateExpressions = dateExpressions
        self.quantities = quantities
    }
}

/// Result of local prompt refinement.
public struct TarqixPromptResult: Sendable, Equatable {
    public let originalInput: String
    public let normalizedInput: String
    public let segments: [TarqixPromptSegment]
    public let isAmbiguous: Bool

    public init(
        originalInput: String,
        normalizedInput: String,
        segments: [TarqixPromptSegment],
        isAmbiguous: Bool
    ) {
        self.originalInput = originalInput
        self.normalizedInput = normalizedInput
        self.segments = segments
        self.isAmbiguous = isAmbiguous
    }
}

/// Deterministic, offline-first local prompt refiner.
public struct TarqixPromptRefiner: Sendable {
    public let context: TarqixPromptContext

    public init(context: TarqixPromptContext = TarqixPromptContext()) {
        self.context = context
    }

    /// Refines raw user input while preserving original intent, entities, quantities, dates, and negations.
    public func refine(_ input: String) throws -> TarqixPromptResult {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw TarqixError.invalidInput("Input cannot be empty.")
        }

        let collapsed = collapseWhitespace(trimmed)
        let expanded = expandVocabulary(collapsed)
        let rawSegments = segmentInput(expanded)

        let parsedSegments = rawSegments.map { segment in
            TarqixPromptSegment(
                rawSegment: segment,
                normalizedSegment: collapseWhitespace(segment),
                isNegated: detectNegation(segment),
                dateExpressions: extractDateExpressions(segment),
                quantities: extractQuantities(segment)
            )
        }

        let isAmbiguous = parsedSegments.allSatisfy { $0.normalizedSegment.split(separator: " ").count <= 1 }

        return TarqixPromptResult(
            originalInput: input,
            normalizedInput: expanded,
            segments: parsedSegments,
            isAmbiguous: isAmbiguous
        )
    }

    private func collapseWhitespace(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private func expandVocabulary(_ text: String) -> String {
        let tokens = text.split(separator: " ", omittingEmptySubsequences: true)
        let mapped = tokens.map { token -> String in
            let raw = String(token)
            let key = raw.lowercased()
            if let replacement = context.vocabulary[key] {
                return replacement
            }
            return raw
        }
        return mapped.joined(separator: " ")
    }

    private func segmentInput(_ text: String) -> [String] {
        // Split on explicit multi-intent separators: " and ", " then ", ";"
        var segments: [String] = [text]
        for separator in [";", " then ", " and "] {
            segments = segments.flatMap { part in
                part.components(separatedBy: separator)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        }
        return segments.isEmpty ? [text] : segments
    }

    private func detectNegation(_ text: String) -> Bool {
        let lower = text.lowercased()
        let negationMarkers = ["not ", "don't ", "do not ", "never ", "without ", "cancel "]
        return negationMarkers.contains { lower.contains($0) }
    }

    private func extractDateExpressions(_ text: String) -> [String] {
        let lower = text.lowercased()
        var found: [String] = []
        let keywords = ["today", "tomorrow", "yesterday", "next week", "tonight", "morning", "evening"]
        for keyword in keywords where lower.contains(keyword) {
            found.append(keyword)
        }
        // Match simple time expressions like 10am, 5:30pm
        if let regex = try? NSRegularExpression(pattern: #"\b\d{1,2}(:\d{2})?\s?(am|pm)\b"#, options: .caseInsensitive) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, range: range) {
                if let swiftRange = Range(match.range, in: text) {
                    found.append(String(text[swiftRange]))
                }
            }
        }
        return found
    }

    private func extractQuantities(_ text: String) -> [Int] {
        var numbers: [Int] = []
        let wordMap = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5]
        for token in text.lowercased().split(separator: " ") {
            let clean = String(token).trimmingCharacters(in: .punctuationCharacters)
            if let num = Int(clean) {
                numbers.append(num)
            } else if let mapped = wordMap[clean] {
                numbers.append(mapped)
            }
        }
        return numbers
    }
}
