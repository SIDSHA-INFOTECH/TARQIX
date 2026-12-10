//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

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
}
