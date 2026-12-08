//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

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
