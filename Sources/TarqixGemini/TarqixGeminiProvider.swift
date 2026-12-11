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
public struct TarqixGeminiProvider: TarqixGenerationProvider, Sendable {
    public let id: String = "tarqix.cloud.gemini"
    public let model: String
    public let endpoint: URL
    private let apiKeyProvider: @Sendable () async -> String?

    public let capabilities = TarqixProviderCapabilities()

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

    public func generate(prompt: String) async throws -> String {
        try Task.checkCancellation()
        guard let key = await apiKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { throw TarqixError.providerUnavailable(id) }
        let body: [String: Any] = ["contents": [["role": "user", "parts": [["text": prompt]]]]]
        let data = try await TarqixCloudTransport.post(
            endpoint.appendingPathComponent("models/\(model):generateContent"),
            headers: ["x-goog-api-key": key], body: JSONSerialization.data(withJSONObject: body)
        )
        return try Self.decode(data)
    }

    package static func decode(_ data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = (json["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any], let text = (result["parts"] as? [[String: Any]])?.first?["text"] as? String,
              !text.isEmpty else { throw TarqixError.invalidInput("Missing generated text") }
        return text
    }
}
