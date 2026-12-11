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

/// Host order breaks ties. Remote availability checks can access credentials,
/// so policy filtering must happen before any asynchronous provider call.
public struct TarqixProviderRouter: Sendable {
    private let providers: [any TarqixGenerationProvider]

    public init(providers: [any TarqixGenerationProvider]) {
        self.providers = providers
    }

    public func generate(prompt: String, localOnly: Bool = true) async throws -> String {
        for offline in localOnly ? [true] : [true, false] {
            for provider in providers where provider.capabilities.isOfflineCapable == offline {
                try Task.checkCancellation()
                guard await provider.isAvailable() else { continue }
                try Task.checkCancellation()
                return try await provider.generate(prompt: prompt)
            }
        }
        throw TarqixError.providerUnavailable("generation")
    }
}

/// Implemented by the native runtime that owns the model resources.
public protocol TarqixModelRuntime: Sendable {
    func load() async throws
    func unload() async
}
