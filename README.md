<p align="center">
  <img src="docs/assets/tarqix-brand.jpg" alt="TARQIX AI — Think. Reason. Execute." width="420" />
</p>

# TARQIX — *Think. Reason. Execute.*

**TarqixKit** is a modular, privacy-first, offline-capable, provider-independent Agentic AI SDK for Swift 6, accompanied by the **TARQIX AI** reference application.

Developed by **SidSha InfoTech** · Licensed under **GPL-3.0-only**.

---

## Key Principles

- **Offline-First**: Default execution works with zero network, zero API keys, and zero Apple Intelligence hardware requirements.
- **Swift 6 Strict Concurrency**: `Sendable` domain models and `actor`-isolated registries and agents.
- **Provider-Independent**: Route between deterministic local intelligence, on-device models (`TarqixFoundationModels`), or optional cloud providers (`TarqixGemini`, `TarqixOpenAI`, `TarqixAnthropic`).
- **Host-Controlled Execution**: All state-changing operations run through explicitly registered, typed host tools with permission and validation policies.
- **SPM-First**: Modular Swift Package at repository root.

---

## Architecture Flow

```mermaid
flowchart TD
    A["Host App / TARQIX AI"] --> B["TarqixKit (TarqixAgent)"]
    B --> C["THINK: TarqixPrompt · TarqixMemory · TarqixRAG · TarqixLocal"]
    C --> D["REASON: TarqixHarness · TarqixAgents · TarqixModelManager"]
    D --> E["EXECUTE: TarqixTools · Permissions · Verification"]
    E --> F["Host Business Tools"]
    D -.-> G["Optional Providers: TarqixMLX · FoundationModels · Cloud"]
    C -.-> H["Storage: TarqixSQLiteVectorStore · TarqixSQLiteVec"]
```

---

## 1. Installation (Swift Package Manager)

Add `TarqixKit` to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/SIDSHA-INFOTECH/TARQIX.git", from: "0.9.0")
]
```

Link the products you need in your target:

```swift
.target(
    name: "YourApp",
    dependencies: [
        .product(name: "TarqixKit", package: "TARQIX"),
        // Optional modules:
        .product(name: "TarqixHarness", package: "TARQIX"),
        .product(name: "TarqixRAG", package: "TARQIX"),
        .product(name: "TarqixSQLiteVec", package: "TARQIX"),
        .product(name: "TarqixModelManager", package: "TARQIX"),
        .product(name: "TarqixEvaluations", package: "TARQIX"),
        .product(name: "TarqixUI", package: "TARQIX"),
        .product(name: "TarqixVoice", package: "TARQIX"),
        .product(name: "TarqixMemory", package: "TARQIX"),
        .product(name: "TarqixFoundationModels", package: "TARQIX"),
        .product(name: "TarqixGemini", package: "TARQIX"),
        .product(name: "TarqixOpenAI", package: "TARQIX"),
        .product(name: "TarqixAnthropic", package: "TARQIX")
    ]
)
```

---

## 2. Full End-to-End Demonstration

### Define & Register a Typed Host Tool

```swift
import TarqixKit

struct CreateTaskInput: Codable, Sendable {
    let title: String
}

struct CreateTaskOutput: Codable, Sendable {
    let id: String
    let title: String
}

let agent = TarqixAgent(
    configuration: .offlineFirst,
    localRules: [
        TarqixLocalIntentRule(
            intentName: "create_task",
            toolName: "create_task",
            prefixes: ["create a task called ", "create task ", "add task "],
            argumentKey: "title"
        )
    ]
)

try await agent.register(
    TarqixTool(
        name: "create_task",
        description: "Creates a task in your app",
        sideEffect: .localMutation,
        confirmationPolicy: .none,
        requiredArguments: ["title"],
        summaryBuilder: { "Created task: \($0.title)" }
    ) { (input: CreateTaskInput) async throws -> CreateTaskOutput in
        // Perform your app's persistence/business logic here
        CreateTaskOutput(id: UUID().uuidString, title: input.title)
    }
)
```

### Execute & Stream

```swift
// One-shot execution
let response = try await agent.execute("Create a task called Learn Swift Concurrency.")
print(response.text) // "Created task: Learn Swift Concurrency"

// Streaming lifecycle events
for try await event in agent.stream("add task Buy milk") {
    switch event {
    case .stateChanged(let state):
        print("State:", state)
    case .toolStarted(let name):
        print("Running:", name)
    case .toolCompleted(let result):
        print("Result:", result.summary)
    case .completed(let response):
        print("Done:", response.text)
    default:
        break
    }
}
```

### SwiftUI Integration (`TarqixUI`)

```swift
import SwiftUI
import TarqixUI

struct AgentHeaderView: View {
    let isProcessing: Bool

    var body: some View {
        HStack {
            TarqixOrbView(isActive: isProcessing, size: 48)
            Spacer()
            TarqixProviderStatusView(statusText: "Offline Ready", isOffline: true)
        }
    }
}
```

### Session Memory (`TarqixMemory`)

```swift
import TarqixMemory

let memory = TarqixInMemoryStore(policy: TarqixRetentionPolicy(maxEntriesPerSession: 50))
try await memory.append(TarqixMemoryEntry(sessionID: "default", role: .user, content: "Hello"))
let history = try await memory.entries(for: "default")
```

### Voice Lifecycle (`TarqixVoice`)

```swift
import TarqixVoice

let voice = TarqixVoiceController(
    recognizer: YourSpeechRecognizer(),
    synthesizer: YourSpeechSynthesizer()
)

let transcript = try await voice.listen()
try await voice.speak("Executed: \(transcript)")
```

---

## Documentation

- [Architecture & Code Flow](docs/ARCHITECTURE_FLOW.md)
- [Integration Guide](docs/INTEGRATION_GUIDE.md)
- [Features & Roadmap](docs/FEATURES.md)
- [Known Limitations](docs/KNOWN_LIMITATIONS.md)
- [Security & Privacy](SECURITY.md)
- [Validation Report](docs/VALIDATION_REPORT.md)
- [Implementation Status](docs/IMPLEMENTATION_STATUS.md)
- [Changelog](CHANGELOG.md)

## Optional MLX package in the development checkout

Add the local package at `Packages/TarqixMLX` in Xcode and link its `TarqixMLX` product. It uses the parent checkout for Core and RAG. Use Swift 6.3 or later and a Metal-capable Mac. Supply an installed model folder explicitly. The provider does not download weights.

From that package directory, run `xcodebuild test -scheme TarqixMLX -destination 'platform=macOS'`. The real generation test requires the test process environment variable `TARQIX_MLX_DIRECTORY`. For the embedding test supply `TARQIX_EMBEDDER_DIRECTORY` and `TARQIX_EMBEDDER_DIMENSIONS`. A skipped model test provides no inference evidence.
