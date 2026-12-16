//
// TarqixModelManagerTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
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

private actor RuntimeProbe: TarqixModelRuntime {
    var active = false
    func load() { active = true }
    func unload() { active = false }
}

@Test func managedResourcesAndRegistry() async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let manager = TarqixModelManager()
    for id in ["a", "b"] {
        await manager.register(.init(id: id, name: id, format: .mlx, revision: "abc",
                                     license: "MIT", estimatedMemoryMB: 10, localURL: file))
    }
    try await manager.save(to: file)
    let restored = try TarqixModelManager(restoring: file)
    let a = RuntimeProbe(), b = RuntimeProbe()
    try await restored.load("a", runtime: a)
    #expect(await a.active)
    try await restored.load("b", runtime: b)
    #expect(await !a.active)
    #expect(await b.active)
    await restored.handleMemoryPressure()
    #expect(await !b.active)
    #expect(await restored.loadedIDs().isEmpty)
}

@Test func localOnlyRefusesAuthorizedDownload() async throws {
    let url = try #require(URL(string: "https://example.invalid/model"))
    await #expect(throws: TarqixError.permissionDenied(toolName: "download", reason: "Asset not authorized")) {
        try await TarqixAssetInstaller.download(from: url, to: FileManager.default.temporaryDirectory,
            sha256: String(repeating: "0", count: 64), bytes: 10, authorized: true)
    }
}

@Test func deviceCapabilityTiersRespondToThermalAndMemory() {
    let lowMem = TarqixDeviceCapabilities(
        physicalMemoryMB: 2048,
        thermalState: .nominal,
        isLowPowerModeEnabled: false,
        supportsFoundationModels: false
    )
    #expect(lowMem.tier == .deterministicOnly)
    #expect(lowMem.recommendedMaxModelMemoryMB == 0)

    let criticalThermal = TarqixDeviceCapabilities(
        physicalMemoryMB: 16384,
        thermalState: .critical,
        isLowPowerModeEnabled: false,
        supportsFoundationModels: true
    )
    #expect(criticalThermal.tier == .deterministicOnly)

    let accelerated = TarqixDeviceCapabilities(
        physicalMemoryMB: 8192,
        thermalState: .nominal,
        isLowPowerModeEnabled: false,
        supportsFoundationModels: true
    )
    #expect(accelerated.tier == .onDeviceAccelerated)
    #expect(accelerated.recommendedMaxModelMemoryMB > 0)
}
