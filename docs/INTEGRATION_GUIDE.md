# TarqixKit Integration Guide

This guide walks through integrating **TarqixKit** into your iOS (17+) or macOS (14+) application using Swift Package Manager.

---

## Execution Lifecycle

```mermaid
flowchart LR
    Input["User Input"] --> Refine["TarqixPromptRefiner"]
    Refine --> Recognize["TarqixLocalProvider"]
    Recognize --> Plan["TarqixOrchestrator"]
    Plan --> Auth["Permission & Confirmation"]
    Auth --> Tool["Registered TarqixTool"]
    Tool --> Response["TarqixResponse"]
```

---

## 1. Installation (Swift Package Manager)

Add `TarqixKit` to your `Package.swift` dependencies:

```swift
dependencies: [
    .package(url: "https://github.com/SIDSHA-INFOTECH/TARQIX.git", from: "0.7.0")
]
```

Then link the products you need in your target:

```swift
.target(
    name: "YourApp",
    dependencies: [
        .product(name: "TarqixKit", package: "TARQIX"),
        // Optional modules:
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

## 2. Define & Register a Typed Host Tool

All state-changing operations must go through explicitly registered host tools.

```swift
import TarqixKit

struct CreateTaskInput: Codable, Sendable {
    let title: String
}

struct CreateTaskOutput: Codable, Sendable {
    let id: String
    let title: String
}

let tool = TarqixTool(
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
```

---

## 3. Configure `TarqixAgent` (Offline-First)

```swift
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

try await agent.register(tool)
```

---

## 4. Execute or Stream

### One-Shot Execution
```swift
let response = try await agent.execute("Create a task called Learn Swift Concurrency.")
print(response.text)
```

### Streaming Lifecycle Events
```swift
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

### Unified `TarqixAgent` Capabilities (`import TarqixKit` only)

`TarqixAgent` exposes built-in access to RAG, Model Management, Session Memory, and Runtime Hooks:

```swift
// Local RAG
try await agent.rag.index(TarqixDocument(id: "doc-1", title: "Guide", content: "Offline RAG."))
let hits = try await agent.rag.retrieve(query: "offline", topK: 3)

// Model Manager
await agent.models.register(
    TarqixModelDescriptor(id: "local", name: "Local", format: .appleSystem, license: "GPL-3.0-only", estimatedMemoryMB: 1)
)

// Zero-argument local intent rule
await agent.registerIntentRule(
    TarqixLocalIntentRule(intentName: "list_tasks", toolName: "list_tasks", prefixes: ["list tasks", "show tasks"], argumentKey: "filter")
)
```

---

## 5. SwiftUI Integration (`TarqixUI`)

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

---

## 6. Session Memory (`TarqixMemory`)

```swift
import TarqixMemory

let memory = TarqixInMemoryStore(policy: TarqixRetentionPolicy(maxEntriesPerSession: 50))
try await memory.append(TarqixMemoryEntry(sessionID: "default", role: .user, content: "Hello"))
let history = try await memory.entries(for: "default")
```

---

## 7. Voice Integration (`TarqixVoice`)

`TarqixVoice` provides `TarqixVoiceController` along with replaceable `TarqixSpeechRecognizer` and `TarqixSpeechSynthesizer` protocols so your app can plug in `Speech` / `AVFoundation` or custom audio engines while keeping lifecycle state safe:

```swift
import TarqixVoice

let speech = TarqixNativeSpeech()
let voice = TarqixVoiceController(recognizer: speech, synthesizer: speech)

let transcript = try await voice.listen()
try await voice.speak("Executed: \(transcript)")
```

> **Permissions**: Add `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription` to your app's `Info.plist` (or embed via linker flags for macOS SPM executables).

---

## 8. Deterministic Runtime Hooks (`TarqixHookRegistry`)

Register fail-closed lifecycle hooks in `TarqixHarness` to enforce policy checks before tools execute:

```swift
import TarqixHarness

let hooks = TarqixHookRegistry()
await hooks.register(
    TarqixRuntimeHook(id: "block-destructive", event: .beforeToolExecution) { context in
        if context["tool"] == "delete_all" {
            return .block(reason: "Destructive action blocked by host policy.")
        }
        return .proceed
    }
)
```

---

## 9. Runtime Plugins (`TarqixPluginRegistry`)

Plugins are SPM-compiled Swift modules that require explicit host approval and namespace isolation:

```swift
import TarqixKit

let pluginRegistry = TarqixPluginRegistry(approvedPluginIDs: ["com.example.crm"])
try await pluginRegistry.install(CRMPlugin(), into: agent)
```

---

## 10. MCP & A2A Client Interoperability

### MCP Tool Discovery & Permission-Gated Invocation
```swift
import TarqixTools

let transport = TarqixHTTPMCPTransport { "your-bearer-token" }
let mcp = TarqixMCPClient(server: serverDescriptor, transport: transport, routingPolicy: .localFirst)
let remoteTools = try await mcp.discoverTools()
let result = try await mcp.invokeTool(
    name: "remote_lookup",
    arguments: ["id": "42"],
    permissionEvaluator: .allowAll
)
```

### A2A Remote Agent Discovery & Delegation
```swift
import TarqixAgents

let a2a = TarqixA2AClient(transport: yourA2ATransport, routingPolicy: .localFirst)
let card = try await a2a.discoverAgent(at: agentCardURL)
let taskResult = try await a2a.delegateTask(to: card, input: "Summarize Q4 metrics", isAuthorized: true)
```
