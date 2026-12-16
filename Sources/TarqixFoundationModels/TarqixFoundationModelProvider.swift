//
// TarqixFoundationModelProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Optional Apple on-device Foundation Models provider.
/// Availability-aware: returns `false` on unsupported OS versions or hardware without Apple Intelligence.
public struct TarqixFoundationModelProvider: TarqixStructuredGenerationProvider, Sendable {
    public let id: String = "tarqix.apple.foundationModels"
    public let capabilities = TarqixProviderCapabilities(
        supportsStructuredOutput: true,
        isOfflineCapable: true
    )

    public init() {}

    public func isAvailable() async -> Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        return false
        #else
        return false
        #endif
    }

    public func generate(request: TarqixGenerationRequest) async throws -> TarqixGenerationResponse {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), await isAvailable() {
            try Task.checkCancellation()
            let prompt = request.messages.map(\.content).joined(separator: "\n")
            let session: LanguageModelSession
            if let instructions = request.systemInstructions, !instructions.isEmpty {
                session = LanguageModelSession(instructions: instructions)
            } else {
                session = LanguageModelSession()
            }
            let text = try await session.respond(to: prompt).content
            return TarqixGenerationResponse(text: text, providerID: id)
        }
        #endif
        throw TarqixError.providerUnavailable(id)
    }
}
