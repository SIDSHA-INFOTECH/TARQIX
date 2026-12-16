//
// TarqixMutationJournal.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import CryptoKit
import Foundation
import TarqixCore

/// Give each account its own private directory. Persist only fingerprints, never host arguments or results.
/// A reservation survives cancellation, process death and ambiguous host failures. Recovery must use
/// the host's own authoritative transaction record, never blindly replay a proposed mutation.
public actor TarqixMutationJournal {
    public typealias Reconcile = @Sendable (UUID, Int, String, [String: String]) async throws -> TarqixToolCallResult?
    private let directory: URL?
    private let reconcile: Reconcile?
    private var reservations: [String: Data] = [:]

    public init(directory: URL? = nil, reconcile: Reconcile? = nil) {
        self.directory = directory
        self.reconcile = reconcile
    }

    package func reserve(requestID: UUID, step: Int, name: String, arguments: [String: String]) async throws -> TarqixToolCallResult? {
        try await reserve(requestID: requestID, step: step, name: name, structuredArguments: arguments.mapValues { .string($0) })
    }

    package func reserve(requestID: UUID, step: Int, name: String, structuredArguments: [String: TarqixJSONValue]) async throws -> TarqixToolCallResult? {
        let key = "\(requestID.uuidString)-\(step)"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let digest = Data(SHA256.hash(data: try encoder.encode([name: structuredArguments])))
        let previous: Data
        if let directory {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            let url = directory.appendingPathComponent(key)
            do {
                try digest.write(to: url, options: .withoutOverwriting)
                return nil
            } catch CocoaError.fileWriteFileExists {
                previous = try Data(contentsOf: url)
            }
        } else if let existing = reservations[key] {
            previous = existing
        } else {
            reservations[key] = digest
            return nil
        }
        let stringArgs = structuredArguments.compactMapValues { value -> String? in
            if case .string(let s) = value { return s }
            return nil
        }
        guard previous == digest,
              let result = try await reconcile?(requestID, step, name, stringArgs),
              result.success, result.toolName == name else {
            throw TarqixError.invalidInput("Mutation already reserved. Host reconciliation required.")
        }
        return result
    }
}

/// Privacy-preserving resume cursor. The host resubmits the original request with the same UUID.
/// Approvals, inputs and results are deliberately not serialized.
public struct TarqixExecutionCheckpoint: Sendable, Codable, Equatable {
    public let requestID: UUID
    public let state: TarqixExecutionState
    public let completedSteps: Int
    fileprivate let fingerprint: Data
}

extension TarqixMutationJournal {
    public func checkpoint(for requestID: UUID) throws -> TarqixExecutionCheckpoint? {
        guard let directory else { return nil }
        let url = directory.appendingPathComponent(requestID.uuidString + ".checkpoint")
        do {
            let checkpoint = try JSONDecoder().decode(TarqixExecutionCheckpoint.self, from: Data(contentsOf: url))
            guard checkpoint.requestID == requestID, checkpoint.completedSteps >= 0 else {
                throw TarqixError.invalidInput("Invalid checkpoint identity or cursor.")
            }
            return checkpoint
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    package func save(requestID: UUID, plan: Data, state: TarqixExecutionState, completedSteps: Int) throws {
        guard let directory else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let digest = Data(SHA256.hash(data: plan))
        let url = directory.appendingPathComponent(requestID.uuidString + ".checkpoint")
        let record = TarqixExecutionCheckpoint(requestID: requestID, state: state,
                                               completedSteps: completedSteps, fingerprint: digest)
        let data = try JSONEncoder().encode(record)
        if let existing = try checkpoint(for: requestID) {
            guard existing.fingerprint == digest else {
                throw TarqixError.invalidInput("Request does not match the checkpointed plan.")
            }
            if existing.state == .completed || existing.completedSteps > completedSteps { return }
            try data.write(to: url, options: .atomic)
        } else {
            try data.write(to: url, options: .withoutOverwriting)
        }
    }
}
