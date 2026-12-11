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
public struct TarqixAnthropicProvider: TarqixGenerationProvider, Sendable {
    public let id: String = "tarqix.cloud.anthropic"
    public let model: String
    public let endpoint: URL
    private let apiKeyProvider: @Sendable () async -> String?

    public let capabilities = TarqixProviderCapabilities()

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

    public func generate(prompt: String) async throws -> String {
        try Task.checkCancellation()
        guard let key = await apiKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { throw TarqixError.providerUnavailable(id) }
        let body: [String: Any] = ["model": model, "max_tokens": 512, "messages": [["role": "user", "content": prompt]]]
        let data = try await TarqixCloudTransport.post(
            endpoint.appendingPathComponent("messages"),
            headers: ["x-api-key": key, "anthropic-version": "2023-06-01"], body: JSONSerialization.data(withJSONObject: body)
        )
        return try Self.decode(data)
    }

    package static func decode(_ data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = json["content"] as? [[String: Any]], let text = result.first(where: { $0["type"] as? String == "text" })?["text"] as? String,
              !text.isEmpty else { throw TarqixError.invalidInput("Missing generated text") }
        return text
    }
}
