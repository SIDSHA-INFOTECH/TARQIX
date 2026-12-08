<p align="center">
  <img src="docs/assets/tarqix-brand.jpg" alt="TARQIX AI — Think. Reason. Execute." width="420" />
</p>

# TARQIX — *Think. Reason. Execute.*

**TarqixKit** is a modular, privacy-first, offline-capable, provider-independent Agentic AI SDK for Swift 6, accompanied by the **TARQIX AI** reference application.

Developed by **SidSha InfoTech** · Licensed under **AGPL-3.0-only**.

---

## Key Principles

- **Offline-First**: Default execution works with zero network, zero API keys, and zero Apple Intelligence hardware requirements.
- **Swift 6 Strict Concurrency**: `Sendable` domain models and `actor`-isolated registries and agents.
- **Provider-Independent**: Route between deterministic local intelligence, on-device models, or optional cloud providers.
- **Host-Controlled Execution**: All state-changing operations run through explicitly registered, typed host tools with permission and validation policies.
- **SPM-First**: Modular Swift Package at repository root (`TarqixCore`, `TarqixTools`, `TarqixLocal`, `TarqixKit`).

## Installation (Swift Package Manager)

Add `TarqixKit` to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/SIDSHA-INFOTECH/TARQIX.git", from: "0.1.0")
]
```

## Quick Start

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
            prefixes: ["create a task called ", "add task "],
            argumentKey: "title"
        )
    ]
)

try await agent.register(
    TarqixTool(
        name: "create_task",
        description: "Creates a task",
        requiredArguments: ["title"],
        summaryBuilder: { "Created task: \($0.title)" }
    ) { (input: CreateTaskInput) async throws -> CreateTaskOutput in
        CreateTaskOutput(id: UUID().uuidString, title: input.title)
    }
)

let response = try await agent.execute("Create a task called Learn Swift Concurrency.")
print(response.text)
```

## Documentation

- [Features & Roadmap](docs/FEATURES.md)
- [Implementation Status](docs/IMPLEMENTATION_STATUS.md)
- [Changelog](CHANGELOG.md)
