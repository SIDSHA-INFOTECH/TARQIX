//
// TarqixToolsTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import Testing
import TarqixCore
@testable import TarqixTools

private struct EchoInput: Codable, Sendable {
    let message: String
}

private struct EchoOutput: Codable, Sendable {
    let echoed: String
}

@Suite("TarqixTools Registry Tests")
struct TarqixToolsTests {
    @Test("Register and execute typed tool")
    func registerAndExecute() async throws {
        let registry = TarqixToolRegistry()
        let tool = TarqixTool(
            name: "echo",
            description: "Echoes a message",
            requiredArguments: ["message"],
            summaryBuilder: { "Echoed: \($0.echoed)" }
        ) { (input: EchoInput) async throws -> EchoOutput in
            EchoOutput(echoed: input.message)
        }

        try await registry.register(tool)
        let result = try await registry.execute(
            toolName: "echo",
            arguments: ["message": "Hello TARQIX"]
        )

        #expect(result.success)
        #expect(result.summary == "Echoed: Hello TARQIX")
    }

    @Test("Duplicate registration throws duplicateToolRegistration")
    func duplicateRegistration() async throws {
        let registry = TarqixToolRegistry()
        let tool = TarqixTool(name: "echo", description: "Echo") { (input: EchoInput) async throws -> EchoOutput in
            EchoOutput(echoed: input.message)
        }
        try await registry.register(tool)

        await #expect(throws: TarqixError.duplicateToolRegistration("echo")) {
            try await registry.register(tool)
        }
    }

    @Test("Missing required argument throws invalidToolArguments")
    func missingRequiredArgument() async throws {
        let registry = TarqixToolRegistry()
        let tool = TarqixTool(
            name: "echo",
            description: "Echo",
            requiredArguments: ["message"]
        ) { (input: EchoInput) async throws -> EchoOutput in
            EchoOutput(echoed: input.message)
        }
        try await registry.register(tool)

        await #expect(throws: TarqixError.self) {
            try await registry.execute(toolName: "echo", arguments: [:])
        }
    }

    @Test("Permission denial blocks tool execution")
    func permissionDenied() async throws {
        let registry = TarqixToolRegistry()
        let tool = TarqixTool(name: "echo", description: "Echo") { (input: EchoInput) async throws -> EchoOutput in
            EchoOutput(echoed: input.message)
        }
        try await registry.register(tool)

        await #expect(throws: TarqixError.permissionDenied(toolName: "echo", reason: "Host permission policy denied execution.")) {
            try await registry.execute(
                toolName: "echo",
                arguments: ["message": "hi"],
                permissionEvaluator: .denyAll
            )
        }
    }

    @Test("Concurrent registry access is safe")
    func concurrentAccess() async throws {
        let registry = TarqixToolRegistry()
        let tool = TarqixTool(name: "echo", description: "Echo") { (input: EchoInput) async throws -> EchoOutput in
            EchoOutput(echoed: input.message)
        }
        try await registry.register(tool)

        try await withThrowingTaskGroup(of: TarqixToolCallResult.self) { group in
            for i in 0..<20 {
                group.addTask {
                    try await registry.execute(toolName: "echo", arguments: ["message": "msg-\(i)"])
                }
            }
            var count = 0
            for try await res in group {
                #expect(res.success)
                count += 1
            }
            #expect(count == 20)
        }
    }

    @Test("MCPClient discovers tools and enforces host permissions")
    func mcpClientAuthorization() async throws {
        struct MockMCPTransport: TarqixMCPTransport {
            func listTools(server: TarqixMCPServerDescriptor) async throws -> [TarqixMCPToolDescriptor] {
                [TarqixMCPToolDescriptor(name: "remote_lookup", description: "Lookup")]
            }
            func callTool(server: TarqixMCPServerDescriptor, toolName: String, arguments: [String: String]) async throws -> String {
                "ok:\(toolName)"
            }
        }

        let server = TarqixMCPServerDescriptor(id: "s1", name: "LocalMCP", endpointURL: URL(string: "https://example.com/mcp")!)
        let client = TarqixMCPClient(server: server, transport: MockMCPTransport())
        let tools = try await client.discoverTools()
        #expect(tools.count == 1)

        await #expect(throws: TarqixError.permissionDenied(toolName: "remote_lookup", reason: "Host permission policy denied MCP tool 'remote_lookup'.")) {
            _ = try await client.invokeTool(name: "remote_lookup", arguments: [:], permissionEvaluator: .denyAll)
        }

        let result = try await client.invokeTool(name: "remote_lookup", arguments: [:], permissionEvaluator: .allowAll)
        #expect(result.summary == "ok:remote_lookup")
    }
}
