//
// TarqixProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation

/// Capabilities advertised by an intelligence provider.
public struct TarqixProviderCapabilities: Sendable, Equatable {
    public let supportsStreaming: Bool
    public let supportsToolCalling: Bool
    public let supportsStructuredOutput: Bool
    public let isOfflineCapable: Bool

    public init(
        supportsStreaming: Bool = false,
        supportsToolCalling: Bool = false,
        supportsStructuredOutput: Bool = false,
        isOfflineCapable: Bool = false
    ) {
        self.supportsStreaming = supportsStreaming
        self.supportsToolCalling = supportsToolCalling
        self.supportsStructuredOutput = supportsStructuredOutput
        self.isOfflineCapable = isOfflineCapable
    }
}

/// Contract for any intelligence provider (local deterministic, on-device ML, or cloud).
public protocol TarqixProvider: Sendable {
    var id: String { get }
    var capabilities: TarqixProviderCapabilities { get }
    func isAvailable() async -> Bool
}

public protocol TarqixGenerationProvider: TarqixProvider {
    func generate(prompt: String) async throws -> String
}

/// Role of a message in a structured multi-turn provider conversation.
public enum TarqixMessageRole: String, Sendable, Codable, Equatable {
    case system
    case user
    case assistant
    case tool
}

/// Tool call proposed by a model provider.
public struct TarqixToolCall: Sendable, Codable, Equatable {
    public let id: String
    public let toolName: String
    public let arguments: [String: TarqixJSONValue]

    public init(id: String = UUID().uuidString, toolName: String, arguments: [String: TarqixJSONValue] = [:]) {
        self.id = id
        self.toolName = toolName
        self.arguments = arguments
    }
}

/// Structured message in a multi-turn provider request.
public struct TarqixMessage: Sendable, Codable, Equatable {
    public let role: TarqixMessageRole
    public let content: String
    public let toolCallID: String?
    public let toolCalls: [TarqixToolCall]

    public init(
        role: TarqixMessageRole,
        content: String,
        toolCallID: String? = nil,
        toolCalls: [TarqixToolCall] = []
    ) {
        self.role = role
        self.content = content
        self.toolCallID = toolCallID
        self.toolCalls = toolCalls
    }
}

/// Declarative tool schema passed to a model provider.
public struct TarqixToolDeclaration: Sendable, Codable, Equatable {
    public let name: String
    public let description: String
    public let inputSchema: TarqixJSONSchema

    public init(name: String, description: String, inputSchema: TarqixJSONSchema = TarqixJSONSchema()) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

/// Token usage reported by a model provider.
public struct TarqixUsage: Sendable, Codable, Equatable {
    public let inputTokens: Int
    public let outputTokens: Int
    public var totalTokens: Int { inputTokens + outputTokens }

    public init(inputTokens: Int, outputTokens: Int) {
        self.inputTokens = max(0, inputTokens)
        self.outputTokens = max(0, outputTokens)
    }
}

/// Reason a provider finished generation.
public enum TarqixFinishReason: String, Sendable, Codable, Equatable {
    case stop
    case toolCalls
    case length
    case cancelled
    case error
}

/// Structured generation request supporting multi-turn history, system instructions, and tool declarations.
public struct TarqixGenerationRequest: Sendable, Equatable {
    public let messages: [TarqixMessage]
    public let systemInstructions: String?
    public let tools: [TarqixToolDeclaration]
    public let maxTokens: Int?
    public let temperature: Double?

    public init(
        messages: [TarqixMessage],
        systemInstructions: String? = nil,
        tools: [TarqixToolDeclaration] = [],
        maxTokens: Int? = nil,
        temperature: Double? = nil
    ) {
        self.messages = messages
        self.systemInstructions = systemInstructions
        self.tools = tools
        self.maxTokens = maxTokens
        self.temperature = temperature
    }
}

/// Structured generation response returned by a provider.
public struct TarqixGenerationResponse: Sendable, Equatable {
    public let text: String
    public let toolCalls: [TarqixToolCall]
    public let usage: TarqixUsage?
    public let finishReason: TarqixFinishReason
    public let providerID: String

