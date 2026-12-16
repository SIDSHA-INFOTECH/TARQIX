//
// TarqixProviderTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation
import Testing
import TarqixCore
import TarqixFoundationModels
import TarqixGemini
import TarqixOpenAI
import TarqixAnthropic

@Suite("Tarqix Provider Ecosystem Tests")
struct TarqixProviderTests {
    @Test("Cloud providers report unavailable when no API key is configured")
    func cloudProvidersUnavailableWithoutKey() async {
        let gemini = TarqixGeminiProvider()
        let openai = TarqixOpenAIProvider()
        let anthropic = TarqixAnthropicProvider()

        #expect(await gemini.isAvailable() == false)
        #expect(await openai.isAvailable() == false)
        #expect(await anthropic.isAvailable() == false)
    }

    @Test("Cloud providers report available when API key is provided")
    func cloudProvidersAvailableWithKey() async {
        let gemini = TarqixGeminiProvider { "test-key" }
        let openai = TarqixOpenAIProvider { "test-key" }
        let anthropic = TarqixAnthropicProvider { "test-key" }

        #expect(await gemini.isAvailable() == true)
        #expect(await openai.isAvailable() == true)
        #expect(await anthropic.isAvailable() == true)
    }

    @Test("FoundationModels provider advertises offline capability")
    func foundationModelsCapabilities() {
        let provider = TarqixFoundationModelProvider()
        #expect(provider.capabilities.isOfflineCapable == true)
        #expect(provider.id == "tarqix.apple.foundationModels")
    }
}

@Test func offlineRoutingNeverConsultsCloudCredentials() async {
    let cloud = TarqixOpenAIProvider {
        Issue.record("A local-only request accessed a cloud credential")
        return nil
    }
    let router = TarqixProviderRouter(providers: [cloud])
    await #expect(throws: TarqixError.providerUnavailable("generation")) {
        try await router.generate(prompt: "private")
    }
}


@Test func cloudResponseFixtures() throws {
    #expect(try TarqixOpenAIProvider.decode(Data(#"{"choices":[{"message":{"content":"one"}}]}"#.utf8)) == "one")
    #expect(try TarqixAnthropicProvider.decode(Data(#"{"content":[{"type":"text","text":"two"}]}"#.utf8)) == "two")
    #expect(try TarqixGeminiProvider.decode(Data(#"{"candidates":[{"content":{"parts":[{"text":"three"}]}}]}"#.utf8)) == "three")
    #expect(throws: TarqixError.self) { try TarqixOpenAIProvider.decode(Data("{}".utf8)) }
}

@Test func structuredProviderToolCallAndUsageFixtures() throws {
    let openAI = try TarqixOpenAIProvider.decodeResponse(Data(#"""
    {
      "choices":[{"message":{"content":"","tool_calls":[{"id":"call_1","type":"function","function":{"name":"create_task","arguments":"{\"title\":\"Ship\"}"}}]}}],
      "usage":{"prompt_tokens":12,"completion_tokens":8}
    }
    """#.utf8))
    #expect(openAI.finishReason == .toolCalls)
    #expect(openAI.toolCalls.first?.toolName == "create_task")
    #expect(openAI.toolCalls.first?.arguments["title"] == .string("Ship"))
    #expect(openAI.usage?.totalTokens == 20)

    let anthropic = try TarqixAnthropicProvider.decodeResponse(Data(#"""
    {
      "content":[{"type":"tool_use","id":"tu_1","name":"create_note","input":{"text":"Hello"}}],
      "usage":{"input_tokens":10,"output_tokens":5}
    }
    """#.utf8))
    #expect(anthropic.finishReason == .toolCalls)
    #expect(anthropic.toolCalls.first?.toolName == "create_note")
    #expect(anthropic.usage?.totalTokens == 15)

    let gemini = try TarqixGeminiProvider.decodeResponse(Data(#"""
    {
      "candidates":[{"content":{"parts":[{"functionCall":{"name":"list_tasks","args":{"filter":"all"}}}]}}],
      "usageMetadata":{"promptTokenCount":9,"candidatesTokenCount":4}
    }
    """#.utf8))
    #expect(gemini.finishReason == .toolCalls)
    #expect(gemini.toolCalls.first?.toolName == "list_tasks")
    #expect(gemini.usage?.totalTokens == 13)

    // Malformed tool-call arguments must be rejected, not silently replaced with [:]
    #expect(throws: TarqixError.invalidInput("Malformed tool call arguments for 'create_task'.")) {
        _ = try TarqixOpenAIProvider.decodeResponse(Data(#"""
        {"choices":[{"message":{"content":"","tool_calls":[{"id":"c1","type":"function","function":{"name":"create_task","arguments":"not-valid-json"}}]}}]}
        """#.utf8))
    }
}
