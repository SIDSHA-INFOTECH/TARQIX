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
/// Note: Compiled Swift plugins run as trusted executable host code and are not a sandbox.
public struct TarqixPluginManifest: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let version: String
    public let namespace: String
    public let minimumSDKVersion: String?
    public let dependencies: [String]
    public let capabilities: [String]

    public init(
        id: String,
        name: String,
        version: String,
        namespace: String,
        minimumSDKVersion: String? = nil,
        dependencies: [String] = [],
        capabilities: [String] = []
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.namespace = namespace
        self.minimumSDKVersion = minimumSDKVersion
        self.dependencies = dependencies
        self.capabilities = capabilities
    }
}

/// Restricted registration context passed to plugins so they cannot mutate arbitrary `TarqixAgent` internals.
public actor TarqixPluginRegistrationContext {
    public let manifest: TarqixPluginManifest
    private let registry: TarqixToolRegistry
    private let hooks: TarqixHookRegistry
    private var registeredTools: [String] = []
    private var registeredHooks: [(id: String, event: TarqixLifecycleHookEvent)] = []
    private var isClosed: Bool = false

    init(manifest: TarqixPluginManifest, registry: TarqixToolRegistry, hooks: TarqixHookRegistry) {
        self.manifest = manifest
        self.registry = registry
        self.hooks = hooks
    }

    func close() {
        isClosed = true
    }

    /// Registers a namespaced tool (`"<namespace>.<tool>"`) on behalf of the plugin.
    public func registerTool<Input: Codable & Sendable, Output: Codable & Sendable>(
        _ tool: TarqixTool<Input, Output>
    ) async throws {
        guard !isClosed else {
            throw TarqixError.permissionDenied(
                toolName: tool.name,
                reason: "Plugin registration context for '\(manifest.id)' is closed."
            )
        }
        let prefix = "\(manifest.namespace)."
        guard tool.name.hasPrefix(prefix) else {
            throw TarqixError.permissionDenied(
                toolName: tool.name,
                reason: "Plugin tool '\(tool.name)' must be scoped under namespace '\(prefix)'."
            )
        }
        try await registry.register(tool)
        registeredTools.append(tool.name)
    }

    /// Registers a namespaced runtime hook on behalf of the plugin.
    public func registerHook(_ hook: TarqixRuntimeHook) async throws {
        guard !isClosed else {
            throw TarqixError.permissionDenied(
                toolName: hook.id,
                reason: "Plugin registration context for '\(manifest.id)' is closed."
            )
        }
        let prefix = "\(manifest.namespace)."
        guard hook.id.hasPrefix(prefix) else {
            throw TarqixError.permissionDenied(
                toolName: hook.id,
                reason: "Plugin hook '\(hook.id)' must be scoped under namespace '\(prefix)'."
            )
        }
        await hooks.register(hook)
        registeredHooks.append((hook.id, hook.event))
    }

    func snapshot() -> (tools: [String], hooks: [(id: String, event: TarqixLifecycleHookEvent)]) {
        (registeredTools, registeredHooks)
    }

    func rollback() async {
        for toolName in registeredTools.reversed() {
            await registry.unregister(name: toolName)
        }
        for hook in registeredHooks.reversed() {
            _ = await hooks.unregister(id: hook.id, event: hook.event)
        }
        registeredTools.removeAll()
        registeredHooks.removeAll()
    }
}

/// Protocol implemented by SPM-compiled TARQIX capability plugins.
public protocol TarqixPlugin: Sendable {
    var manifest: TarqixPluginManifest { get }
    func register(into context: TarqixPluginRegistrationContext) async throws
}

