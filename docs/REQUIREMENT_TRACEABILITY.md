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
| Voice Lifecycle | `TarqixVoice` | `TarqixVoiceTests` | `PARTIAL` |
| SwiftUI Components | `TarqixUI` | `Examples/TarqixAI` | `IMPLEMENTED` |
| Runtime Hooks & Agent Definitions | `TarqixHarness`, `TarqixCore` | `TarqixHarnessTests` | `VERIFIED` |
| Runtime Plugins | `TarqixKit` (`TarqixPluginRegistry`) | `TarqixKitTests` | `VERIFIED` |
| MCP & A2A Clients | `TarqixTools` (`TarqixMCPClient`), `TarqixAgents` (`TarqixA2AClient`) | `TarqixToolsTests`, `TarqixAgentsTests` | `VERIFIED` |
