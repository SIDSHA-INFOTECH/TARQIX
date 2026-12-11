//
// TarqixPromptTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Testing
import TarqixCore
@testable import TarqixPrompt

@Suite("TarqixPrompt Offline Refinement Tests")
struct TarqixPromptTests {
    @Test("Expands abbreviations, preserves entity casing, and segments multi-intent")
    func multiIntentAndAbbreviations() throws {
        let refiner = TarqixPromptRefiner()
        let result = try refiner.refine("  remind me tmrw 10am review project and add buy milk task  ")

        #expect(result.segments.count == 2)
        #expect(result.segments[0].normalizedSegment == "remind me tomorrow 10am review project")
        #expect(result.segments[0].dateExpressions.contains("tomorrow"))
        #expect(result.segments[0].dateExpressions.contains("10am"))
        #expect(result.segments[1].normalizedSegment == "add buy milk task")
        #expect(!result.isAmbiguous)
    }

    @Test("Preserves negation and quantities")
    func negationAndQuantities() throws {
        let refiner = TarqixPromptRefiner()
        let result = try refiner.refine("do not order 3 units of Product A")

        #expect(result.segments.count == 1)
        #expect(result.segments[0].isNegated)
        #expect(result.segments[0].quantities == [3])
    }

    @Test("Flags single-word input as ambiguous")
    func ambiguityDetection() throws {
        let refiner = TarqixPromptRefiner()
        let result = try refiner.refine("help")
        #expect(result.isAmbiguous)
    }

    @Test("Empty input throws invalidInput")
    func emptyInputThrows() {
        let refiner = TarqixPromptRefiner()
        #expect(throws: TarqixError.invalidInput("Input cannot be empty.")) {
            try refiner.refine("   ")
        }
    }
}
