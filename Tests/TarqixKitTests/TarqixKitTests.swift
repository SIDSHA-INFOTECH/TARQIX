//
// TarqixKitTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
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

    @Test("PluginRegistry enforces host approval and namespace isolation")
    func pluginApprovalAndNamespace() async throws {
        struct SamplePlugin: TarqixPlugin {
            let manifest: TarqixPluginManifest
            func register(into agent: TarqixAgent) async throws {
                await agent.registerIntentRule(
                    TarqixLocalIntentRule(
                        intentName: "sample",
                        toolName: "sample_tool",
                        prefixes: ["sample "],
                        argumentKey: "arg"
                    )
                )
            }
        }

        let agent = TarqixAgent(configuration: .offlineFirst)
        let registry = TarqixPluginRegistry()
        let plugin = SamplePlugin(
            manifest: TarqixPluginManifest(id: "com.test.plugin", name: "Sample", version: "1.0.0", namespace: "sample")
        )

        await #expect(throws: TarqixError.permissionDenied(toolName: "com.test.plugin", reason: "Plugin 'com.test.plugin' is not approved by host.")) {
            try await registry.install(plugin, into: agent)
        }

        await registry.approve(pluginID: "com.test.plugin")
        try await registry.install(plugin, into: agent)
        let installed = await registry.installedPlugins()
        #expect(installed.count == 1)
    }

    @Test("Blocked runtime hook prevents tool handler execution in TarqixAgent")
    func blockedHookPreventsHandler() async throws {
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
            TarqixTool(name: "create_task", description: "Create") { (input: CreateTaskInput) async throws -> CreateTaskOutput in
                let id = await store.add(input.title)
                return CreateTaskOutput(id: id, title: input.title)
            }
        )
        await agent.hooks.register(
            TarqixRuntimeHook(id: "block-create", event: .beforeToolExecution) { ctx in
                ctx["tool"] == "create_task" ? .block(reason: "Blocked by hook") : .proceed
            }
        )

        await #expect(throws: TarqixError.permissionDenied(toolName: "create_task", reason: "Blocked by hook")) {
            _ = try await agent.execute("add task Secret")
        }
        #expect(await store.tasks.isEmpty)
    }

    @Test("TarqixAgentDefinition enforces allowedTools and maxSteps")
    func agentDefinitionEnforcement() async throws {
        let definition = TarqixAgentDefinition(
            id: "readonly-agent",
            name: "ReadOnly",
            instructions: "Only read",
            allowedTools: ["list_tasks"],
            maxSteps: 1
        )
        let agent = TarqixAgent(
            configuration: .offlineFirst,
            definition: definition,
            localRules: [
                TarqixLocalIntentRule(intentName: "create_task", toolName: "create_task", prefixes: ["add task "], argumentKey: "title"),
                TarqixLocalIntentRule(intentName: "list_tasks", toolName: "list_tasks", prefixes: ["list tasks"], argumentKey: "filter")
            ]
        )
        try await agent.register(
            TarqixTool(name: "create_task", description: "Create") { (input: CreateTaskInput) async throws -> CreateTaskOutput in
                CreateTaskOutput(id: "1", title: input.title)
            }
        )

        await #expect(throws: TarqixError.permissionDenied(toolName: "create_task", reason: "Tool 'create_task' is not in agent 'readonly-agent' allowedTools.")) {
            _ = try await agent.execute("add task Disallowed")
        }

        await #expect(throws: TarqixError.invalidInput("Execution plan exceeds agent definition maxSteps (1).")) {
            _ = try await agent.execute("list tasks and list tasks")
        }
    }
}

import TarqixRAG

private struct FixtureEmbedding: TarqixEmbeddingProvider {
    let modelID = "fixture"
    let dimensions = 2
    func isAvailable() async -> Bool { true }
    func embed(_ text: String) async throws -> [Float] { [1, 0] }
}

@Test func scopedExtractiveAnswer() async throws {
    let index = TarqixRAGEngine(embeddingProvider: FixtureEmbedding())
    try await index.index(.init(id: "a", namespace: "allowed", title: "A", content: "Public passage"))
    try await index.index(.init(id: "a", namespace: "other", title: "B", content: "Private passage"))
    let answer = try await TarqixAgent().answer("Question", in: index, namespace: "allowed")
    #expect(answer == "Public passage\nSource: a#0")
}

import Foundation

