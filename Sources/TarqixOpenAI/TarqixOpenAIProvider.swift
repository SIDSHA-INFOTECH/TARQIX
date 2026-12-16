//
// TarqixOpenAIProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Optional OpenAI cloud provider adapter.
public struct TarqixOpenAIProvider: TarqixStructuredGenerationProvider, Sendable {
    public let id: String = "tarqix.cloud.openai"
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
        model: String = "gpt-4o-mini",
        endpoint: URL = URL(string: "https://api.openai.com/v1")!,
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

        var messagesPayload: [[String: Any]] = []
        if let system = request.systemInstructions, !system.isEmpty {
            messagesPayload.append(["role": "system", "content": system])
        }
        for msg in request.messages {
            messagesPayload.append(["role": msg.role.rawValue, "content": msg.content])
        }

        var body: [String: Any] = ["model": model, "messages": messagesPayload]
        if let maxTokens = request.maxTokens { body["max_tokens"] = maxTokens }
        if let temperature = request.temperature { body["temperature"] = temperature }
        if !request.tools.isEmpty {
            body["tools"] = request.tools.map { tool -> [String: Any] in
                let schemaData = (try? JSONEncoder().encode(tool.inputSchema)) ?? Data("{}".utf8)
                let schemaObj = (try? JSONSerialization.jsonObject(with: schemaData)) ?? [:]
                return [
                    "type": "function",
                    "function": [
                        "name": tool.name,
                        "description": tool.description,
                        "parameters": schemaObj
                    ]
                ]
            }
        }

        let data = try await TarqixCloudTransport.post(
            endpoint.appendingPathComponent("chat/completions"),
            headers: ["Authorization": "Bearer \(key)"],
            body: JSONSerialization.data(withJSONObject: body)
        )
        return try Self.decodeResponse(data, providerID: id)
    }

    package static func decode(_ data: Data) throws -> String {
        let resp = try decodeResponse(data, providerID: "tarqix.cloud.openai")
        guard !resp.text.isEmpty else { throw TarqixError.invalidInput("Missing generated text") }
        return resp.text
    }

    package static func decodeResponse(_ data: Data, providerID: String = "tarqix.cloud.openai") throws -> TarqixGenerationResponse {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choice = (json["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any] else {
            throw TarqixError.invalidInput("Missing generated text")
        }
        let text = (message["content"] as? String) ?? ""
        var toolCalls: [TarqixToolCall] = []
        if let rawCalls = message["tool_calls"] as? [[String: Any]] {
            for call in rawCalls {
                guard let fn = call["function"] as? [String: Any],
                      let name = fn["name"] as? String else { continue }
                let callID = (call["id"] as? String) ?? UUID().uuidString
                var parsedArgs: [String: TarqixJSONValue] = [:]
                if let argString = fn["arguments"] as? String {
                    guard let argData = argString.data(using: .utf8),
                          let decoded = try? JSONDecoder().decode([String: TarqixJSONValue].self, from: argData) else {
                        throw TarqixError.invalidInput("Malformed tool call arguments for '\(name)'.")
                    }
                    parsedArgs = decoded
                } else if fn["arguments"] != nil {
                    throw TarqixError.invalidInput("Malformed tool call arguments for '\(name)'.")
                }
                toolCalls.append(TarqixToolCall(id: callID, toolName: name, arguments: parsedArgs))
            }
        }
        guard !text.isEmpty || !toolCalls.isEmpty else {
            throw TarqixError.invalidInput("Missing generated text")
        }
        var usage: TarqixUsage?
        if let u = json["usage"] as? [String: Any],
           let pt = u["prompt_tokens"] as? Int,
           let ct = u["completion_tokens"] as? Int {
            usage = TarqixUsage(inputTokens: pt, outputTokens: ct)
        }
        let finish: TarqixFinishReason = toolCalls.isEmpty ? .stop : .toolCalls
        return TarqixGenerationResponse(
            text: text,
            toolCalls: toolCalls,
            usage: usage,
            finishReason: finish,
            providerID: providerID
        )
    }
}
