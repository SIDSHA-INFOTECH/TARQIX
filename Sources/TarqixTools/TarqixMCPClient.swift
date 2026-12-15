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

/// Replaceable transport for MCP JSON-RPC communication.
public protocol TarqixMCPTransport: Sendable {
    func listTools(server: TarqixMCPServerDescriptor) async throws -> [TarqixMCPToolDescriptor]
    func callTool(
        server: TarqixMCPServerDescriptor,
        toolName: String,
        arguments: [String: String]
    ) async throws -> String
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
        try ensureRemoteAllowed(operation: name)
        let permitted = await permissionEvaluator.isPermitted(toolName: name, sideEffect: sideEffect)
        guard permitted else {
            throw TarqixError.permissionDenied(
                toolName: name,
                reason: "Host permission policy denied MCP tool '\(name)'."
            )
        }

        let start = ContinuousClock.now
        let output = try await transport.callTool(server: server, toolName: name, arguments: arguments)
        let elapsed = start.duration(to: ContinuousClock.now)
        let ms = Double(elapsed.components.seconds) * 1000.0
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0

        return TarqixToolCallResult(
            toolName: name,
            success: true,
            outputJSON: output,
            summary: output,
            durationMilliseconds: ms
        )
    }
}

/// Concrete JSON-RPC 2.0 Streamable HTTP transport for MCP servers.
public struct TarqixHTTPMCPTransport: TarqixMCPTransport, Sendable {
    private let session: URLSession
    private let authTokenProvider: (@Sendable () async -> String?)?
    public let protocolVersion: String

    public init(
        session: URLSession = .shared,
        protocolVersion: String = "2025-03-26",
        authTokenProvider: (@Sendable () async -> String?)? = nil
    ) {
        self.session = session
        self.protocolVersion = protocolVersion
        self.authTokenProvider = authTokenProvider
    }

    public func listTools(server: TarqixMCPServerDescriptor) async throws -> [TarqixMCPToolDescriptor] {
        _ = try await sendJSONRPC(
            to: server.endpointURL,
            method: "initialize",
            params: .object([
                "protocolVersion": .string(protocolVersion),
                "clientInfo": .object(["name": .string("TarqixKit"), "version": .string("0.11.0")])
            ])
        )
        let response = try await sendJSONRPC(to: server.endpointURL, method: "tools/list", params: .object([:]))
        guard case .object(let result) = response,
              case .array(let items) = result["tools"] else {
            return []
        }
        return items.compactMap { item in
            guard case .object(let dict) = item,
                  case .string(let name) = dict["name"] else { return nil }
            let desc: String
            if case .string(let d) = dict["description"] { desc = d } else { desc = "" }
            return TarqixMCPToolDescriptor(name: name, description: desc)
        }
    }

    public func callTool(
        server: TarqixMCPServerDescriptor,
        toolName: String,
        arguments: [String: String]
    ) async throws -> String {
        let argObj = arguments.mapValues { TarqixJSONValue.string($0) }
        let response = try await sendJSONRPC(
            to: server.endpointURL,
            method: "tools/call",
            params: .object([
                "name": .string(toolName),
                "arguments": .object(argObj)
            ])
        )
        guard case .object(let result) = response,
              case .array(let content) = result["content"],
              case .object(let first) = content.first,
              case .string(let text) = first["text"] else {
            return "{}"
        }
        return text
    }

    private func sendJSONRPC(
        to url: URL,
        method: String,
        params: TarqixJSONValue
    ) async throws -> TarqixJSONValue {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = await authTokenProvider?(), !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let payload: [String: TarqixJSONValue] = [
            "jsonrpc": .string("2.0"),
            "id": .string(UUID().uuidString),
            "method": .string(method),
            "params": params
        ]
        req.httpBody = try JSONEncoder().encode(payload)

        let (data, httpResp) = try await session.data(for: req)
        if let http = httpResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw TarqixError.toolExecutionFailed(toolName: method, reason: "HTTP \(http.statusCode)")
        }
        let decoded = try JSONDecoder().decode([String: TarqixJSONValue].self, from: data)
        if case .object(let err) = decoded["error"], case .string(let msg) = err["message"] {
            throw TarqixError.toolExecutionFailed(toolName: method, reason: msg)
        }
        return decoded["result"] ?? .null
    }
}

extension TarqixMCPClient {
    /// Bridges discovered MCP tools into a local `TarqixToolRegistry` with namespace isolation.
    public func registerAuthorizedTools(
        into registry: TarqixToolRegistry,
        namespace: String,
        sideEffect: TarqixToolSideEffect = .externalMutation,
        confirmationPolicy: TarqixToolConfirmationPolicy = .always,
        permissionEvaluator: TarqixToolPermissionEvaluator = .denyAll
    ) async throws -> [String] {
        let tools = try await discoverTools()
        var registeredNames: [String] = []
        for descriptor in tools {
            let namespaced = "\(namespace).\(descriptor.name)"
            let client = self
            let remoteName = descriptor.name
            let tool = TarqixTool<[String: String], String>(
                name: namespaced,
                description: descriptor.description,
                sideEffect: sideEffect,
                confirmationPolicy: confirmationPolicy,
                summaryBuilder: { $0 }
            ) { args in
                let result = try await client.invokeTool(
                    name: remoteName,
                    arguments: args,
                    sideEffect: sideEffect,
                    permissionEvaluator: permissionEvaluator
                )
                return result.summary
            }
            try await registry.register(tool)
            registeredNames.append(namespaced)
        }
        return registeredNames
    }
}