@Test func durableResumeRequiresReconciliationAndNewApproval() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = MockTaskStore()
    let request = TarqixRequest(input: "save private-value then send message")
    let rules = ["save", "send"].map {
        TarqixLocalIntentRule(intentName: $0, toolName: $0, prefixes: [$0 + " "], argumentKey: "title")
    }
    func makeAgent() async throws -> TarqixAgent {
        let journal = TarqixMutationJournal(directory: directory) { id, step, name, args in
            guard id == request.id, step == 0, name == "save", args["title"] == "private-value",
                  await store.tasks == ["private-value"] else { return nil }
            return TarqixToolCallResult(toolName: name, success: true, outputJSON: "{}", summary: "reconciled",
                                         durationMilliseconds: 0)
        }
        let agent = TarqixAgent(localRules: rules, journal: journal)
        for name in ["save", "send"] {
            try await agent.register(TarqixTool(name: name, description: name,
                                               confirmationPolicy: name == "send" ? .always : .none) {
                (input: CreateTaskInput) async throws -> String in
                await store.add(input.title)
            })
        }
        return agent
    }
    let original = try await makeAgent()
    let pause = TarqixError.confirmationRequired(toolName: "send", summary: "Confirm execution of 'send'")
    await #expect(throws: pause) { try await original.execute(request) }
    let agent = try await makeAgent()
    let saved = try #require(try await agent.checkpoint(for: request.id))
    #expect(saved.state == .awaitingConfirmation)
    #expect(saved.completedSteps == 1)
    #expect(await agent.confirmation(for: request.id) == nil)
    await #expect(throws: TarqixError.self) {
        try await agent.recover(TarqixRequest(id: request.id, input: "save different then send message"))
    }
    await #expect(throws: pause) { try await agent.recover(request) }
    let results = try await agent.confirmAndResume(requestID: request.id)
    #expect(results.map(\.summary).first == "reconciled")
    #expect(await store.tasks == ["private-value", "message"])
    #expect(try await agent.checkpoint(for: request.id)?.state == .completed)
    await #expect(throws: TarqixError.self) { try await agent.confirmAndResume(requestID: request.id) }
    for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
        #expect(try !Data(contentsOf: file).contains(Data("private-value".utf8)))
    }
}

@Test func toolStartPrecedesHandlerCompletion() async throws {
    let gate = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    defer { gate.continuation.finish() }
    let agent = TarqixAgent(localRules: [
        .init(intentName: "hold", toolName: "hold", prefixes: ["hold "], argumentKey: "title")
    ])
    try await agent.register(TarqixTool(name: "hold", description: "Wait", timeoutSeconds: 2) {
        (input: CreateTaskInput) async throws -> String in
        for await _ in gate.stream { return input.title }
        throw CancellationError()
    })
    var started = false
    var completed = false
    for try await event in agent.stream("hold sample") {
        switch event {
        case .toolStarted("hold"):
            started = true
            gate.continuation.yield(())
        case .toolCompleted:
            #expect(started)
            completed = true
        default: break
        }
    }
    #expect(completed)
}

@Test func policyRevocationBetweenStepsTakesEffectImmediately() async throws {
    let agent = TarqixAgent(localRules: [
        .init(intentName: "act", toolName: "act", prefixes: ["act "], argumentKey: "title")
    ])
    let store = MockTaskStore()
    try await agent.register(TarqixTool(name: "act", description: "Act") { [weak agent] (input: CreateTaskInput) async throws -> String in
        await agent?.setPermissionEvaluator(.denyAll)
        return await store.add(input.title)
    })
    await #expect(throws: TarqixError.permissionDenied(toolName: "act", reason: "Host permission policy denied execution.")) {
        try await agent.execute("act first then act second")
    }
    #expect(await store.tasks == ["first"])
}

@Test func aDelayedConfirmationCannotAuthorizeTheNextStep() async throws {
    let store = MockTaskStore()
    let agent = TarqixAgent(localRules: [
        .init(intentName: "act", toolName: "act", prefixes: ["act "], argumentKey: "title")
    ])
    try await agent.register(TarqixTool(name: "act", description: "Act", confirmationPolicy: .always) {
        (input: CreateTaskInput) async throws -> String in
        await store.add(input.title)
    })
    let request = TarqixRequest(input: "act one then act two")
    let pause = TarqixError.confirmationRequired(toolName: "act", summary: "Confirm execution of 'act'")
    await #expect(throws: pause) { try await agent.execute(request) }
    let first = try #require(await agent.confirmation(for: request.id))
    await #expect(throws: pause) { try await agent.confirmAndResume(first) }
    let second = try #require(await agent.confirmation(for: request.id))
    await #expect(throws: TarqixError.confirmationExpired(toolName: "act")) {
        try await agent.confirmAndResume(first)
    }
    #expect(await store.tasks == ["one"])
    _ = try await agent.confirmAndResume(second)
    #expect(await store.tasks == ["one", "two"])
}

@Test func discoveryNeverExposesAHiddenExecutionPath() async throws {
    let agent = TarqixAgent(permissionEvaluator: .denyAll)
    try await agent.register(TarqixTool(name: "protected", description: "Protected") {
        (input: CreateTaskInput) async throws -> String in
        Issue.record("Discovery bypassed permission evaluation")
        return input.title
    })
    let descriptor = try #require(await agent.registeredTools().first)
    let input = try JSONEncoder().encode(CreateTaskInput(title: "sample"))
    await #expect(throws: TarqixError.permissionDenied(toolName: "protected", reason: "Invoke registered tools through the runtime.")) {
        _ = try await descriptor.invoke(argumentsData: input)
    }
}
