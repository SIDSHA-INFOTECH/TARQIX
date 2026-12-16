//
// TarqixModels.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation

/// Explicit lifecycle states for an agentic execution.
public enum TarqixExecutionState: String, Sendable, Codable, Equatable {
    case idle
    case validating
    case resolvingContext
    case planning
    case awaitingConfirmation
    case executing
    case verifying
    case partiallyCompleted
    case responseFailed
    case completed
    case failed
    case cancelled
}

/// Determines how TarqixKit selects an intelligence provider.
public enum TarqixRoutingPolicy: Sendable, Equatable {
    case localOnly
    case localFirst
    case onDeviceFirst
    case cloudFirst
    case specificProvider(String)
}

/// Trusted host-side identity and authorization context (never derived from untrusted request metadata).
public struct TarqixHostAuthorizationContext: Sendable, Codable, Equatable {
    public let userID: String?
    public let tenantID: String?
    public let allowedRAGNamespaces: Set<String>?
    public let allowsCloudEgress: Bool

    public init(
        userID: String? = nil,
        tenantID: String? = nil,
        allowedRAGNamespaces: Set<String>? = nil,
        allowsCloudEgress: Bool = false
    ) {
        self.userID = userID
        self.tenantID = tenantID
        self.allowedRAGNamespaces = allowedRAGNamespaces
        self.allowsCloudEgress = allowsCloudEgress
    }

    public static let offlineDefault = TarqixHostAuthorizationContext(allowsCloudEgress: false)
}

/// Enterprise security posture profiles for TARQIX deployments.
public enum TarqixSecurityProfile: String, Sendable, Codable, Equatable {
    case development
    case offlineFirst
    case enterprise
    case restricted
    case custom

    public var allowsCloudEgress: Bool {
        switch self {
        case .offlineFirst, .restricted: return false
        case .development, .enterprise, .custom: return true
        }
    }

    public var defaultsToDenyByDefault: Bool {
        switch self {
        case .enterprise, .restricted, .offlineFirst: return true
        case .development, .custom: return false
        }
    }
}

/// Configuration for a `TarqixAgent` instance.
public struct TarqixConfiguration: Sendable, Equatable {
    public let routingPolicy: TarqixRoutingPolicy
    public let securityProfile: TarqixSecurityProfile
    public let maxExecutionSteps: Int
    public let maxToolCalls: Int
    public let defaultTimeoutSeconds: Double

    public init(
        routingPolicy: TarqixRoutingPolicy = .localOnly,
        securityProfile: TarqixSecurityProfile = .offlineFirst,
        maxExecutionSteps: Int = 8,
        maxToolCalls: Int = 8,
        defaultTimeoutSeconds: Double = 30.0
    ) {
        self.routingPolicy = routingPolicy
        self.securityProfile = securityProfile
        self.maxExecutionSteps = max(1, maxExecutionSteps)
        self.maxToolCalls = max(1, maxToolCalls)
        self.defaultTimeoutSeconds = max(1.0, defaultTimeoutSeconds)
    }

    /// Default offline-first configuration requiring no network, API keys, or cloud providers.
    public static let offlineFirst = TarqixConfiguration(routingPolicy: .localOnly, securityProfile: .offlineFirst)
}

/// Structured representation of a recognized user intent.
public struct TarqixIntent: Sendable, Codable, Equatable {
    public let name: String
    public let confidence: Double
    public let entities: [String: String]
    public let rawInput: String
    public let normalizedInput: String

    public init(
        name: String,
        confidence: Double,
        entities: [String: String] = [:],
        rawInput: String,
        normalizedInput: String
    ) {
        self.name = name
        self.confidence = confidence
        self.entities = entities
        self.rawInput = rawInput
        self.normalizedInput = normalizedInput
    }
}

/// A request submitted to `TarqixAgent`.
public struct TarqixRequest: Sendable, Equatable {
    public let id: UUID
    public let input: String
    public let sessionID: String?
    public let metadata: [String: String]

    public init(
        id: UUID = UUID(),
        input: String,
        sessionID: String? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.input = input
        self.sessionID = sessionID
        self.metadata = metadata
    }
}

/// Verified result of a single tool invocation.
public struct TarqixToolCallResult: Sendable, Codable, Equatable {
    public let toolName: String
    public let success: Bool
    public let outputJSON: String
    public let summary: String
    public let durationMilliseconds: Double

    public init(
        toolName: String,
        success: Bool,
        outputJSON: String,
        summary: String,
        durationMilliseconds: Double
    ) {
        self.toolName = toolName
        self.success = success
        self.outputJSON = outputJSON
        self.summary = summary
        self.durationMilliseconds = durationMilliseconds
    }
}

/// Final response returned by `TarqixAgent.execute`.
public struct TarqixResponse: Sendable, Equatable {
    public let requestID: UUID
    public let text: String
    public let intent: TarqixIntent?
    public let toolResults: [TarqixToolCallResult]
    public let providerID: String
    public let state: TarqixExecutionState
    public let durationMilliseconds: Double

    public init(
        requestID: UUID,
        text: String,
        intent: TarqixIntent? = nil,
        toolResults: [TarqixToolCallResult] = [],
        providerID: String,
        state: TarqixExecutionState,
        durationMilliseconds: Double
    ) {
        self.requestID = requestID
        self.text = text
        self.intent = intent
        self.toolResults = toolResults
        self.providerID = providerID
        self.state = state
        self.durationMilliseconds = durationMilliseconds
    }
}

/// Streaming events emitted during `TarqixAgent.stream`.
public enum TarqixExecutionEvent: Sendable, Equatable {
    case stateChanged(TarqixExecutionState)
    case intentRecognized(TarqixIntent)
    case toolStarted(String)
    case toolCompleted(TarqixToolCallResult)
    case textDelta(String)
    case completed(TarqixResponse)
    case failed(TarqixError)
}
