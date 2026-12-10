//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Testing
@testable import TarqixKit

private struct CreateTaskInput: Codable, Sendable {
    let title: String
}

private struct CreateTaskOutput: Codable, Sendable {
    let id: String
    let title: String
}

private actor MockTaskStore {
    private(set) var tasks: [String] = []
    func add(_ title: String) -> String {
        tasks.append(title)
        return "task-\(tasks.count)"
    }
}

@Suite("TarqixKit Vertical Slice Tests")
struct TarqixKitTests {
    @Test("Offline vertical slice executes host tool and returns verified response")
    func offlineVerticalSlice() async throws {
        let store = MockTaskStore()
        let agent = TarqixAgent(
            configuration: .offlineFirst,
            localRules: [
                TarqixLocalIntentRule(
                    intentName: "create_task",
                    toolName: "create_task",
                    prefixes: ["create a task called ", "create task ", "add task "],
                    argumentKey: "title"
                )
            ]
        )

        let tool = TarqixTool(
            name: "create_task",
            description: "Creates a task in the host store",
            requiredArguments: ["title"],
            summaryBuilder: { "Created task: \($0.title)" }
        ) { (input: CreateTaskInput) async throws -> CreateTaskOutput in
            let id = await store.add(input.title)
            return CreateTaskOutput(id: id, title: input.title)
        }

        try await agent.register(tool)

        let response = try await agent.execute("Create a task called Learn Swift Concurrency.")
        #expect(response.state == .completed)
        #expect(response.providerID == "tarqix.local")
        #expect(response.text == "Created task: Learn Swift Concurrency")
        #expect(response.toolResults.count == 1)

        let savedTasks = await store.tasks
        #expect(savedTasks == ["Learn Swift Concurrency"])
    }

    @Test("Streaming emits lifecycle events")
    func streamingExecution() async throws {
        let store = MockTaskStore()
        let agent = TarqixAgent(
            configuration: .offlineFirst,
            localRules: [
                TarqixLocalIntentRule(
                    intentName: "create_task",
                    toolName: "create_task",
                    prefixes: ["add task "],
                    argumentKey: "title"
                )
            ]
        )
        try await agent.register(
            TarqixTool(name: "create_task", description: "Create task") { (input: CreateTaskInput) async throws -> CreateTaskOutput in
                let id = await store.add(input.title)
                return CreateTaskOutput(id: id, title: input.title)
            }
        )

        var events: [TarqixExecutionEvent] = []
        for try await event in agent.stream("add task Buy milk") {
            events.append(event)
        }

        #expect(events.contains(.stateChanged(.validating)))
        #expect(events.contains(.stateChanged(.completed)))
        #expect(events.contains(.toolStarted("create_task")))
    }

    @Test("Empty input throws invalidInput")
    func emptyInput() async {
        let agent = TarqixAgent(configuration: .offlineFirst)
        await #expect(throws: TarqixError.invalidInput("Input cannot be empty.")) {
            try await agent.execute("   ")
        }
    }
}
