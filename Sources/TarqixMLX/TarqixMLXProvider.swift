//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MLXLLM
import MLXLMCommon
import TarqixCore

/// Optional MLX Swift local inference provider for Apple Silicon.
public actor TarqixMLXProvider: TarqixProvider {
    public nonisolated let id: String = "tarqix.local.mlx"
    public nonisolated let capabilities = TarqixProviderCapabilities(
        supportsStreaming: true,
        supportsToolCalling: false,
        supportsStructuredOutput: false,
        isOfflineCapable: true
    )

    public let modelID: String

    public init(modelID: String = "mlx-community/Qwen2.5-0.5B-Instruct-4bit") {
        self.modelID = modelID
    }

    public func isAvailable() async -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }
}
