// TarqixMCPClient.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Descriptor for a remote or local MCP server.
public struct TarqixMCPServerDescriptor: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let endpointURL: URL

    public init(id: String, name: String, endpointURL: URL) {
        self.id = id
        self.name = name
        self.endpointURL = endpointURL
    }
}

/// Discovered MCP tool metadata.
public struct TarqixMCPToolDescriptor: Sendable, Codable, Equatable {
    public let name: String
    public let description: String
    public let inputSchema: TarqixJSONSchema

    public init(name: String, description: String, inputSchema: TarqixJSONSchema = TarqixJSONSchema()) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

/// Structured result returned by an MCP tool invocation.
public struct TarqixMCPToolResult: Sendable, Equatable {
    public let isError: Bool
    public let text: String
    public let structuredContent: TarqixJSONValue?

    public init(isError: Bool = false, text: String, structuredContent: TarqixJSONValue? = nil) {
        self.isError = isError
        self.text = text
        self.structuredContent = structuredContent
    }
}

/// Replaceable transport for MCP JSON-RPC communication.
public protocol TarqixMCPTransport: Sendable {
    func listTools(server: TarqixMCPServerDescriptor) async throws -> [TarqixMCPToolDescriptor]
    func callTool(
        server: TarqixMCPServerDescriptor,
        toolName: String,
        arguments: [String: String]
    ) async throws -> String
    func callToolStructured(
        server: TarqixMCPServerDescriptor,
        toolName: String,
        arguments: [String: TarqixJSONValue]
    ) async throws -> TarqixMCPToolResult
}

public extension TarqixMCPTransport {
    func callToolStructured(
        server: TarqixMCPServerDescriptor,
        toolName: String,
        arguments: [String: TarqixJSONValue]
    ) async throws -> TarqixMCPToolResult {
        let stringArgs = arguments.mapValues { value -> String in
            switch value {
            case .string(let s): return s
            case .number(let n): return n.rounded(.towardZero) == n ? String(Int64(n)) : String(n)
            case .bool(let b): return String(b)
            case .null: return "null"
            case .array, .object:
                if let data = try? JSONEncoder().encode(value), let s = String(data: data, encoding: .utf8) { return s }
                return ""
            }
        }
        let text = try await callTool(server: server, toolName: toolName, arguments: stringArgs)
        return TarqixMCPToolResult(isError: false, text: text)
    }
}

/// MCP client enforcing TARQIX host permission and offline egress policies on remote tool invocations.
public actor TarqixMCPClient {
    private let server: TarqixMCPServerDescriptor
    private let transport: TarqixMCPTransport
    private let routingPolicy: TarqixRoutingPolicy

    public init(
        server: TarqixMCPServerDescriptor,
        transport: TarqixMCPTransport,
        routingPolicy: TarqixRoutingPolicy = .localOnly
    ) {
        self.server = server
        self.transport = transport
        self.routingPolicy = routingPolicy
    }

    private func ensureRemoteAllowed(operation: String) throws {
        if routingPolicy == .localOnly {
            throw TarqixError.permissionDenied(
                toolName: operation,
                reason: "Remote MCP operation '\(operation)' is blocked under localOnly policy."
            )
        }
        let scheme = server.endpointURL.scheme?.lowercased()
        let host = server.endpointURL.host?.lowercased() ?? ""
        let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1"
        if scheme != "https" && !(scheme == "http" && isLoopback) {
            throw TarqixError.permissionDenied(
                toolName: operation,
                reason: "MCP server endpoint must use HTTPS (or HTTP on loopback only)."
            )
        }
    }

    public func discoverTools() async throws -> [TarqixMCPToolDescriptor] {
        try ensureRemoteAllowed(operation: "mcp:discover:\(server.id)")
        return try await transport.listTools(server: server)
    }

    public func invokeTool(
        name: String,
        arguments: [String: String],
        sideEffect: TarqixToolSideEffect = .externalMutation,
        permissionEvaluator: TarqixToolPermissionEvaluator = .denyAll
    ) async throws -> TarqixToolCallResult {
        try await invokeTool(
            name: name,
            structuredArguments: arguments.mapValues { .string($0) },
            sideEffect: sideEffect,
            permissionEvaluator: permissionEvaluator
        )
    }

    public func invokeTool(
        name: String,
        structuredArguments: [String: TarqixJSONValue],
        sideEffect: TarqixToolSideEffect = .externalMutation,
        permissionEvaluator: TarqixToolPermissionEvaluator = .denyAll
    ) async throws -> TarqixToolCallResult {
        try ensureRemoteAllowed(operation: name)
        let permitted = await permissionEvaluator.isPermitted(toolName: name, sideEffect: sideEffect)
        guard permitted else {
            throw TarqixError.permissionDenied(
                toolName: name,
                reason: "Host permission policy denied MCP tool '\(name)'."
            )
        }

        let start = ContinuousClock.now
        let mcpResult = try await transport.callToolStructured(
            server: server,
            toolName: name,
            arguments: structuredArguments
        )
        let elapsed = start.duration(to: ContinuousClock.now)
        let ms = Double(elapsed.components.seconds) * 1000.0
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0

        let outputJSON: String
        if let structured = mcpResult.structuredContent,
           let data = try? JSONEncoder().encode(structured),
           let encoded = String(data: data, encoding: .utf8) {
            outputJSON = encoded
        } else {
            outputJSON = mcpResult.text
        }

        return TarqixToolCallResult(
            toolName: name,
            success: !mcpResult.isError,
            outputJSON: outputJSON,
            summary: mcpResult.text,
            durationMilliseconds: ms
        )
    }
}

/// Concrete JSON-RPC 2.0 Streamable HTTP transport for MCP servers.
public actor TarqixHTTPMCPTransport: TarqixMCPTransport {
    private let session: URLSession
    private let authTokenProvider: (@Sendable () async -> String?)?
    public let protocolVersion: String
    private let timeoutSeconds: TimeInterval
    private let maxResponseBytes: Int
    private var sessionIDs: [String: String] = [:]

    public init(
        session: URLSession = .shared,
        protocolVersion: String = "2025-03-26",
        timeoutSeconds: TimeInterval = 30.0,
        maxResponseBytes: Int = 4 * 1024 * 1024,
        authTokenProvider: (@Sendable () async -> String?)? = nil
    ) {
        self.session = session
        self.protocolVersion = protocolVersion
        self.timeoutSeconds = timeoutSeconds
        self.maxResponseBytes = maxResponseBytes
        self.authTokenProvider = authTokenProvider
    }

    public func listTools(server: TarqixMCPServerDescriptor) async throws -> [TarqixMCPToolDescriptor] {
        let initResult = try await sendJSONRPC(
            serverID: server.id,
            to: server.endpointURL,
            method: "initialize",
            params: .object([
                "protocolVersion": .string(protocolVersion),
                "capabilities": .object([:]),
                "clientInfo": .object(["name": .string("TarqixKit"), "version": .string("0.11.0")])
            ])
        )
        guard case .object(let initObj) = initResult,
              case .string(let negotiatedVersion) = initObj["protocolVersion"],
              !negotiatedVersion.isEmpty else {
            throw TarqixError.toolExecutionFailed(
                toolName: "initialize",
                reason: "MCP server did not return a valid protocolVersion."
            )
        }
        try await sendNotification(serverID: server.id, to: server.endpointURL, method: "notifications/initialized")
        let response = try await sendJSONRPC(serverID: server.id, to: server.endpointURL, method: "tools/list", params: .object([:]))
        guard case .object(let result) = response,
              case .array(let items) = result["tools"] else {
            return []
        }
        var descriptors: [TarqixMCPToolDescriptor] = []
        for item in items {
            guard case .object(let dict) = item,
                  case .string(let name) = dict["name"],
                  !name.isEmpty else {
                throw TarqixError.invalidInput("Malformed tool descriptor in MCP tools/list response.")
            }
            let desc: String
            if case .string(let d) = dict["description"] { desc = d } else { desc = "" }
            var schema = TarqixJSONSchema()
            if let rawSchema = dict["inputSchema"] {
                guard case .object = rawSchema,
                      let encoded = try? JSONEncoder().encode(rawSchema),
                      let decoded = try? JSONDecoder().decode(TarqixJSONSchema.self, from: encoded) else {
                    throw TarqixError.invalidInput("Malformed inputSchema for MCP tool '\(name)'.")
                }
                schema = decoded
            }
            descriptors.append(TarqixMCPToolDescriptor(name: name, description: desc, inputSchema: schema))
        }
        return descriptors
    }

    public func callTool(
        server: TarqixMCPServerDescriptor,
        toolName: String,
        arguments: [String: String]
    ) async throws -> String {
        let structured = arguments.mapValues { TarqixJSONValue.string($0) }
        let res = try await callToolStructured(server: server, toolName: toolName, arguments: structured)
        if res.isError {
            throw TarqixError.toolExecutionFailed(toolName: toolName, reason: res.text)
        }
        return res.text
    }

    public func callToolStructured(
        server: TarqixMCPServerDescriptor,
        toolName: String,
        arguments: [String: TarqixJSONValue]
    ) async throws -> TarqixMCPToolResult {
        let response = try await sendJSONRPC(
            serverID: server.id,
            to: server.endpointURL,
            method: "tools/call",
            params: .object([
                "name": .string(toolName),
                "arguments": .object(arguments)
            ])
        )
        guard case .object(let result) = response else {
            throw TarqixError.toolExecutionFailed(toolName: toolName, reason: "Malformed MCP tools/call result envelope.")
        }
        let isError: Bool
        if case .bool(let flag) = result["isError"] { isError = flag } else { isError = false }

        var texts: [String] = []
        if case .array(let content) = result["content"] {
            for block in content {
                if case .object(let obj) = block, case .string(let t) = obj["text"] {
                    texts.append(t)
                }
            }
        }
        let combinedText = texts.isEmpty ? "{}" : texts.joined(separator: "\n")
        return TarqixMCPToolResult(
            isError: isError,
            text: combinedText,
            structuredContent: result["structuredContent"]
        )
    }

    private func sendNotification(serverID: String, to url: URL, method: String) async throws {
        var req = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let sid = sessionIDs[serverID] {
            req.setValue(sid, forHTTPHeaderField: "Mcp-Session-Id")
        }
        if let token = await authTokenProvider?(), !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let payload: [String: TarqixJSONValue] = [
            "jsonrpc": .string("2.0"),
            "method": .string(method)
        ]
        req.httpBody = try JSONEncoder().encode(payload)
        _ = try? await session.data(for: req)
    }

    private func sendJSONRPC(
        serverID: String,
        to url: URL,
        method: String,
        params: TarqixJSONValue
    ) async throws -> TarqixJSONValue {
        let requestID = UUID().uuidString
        var req = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let sid = sessionIDs[serverID] {
            req.setValue(sid, forHTTPHeaderField: "Mcp-Session-Id")
        }
        if let token = await authTokenProvider?(), !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let payload: [String: TarqixJSONValue] = [
            "jsonrpc": .string("2.0"),
            "id": .string(requestID),
            "method": .string(method),
            "params": params
        ]
        req.httpBody = try JSONEncoder().encode(payload)

        let (data, httpResp) = try await session.data(for: req)
        guard data.count <= maxResponseBytes else {
            throw TarqixError.toolExecutionFailed(toolName: method, reason: "MCP response exceeded maxResponseBytes (\(maxResponseBytes)).")
        }
        if let http = httpResp as? HTTPURLResponse {
            if !(200...299).contains(http.statusCode) {
                throw TarqixError.toolExecutionFailed(toolName: method, reason: "HTTP \(http.statusCode)")
            }
            if let sid = http.value(forHTTPHeaderField: "Mcp-Session-Id"), !sid.isEmpty {
                sessionIDs[serverID] = sid
            }
        }

        let jsonData = extractJSONPayload(from: data, response: httpResp)
        let decoded = try JSONDecoder().decode([String: TarqixJSONValue].self, from: jsonData)
        guard case .string("2.0") = decoded["jsonrpc"],
              case .string(let responseID) = decoded["id"],
              responseID == requestID else {
            throw TarqixError.toolExecutionFailed(
                toolName: method,
                reason: "JSON-RPC response ID mismatch or invalid JSON-RPC 2.0 envelope."
            )
        }
        if case .object(let err) = decoded["error"], case .string(let msg) = err["message"] {
            throw TarqixError.toolExecutionFailed(toolName: method, reason: msg)
        }
        return decoded["result"] ?? .null
    }

    private func extractJSONPayload(from data: Data, response: URLResponse) -> Data {
        if let http = response as? HTTPURLResponse,
           let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
           contentType.contains("text/event-stream"),
           let text = String(data: data, encoding: .utf8) {
            let lines = text.components(separatedBy: .newlines)
            for line in lines.reversed() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("data:") {
                    let jsonString = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    if let extracted = jsonString.data(using: .utf8), !jsonString.isEmpty {
                        return extracted
                    }
                }
            }
        }
        return data
    }
}

