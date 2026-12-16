//
// TarqixModelManager.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import CryptoKit
import TarqixCore

/// Hardware capability tiers for mobile and desktop offline intelligence.
public enum TarqixDeviceCapabilityTier: String, Sendable, Codable, Equatable {
    case deterministicOnly
    case onDeviceStandard
    case onDeviceAccelerated
}

/// Snapshot of device memory, thermal, and power state for hardware-aware model routing.
public struct TarqixDeviceCapabilities: Sendable, Equatable {
    public let physicalMemoryMB: Int
    public let thermalState: ProcessInfo.ThermalState
    public let isLowPowerModeEnabled: Bool
    public let supportsFoundationModels: Bool
    public let tier: TarqixDeviceCapabilityTier

    public init(
        physicalMemoryMB: Int,
        thermalState: ProcessInfo.ThermalState,
        isLowPowerModeEnabled: Bool,
        supportsFoundationModels: Bool
    ) {
        self.physicalMemoryMB = max(0, physicalMemoryMB)
        self.thermalState = thermalState
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.supportsFoundationModels = supportsFoundationModels
        if thermalState == .critical || physicalMemoryMB < 3072 {
            self.tier = .deterministicOnly
        } else if supportsFoundationModels || physicalMemoryMB >= 8192 {
            self.tier = .onDeviceAccelerated
        } else {
            self.tier = .onDeviceStandard
        }
    }

    public var recommendedMaxModelMemoryMB: Int {
        switch (tier, thermalState, isLowPowerModeEnabled) {
        case (.deterministicOnly, _, _): return 0
        case (_, .serious, _), (_, _, true): return min(1024, physicalMemoryMB / 6)
        case (.onDeviceAccelerated, _, false): return min(4096, physicalMemoryMB / 3)
        case (.onDeviceStandard, _, false): return min(2048, physicalMemoryMB / 4)
        }
    }

    public static func current(supportsFoundationModels: Bool = false) -> TarqixDeviceCapabilities {
        let info = ProcessInfo.processInfo
        let memMB = Int(info.physicalMemory / (1024 * 1024))
        return TarqixDeviceCapabilities(
            physicalMemoryMB: memMB,
            thermalState: info.thermalState,
            isLowPowerModeEnabled: info.isLowPowerModeEnabled,
            supportsFoundationModels: supportsFoundationModels
        )
    }
}

/// Supported local model formats.
public enum TarqixModelFormat: String, Sendable, Codable, Equatable {
    case mlx
    case gguf
    case coreML
    case appleSystem
}

/// Metadata describing a local or downloadable model asset.
public struct TarqixModelDescriptor: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let format: TarqixModelFormat
    public let revision: String
    public let license: String
    public let estimatedMemoryMB: Int
    public let localURL: URL?

    public init(
        id: String,
        name: String,
        format: TarqixModelFormat,
        revision: String = "main",
        license: String,
        estimatedMemoryMB: Int,
        localURL: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.format = format
        self.revision = revision
        self.license = license
        self.estimatedMemoryMB = max(1, estimatedMemoryMB)
        self.localURL = localURL
    }
}

