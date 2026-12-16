//
// TarqixAuditLog.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import os

/// Category for a privacy-preserving TARQIX observability / audit event.
public enum TarqixAuditCategory: String, Sendable, Codable, Equatable {
    case request
    case routing
    case hook
    case authorization
    case approval
    case tool
    case mcp
    case a2a
    case retrieval
    case model
    case error
}

/// Structured, redacted audit record with correlation identifiers.
public struct TarqixAuditEvent: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let timestamp: Date
    public let requestID: UUID
    public let sessionID: String?
    public let planID: UUID?
    public let toolCallID: String?
    public let category: TarqixAuditCategory
    public let action: String
    public let outcome: String
    public let durationMilliseconds: Double?
    public let metadata: [String: String]

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        requestID: UUID,
        sessionID: String? = nil,
        planID: UUID? = nil,
        toolCallID: String? = nil,
        category: TarqixAuditCategory,
        action: String,
        outcome: String,
        durationMilliseconds: Double? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.requestID = requestID
        self.sessionID = sessionID
        self.planID = planID
        self.toolCallID = toolCallID
        self.category = category
        self.action = action
        self.outcome = outcome
        self.durationMilliseconds = durationMilliseconds
        self.metadata = Self.redact(metadata)
    }

    private static let sensitiveKeyFragments = [
        "token", "secret", "password", "apikey", "api_key", "authorization", "credential", "bearer"
    ]

    public static func redact(_ metadata: [String: String]) -> [String: String] {
        var sanitized: [String: String] = [:]
        sanitized.reserveCapacity(metadata.count)
        for (key, value) in metadata {
            let lower = key.lowercased()
            if sensitiveKeyFragments.contains(where: { lower.contains($0) }) {
                sanitized[key] = "[REDACTED]"
            } else {
                sanitized[key] = value
            }
        }
        return sanitized
    }
}

/// Bounded, privacy-preserving audit & observability event store.
public actor TarqixAuditLogger {
    public struct OTLPSpan: Sendable, Codable, Equatable {
        public let traceID: String
        public let spanID: String
        public let name: String
        public let startTimeUnixNano: UInt64
        public let endTimeUnixNano: UInt64
        public let attributes: [String: String]
    }

    private let maxEvents: Int
    private var storage: [TarqixAuditEvent] = []
    private let logger = Logger(subsystem: "com.sidshainfotech.tarqix", category: "audit")
    private let signposter = OSSignposter(subsystem: "com.sidshainfotech.tarqix", category: "audit")

    public init(maxEvents: Int = 1000) {
        self.maxEvents = max(1, maxEvents)
    }

    public func record(_ event: TarqixAuditEvent) {
        if storage.count >= maxEvents {
            storage.removeFirst(storage.count - maxEvents + 1)
        }
        storage.append(event)
        signposter.emitEvent("tarqix.audit", "\(event.category.rawValue, privacy: .public):\(event.action, privacy: .public)")
        logger.debug("[\(event.category.rawValue, privacy: .public)] \(event.action, privacy: .public) -> \(event.outcome, privacy: .public)")
    }

    public func events(
        for requestID: UUID? = nil,
        category: TarqixAuditCategory? = nil
    ) -> [TarqixAuditEvent] {
        storage.filter { event in
            if let requestID, event.requestID != requestID { return false }
            if let category, event.category != category { return false }
            return true
        }
    }

    public func exportRedactedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(storage)
    }

    /// Exports bounded, redacted OpenTelemetry-compatible span records for host-controlled telemetry pipelines.
    public func exportOpenTelemetryJSON() throws -> Data {
        let spans = storage.map { event -> OTLPSpan in
            let startNs = UInt64(max(0, event.timestamp.timeIntervalSince1970) * 1_000_000_000)
            let durationNs = UInt64(max(0, event.durationMilliseconds ?? 0) * 1_000_000)
            var attrs = event.metadata
            attrs["tarqix.category"] = event.category.rawValue
            attrs["tarqix.outcome"] = event.outcome
            if let sessionID = event.sessionID { attrs["tarqix.session_id"] = sessionID }
            return OTLPSpan(
                traceID: event.requestID.uuidString.replacingOccurrences(of: "-", with: ""),
                spanID: String(event.id.uuidString.replacingOccurrences(of: "-", with: "").prefix(16)),
                name: "\(event.category.rawValue).\(event.action)",
                startTimeUnixNano: startNs,
                endTimeUnixNano: startNs + durationNs,
                attributes: attrs
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(spans)
    }

    public func clear() {
        storage.removeAll()
    }
}
