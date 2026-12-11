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
public struct TarqixFoundationModelProvider: TarqixGenerationProvider, Sendable {
    public let id: String = "tarqix.apple.foundationModels"
    public let capabilities = TarqixProviderCapabilities(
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

    public func generate(prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), await isAvailable() {
            try Task.checkCancellation()
            return try await LanguageModelSession().respond(to: prompt).content
        }
        #endif
        throw TarqixError.providerUnavailable(id)
    }
}
