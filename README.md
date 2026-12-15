<p align="center">
  <img src="docs/assets/tarqix-brand.jpg" alt="TARQIX AI — Think. Reason. Execute." width="420" />
</p>

# TARQIX — *Think. Reason. Execute.*

**TarqixKit** is a modular, privacy-first, offline-capable, provider-independent Agentic AI SDK for Swift 6, accompanied by the **TARQIX AI** reference application.

Developed by **SidSha InfoTech** · Licensed under **GPL-3.0-only** (commercial dual-licensing available).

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

## 2. Single-Setup Complete Working App

Drop this single file into any iOS 17+ / macOS 14+ SwiftUI app target linking `TarqixKit` and `TarqixUI` — it runs **100% offline** with zero API keys:

```swift
import SwiftUI
import TarqixKit
import TarqixUI

struct CreateTaskInput: Codable, Sendable { let title: String }
struct CreateTaskOutput: Codable, Sendable { let id: String; let title: String }

@main
struct TarqixDemoApp: App {
    @State private var input = ""
    @State private var reply = "Ready offline."
    @State private var lastResult: TarqixToolCallResult?
    @State private var isBusy = false

    private let agent = TarqixAgent(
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

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 16) {
                HStack {
                    TarqixOrbView(isActive: isBusy, size: 44)
                    Spacer()
                    TarqixProviderStatusView(statusText: "Offline Ready", isOffline: true)
                }
                Text(reply).frame(maxWidth: .infinity, alignment: .leading)
                if let lastResult {
                    TarqixExecutionCard(result: lastResult)
                }
                HStack {
                    TextField("Try: add task Review PR", text: $input)
                    Button("Run") { runCommand() }.disabled(isBusy)
                }
            }
            .padding()
            .task {
                try? await agent.register(
                    TarqixTool(
                        name: "create_task",
                        description: "Creates a task",
                        requiredArguments: ["title"],
                        summaryBuilder: { "Created task: \($0.title)" }
                    ) { (input: CreateTaskInput) async throws -> CreateTaskOutput in
                        CreateTaskOutput(id: UUID().uuidString, title: input.title)
                    }
                )
            }
        }
    }

    private func runCommand() {
        let text = input
        input = ""
        isBusy = true
        Task {
            defer { isBusy = false }
            if let response = try? await agent.execute(text) {
                reply = response.text
                lastResult = response.toolResults.first
            }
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

### Native & Persistent RAG (`TarqixRAG`)

```swift
import TarqixRAG

let rag = TarqixRAGEngine(embeddingProvider: TarqixNaturalLanguageEmbeddingProvider())
try await rag.index(TarqixDocument(id: "doc-1", title: "Policy", content: "Orders ship within 24 hours."))
let hits = try await rag.retrieve(query: "shipping time", topK: 3)

// Persistent SQLite + FTS5 + RRF Hybrid Search:
let sqliteStore = try TarqixSQLiteVectorStore(databaseURL: dbURL)
let hybridHits = try await sqliteStore.hybridSearch(query: "shipping", queryVector: vector, topK: 5)
```

### Runtime Harness & Deterministic Hooks (`TarqixHarness`)

```swift
import TarqixHarness

let hooks = TarqixHookRegistry()
await hooks.register(
    TarqixRuntimeHook(id: "guard-delete", event: .beforeToolExecution) { ctx in
        ctx["tool"] == "delete_all" ? .block(reason: "Blocked by host policy") : .proceed
    }
)

let harness = TarqixHarnessEngine(registry: toolRegistry, budget: .default)
let context = TarqixContextManager(maxCharacters: 8_000).buildContext(request: "Summarize policy")
```

### Model Lifecycle (`TarqixModelManager`)

```swift
import TarqixModelManager

let manager = TarqixModelManager(maxLoadedModels: 1)
await manager.register(
    TarqixModelDescriptor(id: "qwen-0.5b", name: "Qwen 0.5B", format: .mlx, license: "Apache-2.0", estimatedMemoryMB: 450, localURL: modelURL)
)
let ready = await manager.isAvailable("qwen-0.5b")
```

### Runtime Plugins, MCP & A2A Interoperability

```swift
// Plugins (TarqixKit)
let plugins = TarqixPluginRegistry(approvedPluginIDs: ["com.example.crm"])
try await plugins.install(CRMPlugin(), into: agent)

// MCP Client (TarqixTools)
let mcp = TarqixMCPClient(server: serverDescriptor, transport: yourMCPTransport)
let mcpTools = try await mcp.discoverTools()

// A2A Client (TarqixAgents)
let a2a = TarqixA2AClient(transport: yourA2ATransport)
let card = try await a2a.discoverAgent(at: agentCardURL)
let delegated = try await a2a.delegateTask(to: card, input: "Analyze report", isAuthorized: true)
```

### Evaluation Harness (`TarqixEvaluations`)

```swift
import TarqixEvaluations

let report = TarqixEvaluationMetrics.evaluateRetrieval(
    cases: [TarqixRetrievalEvalCase(query: "shipping", expectedDocumentIDs: ["doc-1"])],
    retrievedIDsPerCase: [["doc-1", "doc-2"]]
)
print("Recall@K:", report.recallAtK, "MRR:", report.meanReciprocalRank)
```

---

## Documentation

- [Master Implementation Spec](docs/MASTER_IMPLEMENTATION_SPEC.md)
- [Architecture & Code Flow](docs/ARCHITECTURE_FLOW.md)
- [Implementation Tracker](docs/IMPLEMENTATION_TRACKER.md)
- [Requirement Traceability](docs/REQUIREMENT_TRACEABILITY.md)
- [Roadmap](docs/ROADMAP.md)
- [Licensing Review](docs/LICENSING_REVIEW.md)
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
