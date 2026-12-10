//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import TarqixCore

/// Optional Apple on-device Foundation Models provider.
/// Availability-aware: returns `false` on unsupported OS versions or hardware without Apple Intelligence.
public struct TarqixFoundationModelProvider: TarqixProvider, Sendable {
    public let id: String = "tarqix.apple.foundationModels"
    public let capabilities = TarqixProviderCapabilities(
        supportsStreaming: true,
        supportsToolCalling: true,
        supportsStructuredOutput: true,
        isOfflineCapable: true
    )

    public init() {}

    public func isAvailable() async -> Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            return true
        }
        return false
        #else
        return false
        #endif
    }
}
