//
// TarqixNativeSpeech.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

@preconcurrency import AVFoundation
import Foundation
@preconcurrency import Speech

/// The host owns audio-session configuration and must provide both privacy descriptions.
public actor TarqixNativeSpeech: TarqixSpeechRecognizer, TarqixSpeechSynthesizer {
    private let recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()
    private let synth = AVSpeechSynthesizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var continuation: CheckedContinuation<String, Error>?
    private var session = UUID()
    private var speaking: UUID?

    public init(locale: Locale = .current) {
        recognizer = SFSpeechRecognizer(locale: locale)
    }

    public func requestPermission() async -> Bool {
        guard recognizer?.supportsOnDeviceRecognition == true,
              Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil,
              Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else { return false }
        let allowed = await withCheckedContinuation { reply in
            SFSpeechRecognizer.requestAuthorization { reply.resume(returning: $0 == .authorized) }
        }
        guard allowed, !Task.isCancelled else { return false }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    // Construct callbacks outside MainActor isolation. AVAudioEngine calls the
    // tap on its audio thread and the borrowed buffer must be consumed there.
    private nonisolated static func tap(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }

    public func recognizeOnce() async throws -> String {
        guard continuation == nil, speaking == nil else { throw TarqixVoiceError.sessionAlreadyActive }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw TarqixVoiceError.permissionDenied
        }
        guard let recognizer, recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            throw TarqixVoiceError.audioUnavailable
        }
        try Task.checkCancellation()
        let token = UUID()
        session = token
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw TarqixVoiceError.audioUnavailable }
        let audio = SFSpeechAudioBufferRecognitionRequest()
        audio.requiresOnDeviceRecognition = true
        audio.shouldReportPartialResults = false
        request = audio
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(audio))
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { reply in
                continuation = reply
                recognition = recognizer.recognitionTask(with: audio) { @Sendable [weak self] result, error in
                    let text = result?.isFinal == true ? result?.bestTranscription.formattedString : nil
                    guard text != nil || error != nil else { return }
                    Task { [weak self] in
                        guard let self, await self.session == token else { return }
                        if let text { await self.finish(.success(text)) }
                        else { await self.finish(.failure(TarqixVoiceError.recognitionFailed("On-device transcription failed"))) }
                    }
                }
                do { try engine.start() } catch { finish(.failure(error)) }
            }
        } onCancel: {
            Task { [weak self] in
                guard let self, await self.session == token else { return }
                await self.stop()
            }
        }
    }

    private func finish(_ result: Result<String, Error>) {
        guard let reply = continuation else { return }
        continuation = nil
        session = UUID()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognition?.cancel()
        recognition = nil
        request = nil
        reply.resume(with: result)
    }

    public func stop() { finish(.failure(CancellationError())) }

    public func speak(_ text: String) async throws {
        guard speaking == nil, continuation == nil else { throw TarqixVoiceError.sessionAlreadyActive }
        try Task.checkCancellation()
        let token = UUID()
        speaking = token
        defer { if speaking == token { stopSpeaking() } }
        synth.speak(AVSpeechUtterance(string: text))
        repeat {
            try await Task.sleep(for: .milliseconds(50))
            guard speaking == token else { throw CancellationError() }
        } while synth.isSpeaking
    }

    public func stopSpeaking() {
        speaking = nil
        synth.stopSpeaking(at: .immediate)
    }
}
