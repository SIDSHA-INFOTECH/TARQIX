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
