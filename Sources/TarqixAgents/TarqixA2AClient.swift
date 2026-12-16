// TarqixA2AClient.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore
import TarqixHarness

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
    case inputRequired
    case authRequired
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
    func getTask(agent: TarqixA2AAgentCard, taskID: String) async throws -> TarqixA2ATaskResult
    func cancelTask(agent: TarqixA2AAgentCard, taskID: String) async throws -> TarqixA2ATaskResult
}

public extension TarqixA2ATransport {
    func getTask(agent: TarqixA2AAgentCard, taskID: String) async throws -> TarqixA2ATaskResult {
        throw TarqixError.toolExecutionFailed(
            toolName: "a2a:status:\(agent.id)",
            reason: "getTask is not supported by this A2A transport."
        )
    }

    func cancelTask(agent: TarqixA2AAgentCard, taskID: String) async throws -> TarqixA2ATaskResult {
        throw TarqixError.toolExecutionFailed(
            toolName: "a2a:cancel:\(agent.id)",
            reason: "cancelTask is not supported by this A2A transport."
        )
    }
}

/// Concrete HTTP/JSON-RPC transport for A2A Agent Card discovery and task lifecycle.
public struct TarqixHTTPA2ATransport: TarqixA2ATransport, Sendable {
    private let session: URLSession
    private let authTokenProvider: (@Sendable () async -> String?)?
    private let timeoutSeconds: TimeInterval

    public init(
        session: URLSession = .shared,
        timeoutSeconds: TimeInterval = 30.0,
        authTokenProvider: (@Sendable () async -> String?)? = nil
    ) {
        self.session = session
        self.timeoutSeconds = timeoutSeconds
        self.authTokenProvider = authTokenProvider
    }

    public func fetchAgentCard(from url: URL) async throws -> TarqixA2AAgentCard {
        var req = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = await authTokenProvider?(), !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw TarqixError.toolExecutionFailed(toolName: "a2a:discover", reason: "HTTP \(http.statusCode)")
        }
        return try JSONDecoder().decode(TarqixA2AAgentCard.self, from: data)
    }

    public func sendTask(to agent: TarqixA2AAgentCard, input: String) async throws -> TarqixA2ATaskResult {
        try await postRPC(to: agent.endpointURL, method: "tasks/send", params: [
            "id": .string(UUID().uuidString),
            "message": .object(["role": .string("user"), "parts": .array([.object(["text": .string(input)])])])
        ])
    }

    public func getTask(agent: TarqixA2AAgentCard, taskID: String) async throws -> TarqixA2ATaskResult {
        try await postRPC(to: agent.endpointURL, method: "tasks/get", params: ["id": .string(taskID)])
    }

    public func cancelTask(agent: TarqixA2AAgentCard, taskID: String) async throws -> TarqixA2ATaskResult {
        try await postRPC(to: agent.endpointURL, method: "tasks/cancel", params: ["id": .string(taskID)])
    }

    private func postRPC(
        to url: URL,
        method: String,
        params: [String: TarqixJSONValue]
    ) async throws -> TarqixA2ATaskResult {
        let reqID = UUID().uuidString
        var req = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = await authTokenProvider?(), !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let payload: [String: TarqixJSONValue] = [
            "jsonrpc": .string("2.0"),
            "id": .string(reqID),
            "method": .string(method),
            "params": .object(params)
        ]
        req.httpBody = try JSONEncoder().encode(payload)
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw TarqixError.toolExecutionFailed(toolName: method, reason: "HTTP \(http.statusCode)")
        }
        let decoded = try JSONDecoder().decode([String: TarqixJSONValue].self, from: data)
        guard case .string("2.0") = decoded["jsonrpc"],
              case .string(let respID) = decoded["id"],
              respID == reqID,
              case .object(let result) = decoded["result"] else {
            throw TarqixError.toolExecutionFailed(toolName: method, reason: "Invalid JSON-RPC 2.0 A2A response.")
        }
        let taskID: String
        if case .string(let tid) = result["taskID"] { taskID = tid }
        else if case .string(let tid) = result["id"] { taskID = tid }
        else { taskID = reqID }
        guard case .string(let stateRaw) = result["state"],
              let state = TarqixA2ATaskState(rawValue: stateRaw) else {
            throw TarqixError.toolExecutionFailed(
                toolName: method,
                reason: "Missing or unknown A2A task state in remote response."
            )
        }
        let outputText: String
        if case .string(let t) = result["outputText"] { outputText = t } else { outputText = "" }
        return TarqixA2ATaskResult(taskID: taskID, state: state, outputText: outputText)
    }
}

