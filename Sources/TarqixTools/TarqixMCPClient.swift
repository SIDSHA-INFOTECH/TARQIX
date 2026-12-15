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

/// MCP client enforcing TARQIX host permission policies on remote tool invocations.
public actor TarqixMCPClient {
    private let server: TarqixMCPServerDescriptor
    private let transport: TarqixMCPTransport

    public init(server: TarqixMCPServerDescriptor, transport: TarqixMCPTransport) {
        self.server = server
        self.transport = transport
    }

    public func discoverTools() async throws -> [TarqixMCPToolDescriptor] {
        try await transport.listTools(server: server)
    }

    public func invokeTool(
        name: String,
        arguments: [String: String],
        sideEffect: TarqixToolSideEffect = .externalMutation,
        permissionEvaluator: TarqixToolPermissionEvaluator = .allowAll
    ) async throws -> TarqixToolCallResult {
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
