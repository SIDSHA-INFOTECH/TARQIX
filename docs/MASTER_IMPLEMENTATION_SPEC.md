# TARQIX — Master Implementation Specification

- **Product**: TARQIX (*Think. Reason. Execute.*)
- **SDK**: `TarqixKit`
- **Organization**: SidSha InfoTech
- **Repository**: https://github.com/SIDSHA-INFOTECH/TARQIX
- **Platforms**: iOS 17+, macOS 14+ (Swift 6+)
- **Distribution**: Swift Package Manager (SPM-first)
- **Licensing**: `GPL-3.0-only` + optional proprietary commercial dual-licensing

---

## 1. Core Architectural Principles

- **Offline-First**: Default execution (`TarqixConfiguration.offlineFirst`) requires zero network, zero API keys, and zero Apple Intelligence hardware.
- **Provider-Independent**: Route between `TarqixLocal`, `TarqixFoundationModels`, optional `TarqixMLX`, and optional cloud providers (`TarqixGemini`, `TarqixOpenAI`, `TarqixAnthropic`).
- **Host-Controlled Execution**: All state-changing operations must pass through explicitly registered `TarqixTool`s with typed `Codable & Sendable` arguments, `TarqixToolPermissionEvaluator`, and `TarqixToolConfirmationPolicy`.
- **Swift 6 Strict Concurrency**: `Sendable` domain models and `actor`-isolated registries, orchestrators, and stores.
- **No Unnecessary Package Proliferation**: Reuse existing modules (`TarqixCore`, `TarqixTools`, `TarqixHarness`, `TarqixRAG`, `TarqixAgents`, `TarqixKit`).
- **No llama.cpp / GGUF**: Removed per architectural directive; MLX remains optional.

---

## 2. Milestones (M00–M13)

- **M00**: Development ADK (canonical spec, agent instructions, validation scripts)
- **M01**: Repository audit, baseline validation, documentation sync, dual-licensing review
- **M02**: Unified agentic intelligence pipeline, agent definitions, structured planning, context integration, JSON Schema
- **M03**: Model provider improvements, deterministic routing, Foundation Models, optional MLX, cloud providers, structured streaming
- **M04**: Enterprise security, deterministic runtime hooks, permissions, approval gates, credential isolation, data-egress policies
- **M05**: Persistent memory, agentic RAG, embeddings, knowledge management, runtime skills
- **M06**: Execution harness, durable workflows, local specialist agents, supervisor-worker orchestration, recovery
- **M07**: MCP client interoperability, auth, tool/resource discovery, schema validation, remote execution
- **M08**: Observability, audit events, evaluation infrastructure, adversarial testing, performance benchmarks
- **M09**: TARQIX AI reference app, SwiftUI & UIKit examples, voice intelligence, developer diagnostics
- **M10**: Production validation, physical-device testing, CI/CD, DocC, API stability, commercial release readiness
- **M11**: Optional SPM-compatible plugin architecture
- **M12**: A2A client interoperability, remote agent discovery, task delegation, artifacts
- **M13**: Optional enterprise gateway, server-side interoperability, advanced enterprise workflows
