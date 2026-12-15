// TarqixPlugin.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Metadata manifest for a host-installed, SPM-compiled TARQIX plugin.
public struct TarqixPluginManifest: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let version: String
    public let namespace: String
    public let capabilities: [String]

    public init(
        id: String,
        name: String,
        version: String,
        namespace: String,
        capabilities: [String] = []
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.namespace = namespace
        self.capabilities = capabilities
    }
}

/// Protocol implemented by SPM-compiled TARQIX capability plugins.
public protocol TarqixPlugin: Sendable {
    var manifest: TarqixPluginManifest { get }
    func register(into agent: TarqixAgent) async throws
}

/// Host-controlled registry managing approved plugins and namespace isolation.
public actor TarqixPluginRegistry {
    private var approvedIDs: Set<String>
    private var registeredPlugins: [String: TarqixPluginManifest] = [:]
    private var usedNamespaces: Set<String> = []
    private var inFlightIDs: Set<String> = []
    private var inFlightNamespaces: Set<String> = []

    public init(approvedPluginIDs: Set<String> = []) {
        self.approvedIDs = approvedPluginIDs
    }

    public func approve(pluginID: String) {
        approvedIDs.insert(pluginID)
    }

    public func install(_ plugin: TarqixPlugin, into agent: TarqixAgent) async throws {
        let manifest = plugin.manifest
        guard approvedIDs.contains(manifest.id) else {
            throw TarqixError.permissionDenied(
                toolName: manifest.id,
                reason: "Plugin '\(manifest.id)' is not approved by host."
            )
        }
        guard registeredPlugins[manifest.id] == nil, !inFlightIDs.contains(manifest.id) else {
            throw TarqixError.duplicateToolRegistration(manifest.id)
        }
        guard !usedNamespaces.contains(manifest.namespace), !inFlightNamespaces.contains(manifest.namespace) else {
            throw TarqixError.duplicateToolRegistration("namespace:\(manifest.namespace)")
        }

        inFlightIDs.insert(manifest.id)
        inFlightNamespaces.insert(manifest.namespace)
        defer {
            inFlightIDs.remove(manifest.id)
            inFlightNamespaces.remove(manifest.namespace)
        }

        try await plugin.register(into: agent)
        registeredPlugins[manifest.id] = manifest
        usedNamespaces.insert(manifest.namespace)
    }

    public func installedPlugins() -> [TarqixPluginManifest] {
        registeredPlugins.values.sorted { $0.id < $1.id }
    }
}