/// Host-controlled registry managing approved plugins, transactional installation, rollback, and namespace isolation.
public actor TarqixPluginRegistry {
    private struct InstalledRecord {
        let manifest: TarqixPluginManifest
        let tools: [String]
        let hooks: [(id: String, event: TarqixLifecycleHookEvent)]
        var enabled: Bool
    }

    public static let sdkVersion = "0.11.0"

    private var approvedIDs: Set<String>
    private var registeredPlugins: [String: InstalledRecord] = [:]
    private var usedNamespaces: Set<String> = []
    private var inFlightIDs: Set<String> = []
    private var inFlightNamespaces: Set<String> = []

    public init(approvedPluginIDs: Set<String> = []) {
        self.approvedIDs = approvedPluginIDs
    }

    public func approve(pluginID: String) {
        approvedIDs.insert(pluginID)
    }

    public func revokeApproval(pluginID: String, in agent: TarqixAgent? = nil) async {
        approvedIDs.remove(pluginID)
        if let agent {
            _ = await disable(pluginID: pluginID, in: agent)
        }
    }

    public func install(_ plugin: TarqixPlugin, into agent: TarqixAgent) async throws {
        let manifest = plugin.manifest
        guard !manifest.id.isEmpty, !manifest.namespace.isEmpty else {
            throw TarqixError.invalidInput("Plugin manifest id and namespace must not be empty.")
        }
        guard approvedIDs.contains(manifest.id) else {
            throw TarqixError.permissionDenied(
                toolName: manifest.id,
                reason: "Plugin '\(manifest.id)' is not approved by host."
            )
        }
        if let minSDK = manifest.minimumSDKVersion,
           minSDK.compare(Self.sdkVersion, options: .numeric) == .orderedDescending {
            throw TarqixError.invalidInput(
                "Plugin '\(manifest.id)' requires SDK >= \(minSDK), current is \(Self.sdkVersion)."
            )
        }
        for dep in manifest.dependencies where registeredPlugins[dep] == nil {
            throw TarqixError.invalidInput("Plugin '\(manifest.id)' is missing required dependency '\(dep)'.")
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

        let context = TarqixPluginRegistrationContext(
            manifest: manifest,
            registry: agent.toolRegistry,
            hooks: agent.hooks
        )
        do {
            try await plugin.register(into: context)
            await context.close()
            let snap = await context.snapshot()
            registeredPlugins[manifest.id] = InstalledRecord(
                manifest: manifest,
                tools: snap.tools,
                hooks: snap.hooks,
                enabled: true
            )
            usedNamespaces.insert(manifest.namespace)
        } catch {
            await context.close()
            await context.rollback()
            throw error
        }
    }

    /// Unregisters a plugin's tools and hooks and releases its namespace, rejecting if another installed plugin depends on it.
    @discardableResult
    public func uninstall(pluginID: String, from agent: TarqixAgent) async throws -> Bool {
        for (otherID, otherRecord) in registeredPlugins where otherID != pluginID {
            if otherRecord.manifest.dependencies.contains(pluginID) {
                throw TarqixError.invalidInput(
                    "Cannot uninstall plugin '\(pluginID)' while '\(otherID)' depends on it."
                )
            }
        }
        guard let record = registeredPlugins.removeValue(forKey: pluginID) else {
            return false
        }
        for toolName in record.tools {
            await agent.toolRegistry.unregister(name: toolName)
        }
        for hook in record.hooks {
            _ = await agent.hooks.unregister(id: hook.id, event: hook.event)
        }
        usedNamespaces.remove(record.manifest.namespace)
        return true
    }

    /// Disables an installed plugin by unregistering its capabilities while keeping its manifest record.
    @discardableResult
    public func disable(pluginID: String, in agent: TarqixAgent) async -> Bool {
        guard var record = registeredPlugins[pluginID], record.enabled else {
            return false
        }
        for toolName in record.tools {
            await agent.toolRegistry.unregister(name: toolName)
        }
        for hook in record.hooks {
            _ = await agent.hooks.unregister(id: hook.id, event: hook.event)
        }
        record.enabled = false
        registeredPlugins[pluginID] = record
        return true
    }

    public func isEnabled(pluginID: String) -> Bool {
        registeredPlugins[pluginID]?.enabled ?? false
    }

    public func installedPlugins() -> [TarqixPluginManifest] {
        registeredPlugins.values.map(\.manifest).sorted { $0.id < $1.id }
    }
}
