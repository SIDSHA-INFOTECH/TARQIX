//
// TarqixMemoryTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import Testing
@testable import TarqixMemory

@Suite("TarqixMemory Context & Retention Tests")
struct TarqixMemoryTests {
    @Test("Isolates sessions and trims to maxEntriesPerSession")
    func sessionIsolationAndTrimming() async throws {
        let store = TarqixInMemoryStore(policy: TarqixRetentionPolicy(maxEntriesPerSession: 2))

        try await store.append(TarqixMemoryEntry(sessionID: "s1", role: .user, content: "1"))
        try await store.append(TarqixMemoryEntry(sessionID: "s1", role: .assistant, content: "2"))
        try await store.append(TarqixMemoryEntry(sessionID: "s1", role: .user, content: "3"))
        try await store.append(TarqixMemoryEntry(sessionID: "s2", role: .user, content: "other"))

        let s1 = try await store.entries(for: "s1")
        let s2 = try await store.entries(for: "s2")

        #expect(s1.map(\.content) == ["2", "3"])
        #expect(s2.map(\.content) == ["other"])
    }

    @Test("Exports and clears session memory")
    func exportAndClear() async throws {
        let store = TarqixInMemoryStore()
        try await store.append(TarqixMemoryEntry(sessionID: "s1", role: .user, content: "hello"))

        let data = try await store.export(sessionID: "s1")
        #expect(!data.isEmpty)

        try await store.clear(sessionID: "s1")
        let remaining = try await store.entries(for: "s1")
        #expect(remaining.isEmpty)
    }
}

@Test func persistentMemoryRespectsRetentionAndAuthorization() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let store = try TarqixFileMemoryStore(file: url, policy: .init(maxEntriesPerSession: 1)) { $0 == "a" }
    for message in ["first", "second"] {
        try await store.append(.init(sessionID: "a", role: .user, content: message))
    }
    let reopened = try TarqixFileMemoryStore(file: url) { $0 == "a" }
    #expect(try await reopened.entries(for: "a").map(\.content) == ["second"])
    await #expect(throws: (any Error).self) { try await reopened.export(sessionID: "b") }
    try await reopened.clear(sessionID: "a")
    #expect(try await store.entries(for: "a").isEmpty)
}
