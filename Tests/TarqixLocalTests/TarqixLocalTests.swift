//
// TarqixLocalTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Testing
@testable import TarqixLocal

@Suite("TarqixLocal Intent Recognition Tests")
struct TarqixLocalTests {
    @Test("Recognizes configured prefix and preserves entity casing")
    func recognizeIntent() async {
        let rule = TarqixLocalIntentRule(
            intentName: "create_task",
            toolName: "create_task",
            prefixes: ["create a task called ", "add task "],
            argumentKey: "title"
        )
        let provider = TarqixLocalProvider(rules: [rule])

        let match = await provider.recognize(input: "  Create a task called Learn Swift Concurrency.  ")
        #expect(match != nil)
        #expect(match?.intent.name == "create_task")
        #expect(match?.toolName == "create_task")
        #expect(match?.arguments["title"] == "Learn Swift Concurrency")
    }

    @Test("Returns nil for unsupported input")
    func unsupportedInput() async {
        let provider = TarqixLocalProvider(rules: [])
        let match = await provider.recognize(input: "What is the weather on Mars?")
        #expect(match == nil)
    }

    @Test("Recognizes exact zero-argument command like list tasks")
    func zeroArgCommand() async {
        let rule = TarqixLocalIntentRule(
            intentName: "list_tasks",
            toolName: "list_tasks",
            prefixes: ["list tasks", "show tasks"],
            argumentKey: "filter"
        )
        let provider = TarqixLocalProvider(rules: [rule])

        let match = await provider.recognize(input: "list tasks")
        #expect(match != nil)
        #expect(match?.toolName == "list_tasks")
        #expect(match?.arguments.isEmpty == true)
    }
}