    public init(
        text: String,
        toolCalls: [TarqixToolCall] = [],
        usage: TarqixUsage? = nil,
        finishReason: TarqixFinishReason = .stop,
        providerID: String
    ) {
        self.text = text
        self.toolCalls = toolCalls
        self.usage = usage
        self.finishReason = finishReason
        self.providerID = providerID
    }
}

/// Token-level streaming event emitted by structured providers.
public enum TarqixGenerationEvent: Sendable, Equatable {
    case textDelta(String)
    case toolCall(TarqixToolCall)
    case completed(TarqixGenerationResponse)
}

/// Extended provider contract supporting structured multi-turn requests, tool calls, and streaming.
public protocol TarqixStructuredGenerationProvider: TarqixGenerationProvider {
    func generate(request: TarqixGenerationRequest) async throws -> TarqixGenerationResponse
    func stream(request: TarqixGenerationRequest) -> AsyncThrowingStream<TarqixGenerationEvent, Error>
}

public extension TarqixStructuredGenerationProvider {
    func generate(prompt: String) async throws -> String {
        let response = try await generate(request: TarqixGenerationRequest(messages: [
            TarqixMessage(role: .user, content: prompt)
        ]))
        return response.text
    }

    func stream(request: TarqixGenerationRequest) -> AsyncThrowingStream<TarqixGenerationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let response = try await self.generate(request: request)
                    if !response.text.isEmpty {
                        continuation.yield(.textDelta(response.text))
                    }
                    for call in response.toolCalls {
                        continuation.yield(.toolCall(call))
                    }
                    continuation.yield(.completed(response))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Host order breaks ties. Remote availability checks can access credentials,
/// so policy filtering must happen before any asynchronous provider call.
public struct TarqixProviderRouter: Sendable {
    private let providers: [any TarqixGenerationProvider]

    public init(providers: [any TarqixGenerationProvider]) {
        self.providers = providers
    }

    public func generate(prompt: String, localOnly: Bool = true) async throws -> String {
        try await generate(prompt: prompt, routingPolicy: localOnly ? .localOnly : .localFirst)
    }

    public func generate(prompt: String, routingPolicy: TarqixRoutingPolicy) async throws -> String {
        let response = try await route(
            request: TarqixGenerationRequest(messages: [TarqixMessage(role: .user, content: prompt)]),
            routingPolicy: routingPolicy
        )
        return response.text
    }

    public func route(
        request: TarqixGenerationRequest,
        routingPolicy: TarqixRoutingPolicy
    ) async throws -> TarqixGenerationResponse {
        let candidates = orderedCandidates(for: routingPolicy)
        for provider in candidates {
            try Task.checkCancellation()
            guard await provider.isAvailable() else { continue }
            try Task.checkCancellation()
            if let structured = provider as? any TarqixStructuredGenerationProvider {
                return try await structured.generate(request: request)
            }
            let prompt = request.messages.map(\.content).joined(separator: "\n")
            let text = try await provider.generate(prompt: prompt)
            return TarqixGenerationResponse(text: text, providerID: provider.id)
        }
        throw TarqixError.providerUnavailable("generation")
    }

    private func orderedCandidates(for policy: TarqixRoutingPolicy) -> [any TarqixGenerationProvider] {
        switch policy {
        case .localOnly:
            return providers.filter { $0.capabilities.isOfflineCapable }
        case .localFirst, .onDeviceFirst:
            return providers.filter { $0.capabilities.isOfflineCapable }
                + providers.filter { !$0.capabilities.isOfflineCapable }
        case .cloudFirst:
            return providers.filter { !$0.capabilities.isOfflineCapable }
                + providers.filter { $0.capabilities.isOfflineCapable }
        case .specificProvider(let id):
            return providers.filter { $0.id == id }
        }
    }
}

/// Implemented by the native runtime that owns the model resources.
public protocol TarqixModelRuntime: Sendable {
    func load() async throws
    func unload() async
}
