//
// TarqixAgentsTests.swift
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
@testable import TarqixAgents

private struct StepInput: Codable, Sendable {
    let value: String
}

private struct StepOutput: Codable, Sendable {
    let result: String
}

@Suite("TarqixAgents Orchestrator Tests")
struct TarqixAgentsTests {
    @Test("Executes multi-step plan in order")
    func multiStepPlan() async throws {
        let registry = TarqixToolRegistry()
        try await registry.register(
            TarqixTool(name: "step_tool", description: "Step", summaryBuilder: { $0.result }) { (input: StepInput) async throws -> StepOutput in
                StepOutput(result: "done:\(input.value)")
            }
        )

        let orchestrator = TarqixOrchestrator(registry: registry)
        let intent1 = TarqixIntent(name: "s1", confidence: 1.0, rawInput: "1", normalizedInput: "1")
        let intent2 = TarqixIntent(name: "s2", confidence: 1.0, rawInput: "2", normalizedInput: "2")
        let plan = TarqixExecutionPlan(steps: [
            TarqixExecutionStep(index: 0, intent: intent1, toolName: "step_tool", arguments: ["value": "A"]),
            TarqixExecutionStep(index: 1, intent: intent2, toolName: "step_tool", arguments: ["value": "B"])
        ])

        let results = try await orchestrator.execute(plan: plan)
        #expect(results.count == 2)
        #expect(results[0].summary == "done:A")
        #expect(results[1].summary == "done:B")
    }

    @Test("Pauses for confirmation and resumes on confirmAndResume")
    func confirmationAndResumption() async throws {
        let registry = TarqixToolRegistry()
        try await registry.register(
            TarqixTool(name: "danger_tool", description: "Danger", summaryBuilder: { $0.result }) { (input: StepInput) async throws -> StepOutput in
                StepOutput(result: "confirmed:\(input.value)")
            }
        )

        let orchestrator = TarqixOrchestrator(registry: registry)
        let intent = TarqixIntent(name: "danger", confidence: 1.0, rawInput: "x", normalizedInput: "x")
        let plan = TarqixExecutionPlan(steps: [
            TarqixExecutionStep(
                index: 0,
                intent: intent,
                toolName: "danger_tool",
                arguments: ["value": "42"],
                requiresConfirmation: true
            )
        ])

        await #expect(throws: TarqixError.confirmationRequired(toolName: "danger_tool", summary: "Confirm execution of 'danger_tool'")) {
            try await orchestrator.execute(plan: plan)
        }

        let resumed = try await orchestrator.confirmAndResume(planID: plan.id)
        #expect(resumed.count == 1)
        #expect(resumed[0].summary == "confirmed:42")
    }

    @Test("A2AClient enforces localOnly egress and explicit authorization on delegation")
    func a2aClientDelegation() async throws {
        struct MockA2ATransport: TarqixA2ATransport {
            func fetchAgentCard(from url: URL) async throws -> TarqixA2AAgentCard {
                TarqixA2AAgentCard(id: "remote-1", name: "Helper", endpointURL: url, capabilities: ["search"])
            }
            func sendTask(to agent: TarqixA2AAgentCard, input: String) async throws -> TarqixA2ATaskResult {
                TarqixA2ATaskResult(taskID: "t1", state: .completed, outputText: "done:\(input)")
            }
        }

        let url = URL(string: "https://example.com/a2a")!
        let offlineClient = TarqixA2AClient(transport: MockA2ATransport())
        await #expect(throws: TarqixError.permissionDenied(toolName: "a2a:discover", reason: "Remote A2A operation 'a2a:discover' is blocked under localOnly policy.")) {
            _ = try await offlineClient.discoverAgent(at: url)
        }

        let client = TarqixA2AClient(transport: MockA2ATransport(), routingPolicy: .localFirst)
        let card = try await client.discoverAgent(at: url)
        #expect(card.id == "remote-1")

        // Default isAuthorized is false
        await #expect(throws: TarqixError.permissionDenied(toolName: "a2a:remote-1", reason: "Remote A2A delegation is not authorized.")) {
            _ = try await client.delegateTask(to: card, input: "hello")
        }

        let result = try await client.delegateTask(to: card, input: "hello", isAuthorized: true)
        #expect(result.state == .completed)
        #expect(result.outputText == "done:hello")

        // Trust registry & delegation depth limits
        await client.trust(agentID: card.id)
        let trustedResult = try await client.delegateTask(to: card, input: "via-trust")
        #expect(trustedResult.outputText == "done:via-trust")

        await #expect(throws: TarqixError.invalidInput("A2A delegation depth (3) exceeded maxDelegationDepth (3).")) {
            _ = try await client.delegateTask(to: card, input: "deep", depth: 3)
        }
    }

    @Test("TarqixAgentSupervisor enforces bounded delegation depth and cycle detection")
    func supervisorBoundedDelegation() async throws {
        let supervisor = TarqixAgentSupervisor(maxDelegationDepth: 2)
        try await supervisor.registerSpecialist(
            definition: TarqixAgentDefinition(id: "summarizer", name: "Summarizer", instructions: "Summarize")
        ) { input in
            "summary:\(input)"
        }

        let out = try await supervisor.delegate(to: "summarizer", input: "doc")
        #expect(out == "summary:doc")

        await #expect(throws: TarqixError.invalidInput("Recursive specialist delegation cycle detected for 'summarizer'.")) {
            _ = try await supervisor.delegate(to: "summarizer", input: "doc", visited: ["summarizer"])
        }
        await #expect(throws: TarqixError.invalidInput("Delegation depth (2) exceeded maxDelegationDepth (2).")) {
            _ = try await supervisor.delegate(to: "summarizer", input: "doc", depth: 2)
        }
    }

    @Test("A2A status and cancel require authorization and reject unknown remote states")
    func a2aStatusCancelAndUnknownState() async throws {
        struct FailingStateTransport: TarqixA2ATransport {
            func fetchAgentCard(from url: URL) async throws -> TarqixA2AAgentCard {
                TarqixA2AAgentCard(id: "r1", name: "R1", endpointURL: url)
            }
            func sendTask(to agent: TarqixA2AAgentCard, input: String) async throws -> TarqixA2ATaskResult {
                TarqixA2ATaskResult(taskID: "t1", state: .completed, outputText: "ok")
            }
            func cancelTask(agent: TarqixA2AAgentCard, taskID: String) async throws -> TarqixA2ATaskResult {
                TarqixA2ATaskResult(taskID: taskID, state: .working, outputText: "still running")
            }
        }
        let card = TarqixA2AAgentCard(id: "r1", name: "R1", endpointURL: URL(string: "https://agent.local/a2a")!)
        let client = TarqixA2AClient(transport: FailingStateTransport(), routingPolicy: .localFirst)

        await #expect(throws: TarqixError.permissionDenied(toolName: "a2a:status:r1", reason: "Remote A2A status query is not authorized.")) {
            _ = try await client.taskStatus(agent: card, taskID: "t1")
        }
        await #expect(throws: TarqixError.toolExecutionFailed(toolName: "a2a:cancel:r1", reason: "Remote agent returned state 'working' instead of 'cancelled'.")) {
            _ = try await client.cancelTask(agent: card, taskID: "t1", isAuthorized: true)
        }
    }
}