/// Unified model lifecycle manager with memory-aware scheduling and path validation.
public actor TarqixModelManager {
    private var registry: [String: TarqixModelDescriptor] = [:]
    private var loadedModelIDs: Set<String> = []
    public let maxLoadedModels: Int
    private var runtimes: [String: any TarqixModelRuntime] = [:]
    private var transitioning = false
    private var pressureEpoch = UUID()

    public init(restoring file: URL, maxLoadedModels: Int = 1) throws {
        self.maxLoadedModels = max(1, maxLoadedModels)
        guard file.isFileURL else { throw TarqixError.invalidInput("Registry must be local") }
        for item in try JSONDecoder().decode([TarqixModelDescriptor].self, from: Data(contentsOf: file)) {
            registry[item.id] = item
        }
    }

    public func save(to file: URL) throws {
        guard file.isFileURL else { throw TarqixError.invalidInput("Registry must be local") }
        try JSONEncoder().encode(allModels()).write(to: file, options: [.atomic, .completeFileProtection])
    }

    public init(maxLoadedModels: Int = 1) {
        self.maxLoadedModels = max(1, maxLoadedModels)
    }

    public func register(_ descriptor: TarqixModelDescriptor) {
        guard !transitioning, runtimes[descriptor.id] == nil else { return }
        registry[descriptor.id] = descriptor
    }

    public func descriptor(for id: String) -> TarqixModelDescriptor? {
        registry[id]
    }

    public func allModels() -> [TarqixModelDescriptor] {
        registry.values.sorted { $0.id < $1.id }
    }

    public func isAvailable(_ id: String) -> Bool {
        guard let model = registry[id] else { return false }
        if model.format == .appleSystem { return true }
        guard let url = model.localURL, url.isFileURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Compatibility bookkeeping for externally owned models. Use load(_:runtime:) for managed resources.
    public func markLoaded(_ id: String) throws {
        guard !transitioning, runtimes.isEmpty, isAvailable(id) else {
            throw TarqixError.providerUnavailable(id)
        }
        if loadedModelIDs.count >= maxLoadedModels && !loadedModelIDs.contains(id) {
            loadedModelIDs.removeAll()
        }
        loadedModelIDs.insert(id)
    }

    public func load(_ id: String, runtime: any TarqixModelRuntime) async throws {
        guard !transitioning, isAvailable(id), registry[id]?.format != .gguf else {
            throw TarqixError.providerUnavailable(id)
        }
        if runtimes[id] != nil { return }
        transitioning = true
        defer { transitioning = false }
        let epoch = pressureEpoch
        while loadedModelIDs.count >= maxLoadedModels, let victim = loadedModelIDs.sorted().first {
            await release(victim)
        }
        do {
            try Task.checkCancellation()
            guard epoch == pressureEpoch else { throw CancellationError() }
            try await runtime.load()
            try Task.checkCancellation()
            guard epoch == pressureEpoch else { throw CancellationError() }
            runtimes[id] = runtime
            loadedModelIDs.insert(id)
        } catch {
            await runtime.unload()
            throw error
        }
    }

    private func release(_ id: String) async {
        loadedModelIDs.remove(id)
        await runtimes.removeValue(forKey: id)?.unload()
    }

    public func unload(_ id: String) async {
        pressureEpoch = UUID()
        await release(id)
    }

    public func handleMemoryPressure() async {
        pressureEpoch = UUID()
        for id in loadedModelIDs { await release(id) }
    }

    public func loadedIDs() -> Set<String> {
        loadedModelIDs
    }
}

/// Installs one explicitly authorized file. The host supplies a trusted digest
/// and byte count from its model manifest. Existing files are never replaced.
public enum TarqixAssetInstaller {
    public static func download(from source: URL, to destination: URL, sha256: String, bytes: Int,
                                localOnly: Bool = true, authorized: Bool = false,
                                progress: @Sendable (Int, Int) -> Void = { _, _ in }) async throws {
        guard !localOnly, authorized, source.scheme == "https", source.host != nil,
              source.user == nil, source.password == nil, destination.isFileURL, bytes > 0,
              sha256.count == 64, sha256.allSatisfy(\.isHexDigit) else {
            throw TarqixError.permissionDenied(toolName: "download", reason: "Asset not authorized")
        }
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(from: source)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw TarqixError.providerUnavailable("Asset server")
        }
        let temp = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        try Data().write(to: temp, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: temp) }
        let file = try FileHandle(forWritingTo: temp)
        defer { try? file.close() }
        var hash = SHA256()
        var block = Data()
        var count = 0
        for try await byte in stream {
            guard count < bytes else { throw TarqixError.invalidInput("Oversized asset") }
            block.append(byte)
            count += 1
            if block.count == 65536 || count == bytes {
                try Task.checkCancellation()
                try file.write(contentsOf: block)
                hash.update(data: block)
                block.removeAll(keepingCapacity: true)
                progress(count, bytes)
            }
        }
        guard count == bytes, hash.finalize().map({ String(format: "%02x", $0) }).joined() == sha256.lowercased() else {
            throw TarqixError.invalidInput("Asset integrity check failed")
        }
        try file.close()
        try Task.checkCancellation()
        try FileManager.default.moveItem(at: temp, to: destination)
    }
}
