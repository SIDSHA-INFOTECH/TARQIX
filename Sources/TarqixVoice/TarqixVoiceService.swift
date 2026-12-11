//
// TarqixVoiceService.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Explicit voice lifecycle states.
public enum TarqixVoiceState: String, Sendable, Equatable {
    case idle
    case requestingPermission
    case listening
    case finalizing
    case processing
    case speaking
}

/// Errors specific to voice recognition and synthesis.
public enum TarqixVoiceError: Error, Sendable, Equatable, LocalizedError {
    case permissionDenied
    case sessionAlreadyActive
    case audioUnavailable
    case recognitionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Speech or microphone permission was denied."
        case .sessionAlreadyActive:
            return "A voice session is already active."
        case .audioUnavailable:
            return "Audio hardware is unavailable."
        case .recognitionFailed(let reason):
            return "Speech recognition failed: \(reason)"
        }
    }
}

/// Replaceable speech-to-text recognizer contract.
public protocol TarqixSpeechRecognizer: Sendable {
    func requestPermission() async -> Bool
    func recognizeOnce() async throws -> String
    func stop() async
}

/// Replaceable text-to-speech synthesizer contract.
public protocol TarqixSpeechSynthesizer: Sendable {
    func speak(_ text: String) async throws
    func stopSpeaking() async
}

/// Actor managing the TARQIX voice lifecycle, preventing concurrent sessions and overlapping recognition/synthesis.
public actor TarqixVoiceController {
    public private(set) var state: TarqixVoiceState = .idle
    private let recognizer: TarqixSpeechRecognizer
    private let synthesizer: TarqixSpeechSynthesizer

    public init(
        recognizer: TarqixSpeechRecognizer,
        synthesizer: TarqixSpeechSynthesizer
    ) {
        self.recognizer = recognizer
        self.synthesizer = synthesizer
    }

    /// Captures a single utterance after verifying permissions, transitioning through the voice lifecycle.
    public func listen() async throws -> String {
        guard state == .idle else {
            throw TarqixVoiceError.sessionAlreadyActive
        }

        state = .requestingPermission
        let granted = await recognizer.requestPermission()
        guard granted else {
            state = .idle
            throw TarqixVoiceError.permissionDenied
        }

        state = .listening
        do {
            let transcript = try await recognizer.recognizeOnce()
            state = .finalizing
            state = .idle
            return transcript
        } catch {
            state = .idle
            throw error
        }
    }

    /// Speaks a response, ensuring any active recognition is stopped first.
    public func speak(_ text: String) async throws {
        guard state == .idle else {
            throw TarqixVoiceError.sessionAlreadyActive
        }
        state = .speaking
        defer { state = .idle }
        try await synthesizer.speak(text)
    }

    /// Cancels any active recognition or synthesis and returns to `.idle`.
    public func cancel() async {
        await recognizer.stop()
        await synthesizer.stopSpeaking()
        state = .idle
    }
}
