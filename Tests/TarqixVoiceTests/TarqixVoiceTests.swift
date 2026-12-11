//
// TarqixVoiceTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Testing
@testable import TarqixVoice

private struct MockRecognizer: TarqixSpeechRecognizer {
    let granted: Bool
    let transcript: String

    func requestPermission() async -> Bool { granted }
    func recognizeOnce() async throws -> String { transcript }
    func stop() async {}
}

private actor MockSynthesizer: TarqixSpeechSynthesizer {
    private(set) var spoken: [String] = []

    func speak(_ text: String) async throws {
        spoken.append(text)
    }

    func stopSpeaking() async {}
}

@Suite("TarqixVoice Lifecycle Tests")
struct TarqixVoiceTests {
    @Test("Listen returns transcript and resets state to idle")
    func listenSuccess() async throws {
        let controller = TarqixVoiceController(
            recognizer: MockRecognizer(granted: true, transcript: "Create a task"),
            synthesizer: MockSynthesizer()
        )

        let text = try await controller.listen()
        #expect(text == "Create a task")
        #expect(await controller.state == .idle)
    }

    @Test("Denied permission throws permissionDenied and resets to idle")
    func permissionDenied() async {
        let controller = TarqixVoiceController(
            recognizer: MockRecognizer(granted: false, transcript: ""),
            synthesizer: MockSynthesizer()
        )

        await #expect(throws: TarqixVoiceError.permissionDenied) {
            try await controller.listen()
        }
        #expect(await controller.state == .idle)
    }

    @Test("Speak delegates to synthesizer and resets to idle")
    func speakSuccess() async throws {
        let synth = MockSynthesizer()
        let controller = TarqixVoiceController(
            recognizer: MockRecognizer(granted: true, transcript: ""),
            synthesizer: synth
        )

        try await controller.speak("Task created.")
        #expect(await synth.spoken == ["Task created."])
        #expect(await controller.state == .idle)
    }
}
