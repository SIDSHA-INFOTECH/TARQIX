//
// TarqixHarnessTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import Testing
import TarqixCore
import TarqixTools
@testable import TarqixHarness

private struct PingInput: Codable, Sendable {
    let value: String
}

private struct PingOutput: Codable, Sendable {
    let pong: String
}

@Suite("TarqixHarness Runtime Tests")
struct TarqixHarnessTests {
    @Test("Executes bounded tool call and completes")
    func boundedExecution() async throws {
        let registry = TarqixToolRegistry()
        try await registry.register(
            TarqixTool(name: "ping", description: "Ping", summaryBuilder: { $0.pong }) { (input: PingInput) async throws -> PingOutput in
                PingOutput(pong: "pong:\(input.value)")
            }
        )

        let harness = TarqixHarnessEngine(registry: registry)
        let result = try await harness.run { iteration, history in
            if iteration == 0 {
                return .invokeTool(toolName: "ping", arguments: ["value": "1"])
            }
            return .complete(history.first?.summary ?? "done")
        }

        #expect(result.text == "pong:1")
        #expect(result.toolResults.count == 1)
        #expect(await harness.state == .completed)
    }

    @Test("Detects repeated-action loop")
    func loopDetection() async throws {
        let registry = TarqixToolRegistry()
        try await registry.register(
            TarqixTool(name: "ping", description: "Ping") { (input: PingInput) async throws -> PingOutput in
                PingOutput(pong: input.value)
            }
        )

        let harness = TarqixHarnessEngine(registry: registry)
        await #expect(throws: TarqixError.invalidInput("Repeated-action loop detected for tool 'ping'.")) {
            _ = try await harness.run { _, _ in
                .invokeTool(toolName: "ping", arguments: ["value": "same"])
            }
        }
    }

    @Test("Runtime hook registry fails closed when a hook blocks execution")
    func runtimeHookBlocks() async {
        let registry = TarqixHookRegistry()
        await registry.register(
            TarqixRuntimeHook(id: "deny-delete", event: .beforeToolExecution) { ctx in
                if ctx["tool"] == "delete_all" {
                    return .block(reason: "Destructive tool blocked by policy")
                }
                return .proceed
            }
        )

        let blocked = await registry.evaluate(event: .beforeToolExecution, context: ["tool": "delete_all"])
        #expect(blocked == .block(reason: "Destructive tool blocked by policy"))

        let allowed = await registry.evaluate(event: .beforeToolExecution, context: ["tool": "list_tasks"])
        #expect(allowed == .proceed)
    }

    @Test("AgentDefinition and JSONSchema preserve configuration")
    func agentDefinitionAndSchema() {
        let schema = TarqixJSONSchema(
            properties: ["title": "string"],
            required: ["title"]
        )
        let def = TarqixAgentDefinition(
            id: "planner",
            name: "Planner",
            instructions: "Plan tasks safely",
            allowedTools: ["create_task"]
        )
        #expect(schema.required == ["title"])
        #expect(def.allowedTools == ["create_task"])
    }
}

@Test func proposalCannotBypassConfirmation() async throws {
    let registry = TarqixToolRegistry()
    try await registry.register(TarqixTool(name: "erase", description: "Erase", sideEffect: .destructive,
                                          confirmationPolicy: .destructiveOnly) { (input: PingInput) async throws -> PingOutput in
        Issue.record("Unconfirmed handler executed")
        return .init(pong: input.value)
    })
    let engine = TarqixHarnessEngine(registry: registry)
    await #expect(throws: TarqixError.confirmationRequired(toolName: "erase", summary: "Confirm execution of 'erase'")) {
        _ = try await engine.run { _, _ in .invokeTool(toolName: "erase", arguments: ["value": "1"]) }
    }
    #expect(await engine.state == .awaitingConfirmation)
}

@Test func localOnlyDeniesExternalMutation() async throws {
    let registry = TarqixToolRegistry()
    try await registry.register(TarqixTool(name: "external", description: "External", sideEffect: .externalMutation) {
        (input: PingInput) async throws -> String in
        Issue.record("Offline policy bypassed")
        return input.value
    })
    let engine = TarqixHarnessEngine(registry: registry)
    await #expect(throws: TarqixError.permissionDenied(toolName: "external", reason: "External mutation forbidden offline.")) {
        _ = try await engine.run { _, _ in .invokeTool(toolName: "external", arguments: ["value": "x"]) }
    }
    #expect(await engine.state == .failed)
}

@Test func cancelledDecisionCannotDispatch() async throws {
    let engine = TarqixHarnessEngine(registry: TarqixToolRegistry())
    let task = Task {
        try await engine.run { _, _ in
            try await Task.sleep(for: .seconds(10))
            return .complete("late")
        }
    }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
    #expect(await engine.state == .cancelled)
}

@Test func skillRegistryEnforcesHostApprovalAndDependencies() async throws {
    let registry = TarqixSkillRegistry()
    let skill = TarqixSkill(id: "summarize", description: "Summarize notes", allowedTools: ["read_note"])
    await #expect(throws: TarqixError.permissionDenied(toolName: "summarize", reason: "Skill 'summarize' is not approved by host.")) {
        try await registry.register(skill)
    }

    await registry.approve(skillID: "summarize")
    try await registry.register(skill)
    try await registry.activate(skillID: "summarize")
    #expect(await registry.activeSkills().map(\.id) == ["summarize"])
}

@Test func auditLoggerRedactsSensitiveMetadataAndBoundsCapacity() async throws {
    let logger = TarqixAuditLogger(maxEvents: 2)
    let reqID = UUID()
    await logger.record(TarqixAuditEvent(
        requestID: reqID,
        category: .authorization,
        action: "tokenCheck",
        outcome: "allowed",
        metadata: ["apiKey": "sk-secret-123", "tool": "create_task"]
    ))
    await logger.record(TarqixAuditEvent(requestID: reqID, category: .tool, action: "step1", outcome: "ok"))
    await logger.record(TarqixAuditEvent(requestID: reqID, category: .tool, action: "step2", outcome: "ok"))

    let all = await logger.events()
    #expect(all.count == 2)
    #expect(all.map(\.action) == ["step1", "step2"])

    let redacted = TarqixAuditEvent.redact(["Authorization": "Bearer abc", "tool": "ping"])
    #expect(redacted["Authorization"] == "[REDACTED]")
    #expect(redacted["tool"] == "ping")

    let otlp = try await logger.exportOpenTelemetryJSON()
    let otlpString = String(data: otlp, encoding: .utf8) ?? ""
    #expect(otlpString.contains("tarqix.outcome"))
}
