# TARQIX — Requirement Traceability Matrix

| Requirement | Module(s) | Tests | Status |
|---|---|---|---|
| Core Models & Errors | `TarqixCore` | `TarqixCoreTests` | `VERIFIED` |
| Typed Tool Registry & Permissions | `TarqixTools` | `TarqixToolsTests` | `VERIFIED` |
| Offline Deterministic Intent | `TarqixLocal`, `TarqixPrompt` | `TarqixLocalTests`, `TarqixPromptTests` | `VERIFIED` |
| Multi-Step Orchestration & Confirmation | `TarqixAgents` | `TarqixAgentsTests` | `VERIFIED` |
| Public SDK Facade (`TarqixAgent`) | `TarqixKit` | `TarqixKitTests` | `VERIFIED` |
| Runtime Harness & Context Manager | `TarqixHarness` | `TarqixHarnessTests` | `IMPLEMENTED` |
| Native & SQLite/FTS5/RRF RAG | `TarqixRAG`, `TarqixSQLiteVec` | `TarqixRAGTests` | `IMPLEMENTED` |
| Model Lifecycle Manager | `TarqixModelManager` | `TarqixModelManagerTests` | `IMPLEMENTED` |
| Evaluation Metrics | `TarqixEvaluations` | `TarqixEvaluationsTests` | `IMPLEMENTED` |
| Voice Lifecycle & Native Speech | `TarqixVoice` | `TarqixVoiceTests` | `PARTIAL` |
| SwiftUI Components & Reference App | `TarqixUI`, `Examples/TarqixAI` | `Examples/TarqixAI` build | `VERIFIED` |
| Agent Definitions & JSON Schema Validation | `TarqixCore`, `TarqixKit` | `TarqixCoreTests`, `TarqixKitTests` | `VERIFIED` |
| Runtime Hooks (enforced in `TarqixAgent` & `TarqixOrchestrator`) | `TarqixHarness`, `TarqixKit` | `TarqixHarnessTests`, `TarqixKitTests` | `VERIFIED` |
| Runtime Plugins (reentrancy-safe, host-approved) | `TarqixKit` (`TarqixPluginRegistry`) | `TarqixKitTests` | `VERIFIED` |
| MCP Client (JSON-RPC 2.0 HTTP + registry bridge; URLProtocol-tested) | `TarqixTools` (`TarqixMCPClient`, `TarqixHTTPMCPTransport`) | `TarqixToolsTests` | `IMPLEMENTED` |
| A2A Client (transport abstraction; mock-tested) | `TarqixAgents` (`TarqixA2AClient`) | `TarqixAgentsTests` | `PARTIAL` |