/// Client for discovering remote A2A agents and delegating bounded tasks under egress, trust, and hook policies.
public actor TarqixA2AClient {
    private let transport: TarqixA2ATransport
    private let routingPolicy: TarqixRoutingPolicy
    private var trustedAgentIDs: Set<String>
    private let maxDelegationDepth: Int
    private let hookRegistry: TarqixHookRegistry?

    public init(
        transport: TarqixA2ATransport,
        routingPolicy: TarqixRoutingPolicy = .localOnly,
        trustedAgentIDs: Set<String> = [],
        maxDelegationDepth: Int = 3,
        hookRegistry: TarqixHookRegistry? = nil
    ) {
        self.transport = transport
        self.routingPolicy = routingPolicy
        self.trustedAgentIDs = trustedAgentIDs
        self.maxDelegationDepth = max(1, maxDelegationDepth)
        self.hookRegistry = hookRegistry
    }

    public func trust(agentID: String) {
        trustedAgentIDs.insert(agentID)
    }

    public func revokeTrust(agentID: String) {
        trustedAgentIDs.remove(agentID)
    }

    private func ensureRemoteAllowed(operation: String, url: URL? = nil) throws {
        if routingPolicy == .localOnly {
            throw TarqixError.permissionDenied(
                toolName: operation,
                reason: "Remote A2A operation '\(operation)' is blocked under localOnly policy."
            )
        }
        if let url {
            let scheme = url.scheme?.lowercased()
            let host = url.host?.lowercased() ?? ""
            let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1"
            if scheme != "https" && !(scheme == "http" && isLoopback) {
                throw TarqixError.permissionDenied(
                    toolName: operation,
                    reason: "A2A endpoint must use HTTPS (or HTTP on loopback only)."
                )
            }
        }
    }

    public func discoverAgent(at url: URL) async throws -> TarqixA2AAgentCard {
        try ensureRemoteAllowed(operation: "a2a:discover", url: url)
        return try await transport.fetchAgentCard(from: url)
    }

    public func delegateTask(
        to agent: TarqixA2AAgentCard,
        input: String,
        depth: Int = 0,
        isAuthorized: Bool = false
    ) async throws -> TarqixA2ATaskResult {
        try ensureRemoteAllowed(operation: "a2a:\(agent.id)", url: agent.endpointURL)
        guard depth < maxDelegationDepth else {
            throw TarqixError.invalidInput("A2A delegation depth (\(depth)) exceeded maxDelegationDepth (\(maxDelegationDepth)).")
        }
        let authorizedByTrust = isAuthorized || trustedAgentIDs.contains(agent.id)
        guard authorizedByTrust else {
            throw TarqixError.permissionDenied(
                toolName: "a2a:\(agent.id)",
                reason: "Remote A2A delegation is not authorized."
            )
        }
        if let hookRegistry,
           case .block(let reason) = await hookRegistry.evaluate(
               event: .beforeRemoteDelegation,
               context: ["agentID": agent.id]
           ) {
            throw TarqixError.permissionDenied(toolName: "a2a:\(agent.id)", reason: reason)
        }
        let result = try await transport.sendTask(to: agent, input: input)
        if let hookRegistry {
            _ = await hookRegistry.evaluate(
                event: .afterRemoteDelegation,
                context: ["agentID": agent.id, "taskID": result.taskID, "state": result.state.rawValue]
            )
        }
        return result
    }

    public func taskStatus(
        agent: TarqixA2AAgentCard,
        taskID: String,
        isAuthorized: Bool = false
    ) async throws -> TarqixA2ATaskResult {
        try ensureRemoteAllowed(operation: "a2a:status:\(agent.id)", url: agent.endpointURL)
        guard isAuthorized || trustedAgentIDs.contains(agent.id) else {
            throw TarqixError.permissionDenied(
                toolName: "a2a:status:\(agent.id)",
                reason: "Remote A2A status query is not authorized."
            )
        }
        return try await transport.getTask(agent: agent, taskID: taskID)
    }

    public func cancelTask(
        agent: TarqixA2AAgentCard,
        taskID: String,
        isAuthorized: Bool = false
    ) async throws -> TarqixA2ATaskResult {
        try ensureRemoteAllowed(operation: "a2a:cancel:\(agent.id)", url: agent.endpointURL)
        guard isAuthorized || trustedAgentIDs.contains(agent.id) else {
            throw TarqixError.permissionDenied(
                toolName: "a2a:cancel:\(agent.id)",
                reason: "Remote A2A task cancellation is not authorized."
            )
        }
        let result = try await transport.cancelTask(agent: agent, taskID: taskID)
        guard result.state == .cancelled else {
            throw TarqixError.toolExecutionFailed(
                toolName: "a2a:cancel:\(agent.id)",
                reason: "Remote agent returned state '\(result.state.rawValue)' instead of 'cancelled'."
            )
        }
        return result
    }
}
