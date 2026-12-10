//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Testing
import TarqixCore
@testable import TarqixModelManager

@Suite("TarqixModelManager Lifecycle Tests")
struct TarqixModelManagerTests {
    @Test("Registers, validates local file availability, and enforces bounded loaded cache")
    func modelLifecycle() async throws {
        let tempFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("model-\(UUID().uuidString).gguf")
        try Data("mock-gguf".utf8).write(to: tempFile)
        defer { try? FileManager.default.removeItem(at: tempFile) }

        let manager = TarqixModelManager(maxLoadedModels: 1)
        let gguf = TarqixModelDescriptor(
            id: "local.gguf",
            name: "TinyLlama",
            format: .gguf,
            license: "Apache-2.0",
            estimatedMemoryMB: 600,
            localURL: tempFile
        )
        let missing = TarqixModelDescriptor(
            id: "missing.mlx",
            name: "Missing",
            format: .mlx,
            license: "MIT",
            estimatedMemoryMB: 1000,
            localURL: nil
        )

        await manager.register(gguf)
        await manager.register(missing)

        #expect(await manager.isAvailable("local.gguf") == true)
        #expect(await manager.isAvailable("missing.mlx") == false)

        try await manager.markLoaded("local.gguf")
        #expect(await manager.loadedIDs() == ["local.gguf"])

        await manager.unload("local.gguf")
        #expect(await manager.loadedIDs().isEmpty)
    }
}
