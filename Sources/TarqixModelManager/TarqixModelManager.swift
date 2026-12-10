//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import TarqixCore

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

    public init(maxLoadedModels: Int = 1) {
        self.maxLoadedModels = max(1, maxLoadedModels)
    }

    public func register(_ descriptor: TarqixModelDescriptor) {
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
        guard let url = model.localURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    public func markLoaded(_ id: String) throws {
        guard isAvailable(id) else {
            throw TarqixError.providerUnavailable(id)
        }
        if loadedModelIDs.count >= maxLoadedModels && !loadedModelIDs.contains(id) {
            loadedModelIDs.removeAll()
        }
        loadedModelIDs.insert(id)
    }

    public func unload(_ id: String) {
        loadedModelIDs.remove(id)
    }

    public func loadedIDs() -> Set<String> {
        loadedModelIDs
    }
}
