//
// TarqixGeminiProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Optional Google Gemini cloud provider adapter.
public struct TarqixGeminiProvider: TarqixStructuredGenerationProvider, Sendable {
    public let id: String = "tarqix.cloud.gemini"
    public let model: String
    public let endpoint: URL
    private let apiKeyProvider: @Sendable () async -> String?

    public let capabilities = TarqixProviderCapabilities(
        supportsStreaming: true,
        supportsToolCalling: true,
        supportsStructuredOutput: true,
        isOfflineCapable: false
    )

    public init(
        model: String = "gemini-2.5-flash",
        endpoint: URL = URL(string: "https://generativelanguage.googleapis.com/v1beta")!,
        apiKeyProvider: @escaping @Sendable () async -> String? = { nil }
    ) {
        self.model = model
        self.endpoint = endpoint
        self.apiKeyProvider = apiKeyProvider
    }

    public func isAvailable() async -> Bool {
        guard let key = await apiKeyProvider() else { return false }
        return !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func generate(request: TarqixGenerationRequest) async throws -> TarqixGenerationResponse {
        try Task.checkCancellation()
        guard let key = await apiKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { throw TarqixError.providerUnavailable(id) }

        let contents = request.messages.map { msg -> [String: Any] in
            let role = msg.role == .assistant ? "model" : "user"
            return ["role": role, "parts": [["text": msg.content]]]
        }
        var body: [String: Any] = ["contents": contents]
        if let system = request.systemInstructions, !system.isEmpty {
            body["systemInstruction"] = ["parts": [["text": system]]]
        }
        if !request.tools.isEmpty {
            let decls = request.tools.map { tool -> [String: Any] in
                let schemaData = (try? JSONEncoder().encode(tool.inputSchema)) ?? Data("{}".utf8)
                let schemaObj = (try? JSONSerialization.jsonObject(with: schemaData)) ?? [:]
                return ["name": tool.name, "description": tool.description, "parameters": schemaObj]
            }
            body["tools"] = [["functionDeclarations": decls]]
        }

        let data = try await TarqixCloudTransport.post(
            endpoint.appendingPathComponent("models/\(model):generateContent"),
            headers: ["x-goog-api-key": key],
            body: JSONSerialization.data(withJSONObject: body)
        )
        return try Self.decodeResponse(data, providerID: id)
    }

    package static func decode(_ data: Data) throws -> String {
        let resp = try decodeResponse(data, providerID: "tarqix.cloud.gemini")
        guard !resp.text.isEmpty else { throw TarqixError.invalidInput("Missing generated text") }
        return resp.text
    }

    package static func decodeResponse(_ data: Data, providerID: String = "tarqix.cloud.gemini") throws -> TarqixGenerationResponse {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = (json["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw TarqixError.invalidInput("Missing generated text")
        }
        var texts: [String] = []
        var toolCalls: [TarqixToolCall] = []
        for part in parts {
            if let text = part["text"] as? String {
                texts.append(text)
            }
            if let fn = part["functionCall"] as? [String: Any],
               let name = fn["name"] as? String {
                var parsedArgs: [String: TarqixJSONValue] = [:]
                if let rawArgs = fn["args"] {
                    guard JSONSerialization.isValidJSONObject(rawArgs),
                          let argData = try? JSONSerialization.data(withJSONObject: rawArgs),
                          let decoded = try? JSONDecoder().decode([String: TarqixJSONValue].self, from: argData) else {
                        throw TarqixError.invalidInput("Malformed tool call arguments for '\(name)'.")
                    }
                    parsedArgs = decoded
                }
                toolCalls.append(TarqixToolCall(toolName: name, arguments: parsedArgs))
            }
        }
        let combined = texts.joined(separator: "\n")
        guard !combined.isEmpty || !toolCalls.isEmpty else {
            throw TarqixError.invalidInput("Missing generated text")
        }
        var usage: TarqixUsage?
        if let u = json["usageMetadata"] as? [String: Any],
           let pt = u["promptTokenCount"] as? Int,
           let ct = u["candidatesTokenCount"] as? Int {
            usage = TarqixUsage(inputTokens: pt, outputTokens: ct)
        }
        return TarqixGenerationResponse(
            text: combined,
            toolCalls: toolCalls,
            usage: usage,
            finishReason: toolCalls.isEmpty ? .stop : .toolCalls,
            providerID: providerID
        )
    }
}