extension TarqixMCPClient {
    /// Bridges explicitly authorized MCP tools into a local `TarqixToolRegistry` with namespace isolation.
    public func registerAuthorizedTools(
        into registry: TarqixToolRegistry,
        namespace: String,
        allowedToolNames: Set<String>? = nil,
        sideEffect: TarqixToolSideEffect = .externalMutation,
        confirmationPolicy: TarqixToolConfirmationPolicy = .always,
        permissionEvaluator: TarqixToolPermissionEvaluator = .denyAll
    ) async throws -> [String] {
        let tools = try await discoverTools()
        var registeredNames: [String] = []
        for descriptor in tools {
            if let allowedToolNames, !allowedToolNames.contains(descriptor.name) {
                continue
            }
            let namespaced = "\(namespace).\(descriptor.name)"
            guard await permissionEvaluator.isPermitted(toolName: namespaced, sideEffect: sideEffect) else {
                continue
            }
            let client = self
            let remoteName = descriptor.name
            let tool = TarqixTool<[String: TarqixJSONValue], String>(
                name: namespaced,
                description: descriptor.description,
                sideEffect: sideEffect,
                confirmationPolicy: confirmationPolicy,
                requiredArguments: descriptor.inputSchema.required,
                inputSchema: descriptor.inputSchema,
                summaryBuilder: { $0 }
            ) { args in
                let result = try await client.invokeTool(
                    name: remoteName,
                    structuredArguments: args,
                    sideEffect: sideEffect,
                    permissionEvaluator: permissionEvaluator
                )
                if !result.success {
                    throw TarqixError.toolExecutionFailed(toolName: namespaced, reason: result.summary)
                }
                return result.summary
            }
            try await registry.register(tool)
            registeredNames.append(namespaced)
        }
        return registeredNames
    }
}
