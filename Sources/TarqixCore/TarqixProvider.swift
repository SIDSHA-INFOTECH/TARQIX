//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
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
