//
// TarqixAnthropicProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import TarqixCore

/// Optional Anthropic Claude cloud provider adapter.
public struct TarqixAnthropicProvider: TarqixStructuredGenerationProvider, Sendable {
    public let id: String = "tarqix.cloud.anthropic"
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
        model: String = "claude-3-5-sonnet-latest",
        endpoint: URL = URL(string: "https://api.anthropic.com/v1")!,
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

        let messages = request.messages.filter { $0.role != .system }.map { msg -> [String: Any] in
            ["role": msg.role == .assistant ? "assistant" : "user", "content": msg.content]
        }
        var body: [String: Any] = [
            "model": model,
            "max_tokens": request.maxTokens ?? 512,
            "messages": messages
        ]
        if let system = request.systemInstructions, !system.isEmpty {
            body["system"] = system
        }
        if !request.tools.isEmpty {
            body["tools"] = request.tools.map { tool -> [String: Any] in
                let schemaData = (try? JSONEncoder().encode(tool.inputSchema)) ?? Data("{}".utf8)
                let schemaObj = (try? JSONSerialization.jsonObject(with: schemaData)) ?? [:]
                return ["name": tool.name, "description": tool.description, "input_schema": schemaObj]
            }
        }

        let data = try await TarqixCloudTransport.post(
            endpoint.appendingPathComponent("messages"),
            headers: ["x-api-key": key, "anthropic-version": "2023-06-01"],
            body: JSONSerialization.data(withJSONObject: body)
        )
        return try Self.decodeResponse(data, providerID: id)
    }

    package static func decode(_ data: Data) throws -> String {
        let resp = try decodeResponse(data, providerID: "tarqix.cloud.anthropic")
        guard !resp.text.isEmpty else { throw TarqixError.invalidInput("Missing generated text") }
        return resp.text
    }

    package static func decodeResponse(_ data: Data, providerID: String = "tarqix.cloud.anthropic") throws -> TarqixGenerationResponse {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let blocks = json["content"] as? [[String: Any]] else {
            throw TarqixError.invalidInput("Missing generated text")
        }
        var texts: [String] = []
        var toolCalls: [TarqixToolCall] = []
        for block in blocks {
            let blockType = block["type"] as? String
            if blockType == "text", let text = block["text"] as? String {
                texts.append(text)
            } else if blockType == "tool_use", let name = block["name"] as? String {
                let callID = (block["id"] as? String) ?? UUID().uuidString
                var parsedArgs: [String: TarqixJSONValue] = [:]
                if let rawInput = block["input"] {
                    guard JSONSerialization.isValidJSONObject(rawInput),
                          let argData = try? JSONSerialization.data(withJSONObject: rawInput),
                          let decoded = try? JSONDecoder().decode([String: TarqixJSONValue].self, from: argData) else {
                        throw TarqixError.invalidInput("Malformed tool call arguments for '\(name)'.")
                    }
                    parsedArgs = decoded
                }
                toolCalls.append(TarqixToolCall(id: callID, toolName: name, arguments: parsedArgs))
            }
        }
        let combined = texts.joined(separator: "\n")
        guard !combined.isEmpty || !toolCalls.isEmpty else {
            throw TarqixError.invalidInput("Missing generated text")
        }
        var usage: TarqixUsage?
        if let u = json["usage"] as? [String: Any],
           let pt = u["input_tokens"] as? Int,
           let ct = u["output_tokens"] as? Int {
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
