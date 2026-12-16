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

    @Test("MCPClient enforces localOnly egress and explicit host permissions")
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
        let offlineClient = TarqixMCPClient(server: server, transport: MockMCPTransport())
        await #expect(throws: TarqixError.permissionDenied(toolName: "mcp:discover:s1", reason: "Remote MCP operation 'mcp:discover:s1' is blocked under localOnly policy.")) {
            _ = try await offlineClient.discoverTools()
        }

        let client = TarqixMCPClient(server: server, transport: MockMCPTransport(), routingPolicy: .localFirst)
        let tools = try await client.discoverTools()
        #expect(tools.count == 1)

        // Default permissionEvaluator is .denyAll
        await #expect(throws: TarqixError.permissionDenied(toolName: "remote_lookup", reason: "Host permission policy denied MCP tool 'remote_lookup'.")) {
            _ = try await client.invokeTool(name: "remote_lookup", arguments: [:])
        }

        let result = try await client.invokeTool(name: "remote_lookup", arguments: [:], permissionEvaluator: .allowAll)
        #expect(result.summary == "ok:remote_lookup")
    }

    @Test("HTTP MCP transport negotiates JSON-RPC 2.0 and bridges namespaced tools")
    func httpMCPTransportAndBridge() async throws {
        final class MockURLProtocol: URLProtocol, @unchecked Sendable {
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                let bodyData = request.httpBody ?? (request.httpBodyStream.flatMap { stream in
                    stream.open(); defer { stream.close() }
                    var data = Data()
                    let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 1024)
                    defer { buf.deallocate() }
                    while stream.hasBytesAvailable {
                        let read = stream.read(buf, maxLength: 1024)
                        if read > 0 { data.append(buf, count: read) } else { break }
                    }
                    return data
                }) ?? Data()
                let reqObj = (try? JSONDecoder().decode([String: TarqixJSONValue].self, from: bodyData)) ?? [:]
                let method: String
                if case .string(let m) = reqObj["method"] { method = m } else { method = "" }
                let reqID: String
                if case .string(let rid) = reqObj["id"] { reqID = rid } else { reqID = "0" }

                let resultJSON: String
                switch method {
                case "initialize":
                    resultJSON = #"{"jsonrpc":"2.0","id":"\#(reqID)","result":{"protocolVersion":"2025-03-26"}}"#
                case "notifications/initialized":
                    resultJSON = #"{}"#
                case "tools/list":
                    resultJSON = #"{"jsonrpc":"2.0","id":"\#(reqID)","result":{"tools":[{"name":"ping","description":"Ping remote","inputSchema":{"type":"object","properties":{"count":{"type":"integer"}},"required":["count"]}},{"name":"fail_tool","description":"Fails"}]}}"#
                case "tools/call":
                    var toolName = ""
                    if case .object(let p) = reqObj["params"], case .string(let tn) = p["name"] {
                        toolName = tn
                    }
                    if toolName == "fail_tool" {
                        resultJSON = #"{"jsonrpc":"2.0","id":"\#(reqID)","result":{"isError":true,"content":[{"type":"text","text":"remote error"}]}}"#
                    } else {
                        resultJSON = #"{"jsonrpc":"2.0","id":"\#(reqID)","result":{"content":[{"type":"text","text":"pong"}]}}"#
                    }
                default:
                    resultJSON = #"{"jsonrpc":"2.0","id":"\#(reqID)","error":{"message":"Unknown method"}}"#
                }
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(resultJSON.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)

        let transport = TarqixHTTPMCPTransport(session: session) { "secret-token" }
        let server = TarqixMCPServerDescriptor(id: "mcp1", name: "HTTPMCP", endpointURL: URL(string: "https://mcp.local/rpc")!)
        let mcp = TarqixMCPClient(server: server, transport: transport, routingPolicy: .localFirst)

        let discovered = try await mcp.discoverTools()
        #expect(discovered.count == 2)
        #expect(discovered[0].inputSchema.required == ["count"])
        #expect(discovered[0].inputSchema.schemaProperties["count"]?.type == "integer")

        let failResult = try await mcp.invokeTool(
            name: "fail_tool",
            structuredArguments: ["nested": .object(["flag": .bool(true)])],
            permissionEvaluator: .allowAll
        )
        #expect(failResult.success == false)
        #expect(failResult.summary == "remote error")

        // Non-HTTPS remote endpoint is rejected
        let insecureServer = TarqixMCPServerDescriptor(id: "insecure", name: "Insecure", endpointURL: URL(string: "http://remote.example.com/rpc")!)
        let insecureClient = TarqixMCPClient(server: insecureServer, transport: transport, routingPolicy: .localFirst)
        await #expect(throws: TarqixError.permissionDenied(toolName: "mcp:discover:insecure", reason: "MCP server endpoint must use HTTPS (or HTTP on loopback only).")) {
            _ = try await insecureClient.discoverTools()
        }

        let registryA = TarqixToolRegistry()
        let bridged = try await mcp.registerAuthorizedTools(
            into: registryA,
            namespace: "ext",
            allowedToolNames: ["ping"],
            permissionEvaluator: .allowAll
        )
        #expect(bridged == ["ext.ping"])

        // Default confirmationPolicy is .always
        await #expect(throws: TarqixError.confirmationRequired(toolName: "ext.ping", summary: "Confirm execution of 'ext.ping'")) {
            _ = try await registryA.execute(toolName: "ext.ping", structuredArguments: ["count": .number(1)])
        }

        let registryB = TarqixToolRegistry()
        _ = try await mcp.registerAuthorizedTools(
            into: registryB,
            namespace: "ext",
            allowedToolNames: ["ping"],
            confirmationPolicy: .none,
            permissionEvaluator: .allowAll
        )
        let execResult = try await registryB.execute(toolName: "ext.ping", structuredArguments: ["count": .number(1)])
        #expect(execResult.summary == "pong")
    }

    @Test("ToolRegistry enforces schema even when properties and required are empty")
    func enforcesSchemaWithEmptyProperties() async throws {
        struct AnyObj: Codable & Sendable {}
        let registry = TarqixToolRegistry()
        try await registry.register(TarqixTool<AnyObj, String>(
            name: "strict_empty",
            description: "Rejects unexpected args",
            inputSchema: TarqixJSONSchema(type: "object", additionalProperties: false)
        ) { _ in "ok" })

        await #expect(throws: TarqixError.invalidToolArguments(
            toolName: "strict_empty",
            reason: "$: Unexpected additional property 'extra'."
        )) {
            _ = try await registry.execute(toolName: "strict_empty", structuredArguments: ["extra": .bool(true)])
        }
    }
}
