//
// LocalTokenizer.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import MLXLMCommon
import TarqixCore
import Tokenizers

/// Only the local-folder API is reachable. Repository names never initiate downloads.
struct LocalTokenizer: MLXLMCommon.TokenizerLoader {
    static func validate(_ directory: URL?, modelID: String) throws -> URL {
        #if targetEnvironment(simulator) || !arch(arm64)
        throw TarqixError.providerUnavailable(modelID)
        #else
        guard let directory, directory.isFileURL,
              let files = try? FileManager.default.contentsOfDirectory(atPath: directory.path),
              files.contains("config.json"), files.contains("tokenizer.json"),
              files.contains(where: { $0.hasSuffix(".safetensors") }) else {
            throw TarqixError.providerUnavailable(modelID)
        }
        return directory
        #endif
    }

    func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
        try Task.checkCancellation()
        return Adapter(base: try await AutoTokenizer.from(modelFolder: directory))
    }

    private struct Adapter: MLXLMCommon.Tokenizer {
        let base: any Tokenizers.Tokenizer
        var bosToken: String? { base.bosToken }
        var eosToken: String? { base.eosToken }
        var unknownToken: String? { base.unknownToken }
        func convertTokenToId(_ token: String) -> Int? { base.convertTokenToId(token) }
        func convertIdToToken(_ id: Int) -> String? { base.convertIdToToken(id) }
        func encode(text: String, addSpecialTokens: Bool) -> [Int] {
            base.encode(text: text, addSpecialTokens: addSpecialTokens)
        }
        func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
            base.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
        }
        func applyChatTemplate(
            messages: [[String: any Sendable]],
            tools: [[String: any Sendable]]?,
            additionalContext: [String: any Sendable]?
        ) throws -> [Int] {
            do {
                return try base.applyChatTemplate(messages: messages, tools: tools, additionalContext: additionalContext)
            } catch Tokenizers.TokenizerError.missingChatTemplate {
                throw MLXLMCommon.TokenizerError.missingChatTemplate
            }
        }
    }
}
