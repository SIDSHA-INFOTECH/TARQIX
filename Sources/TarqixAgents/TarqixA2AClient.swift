// TarqixA2AClient.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Agent Card describing a remote A2A-compatible agent.
public struct TarqixA2AAgentCard: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let endpointURL: URL
    public let capabilities: [String]

    public init(id: String, name: String, endpointURL: URL, capabilities: [String] = []) {
        self.id = id
        self.name = name
        self.endpointURL = endpointURL
        self.capabilities = capabilities
    }
}

/// Lifecycle state of a delegated remote A2A task.
public enum TarqixA2ATaskState: String, Sendable, Codable, Equatable {
    case submitted
    case working
    case completed
    case failed
    case cancelled
}

/// Result returned by a remote A2A agent.
public struct TarqixA2ATaskResult: Sendable, Codable, Equatable {
    public let taskID: String
    public let state: TarqixA2ATaskState
    public let outputText: String
    public let artifacts: [String: String]

    public init(
        taskID: String,
        state: TarqixA2ATaskState,
        outputText: String,
        artifacts: [String: String] = [:]
    ) {
        self.taskID = taskID
        self.state = state
        self.outputText = outputText
        self.artifacts = artifacts
    }
}

/// Replaceable transport for A2A remote agent communication.
public protocol TarqixA2ATransport: Sendable {
    func fetchAgentCard(from url: URL) async throws -> TarqixA2AAgentCard
    func sendTask(to agent: TarqixA2AAgentCard, input: String) async throws -> TarqixA2ATaskResult
}

/// Client for discovering remote A2A agents and delegating bounded tasks under egress & authorization policies.
public actor TarqixA2AClient {
    private let transport: TarqixA2ATransport
    private let routingPolicy: TarqixRoutingPolicy

    public init(
        transport: TarqixA2ATransport,
        routingPolicy: TarqixRoutingPolicy = .localOnly
    ) {
        self.transport = transport
        self.routingPolicy = routingPolicy
    }

    private func ensureRemoteAllowed(operation: String) throws {
        if routingPolicy == .localOnly {
            throw TarqixError.permissionDenied(
                toolName: operation,
                reason: "Remote A2A operation '\(operation)' is blocked under localOnly policy."
            )
        }
    }

    public func discoverAgent(at url: URL) async throws -> TarqixA2AAgentCard {
        try ensureRemoteAllowed(operation: "a2a:discover")
        return try await transport.fetchAgentCard(from: url)
    }

    public func delegateTask(
        to agent: TarqixA2AAgentCard,
        input: String,
        isAuthorized: Bool = false
    ) async throws -> TarqixA2ATaskResult {
        try ensureRemoteAllowed(operation: "a2a:\(agent.id)")
        guard isAuthorized else {
            throw TarqixError.permissionDenied(
                toolName: "a2a:\(agent.id)",
                reason: "Remote A2A delegation is not authorized."
            )
        }
        return try await transport.sendTask(to: agent, input: input)
    }
}
