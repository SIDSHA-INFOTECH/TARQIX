# TARQIX — Requirement Traceability Matrix

| Requirement | Module(s) | Tests | Status |
|---|---|---|---|
| Core Models & Errors | `TarqixCore` | `TarqixCoreTests` | `VERIFIED` |
| Typed Tool Registry & Permissions | `TarqixTools` | `TarqixToolsTests` | `VERIFIED` |
| Offline Deterministic Intent | `TarqixLocal`, `TarqixPrompt` | `TarqixLocalTests`, `TarqixPromptTests` | `VERIFIED` |
| Multi-Step Orchestration & Confirmation | `TarqixAgents` | `TarqixAgentsTests` | `VERIFIED` |
| Public SDK Facade (`TarqixAgent`) | `TarqixKit` | `TarqixKitTests` | `INTEGRATED` |
| Runtime Harness, Audit Logger & Skills | `TarqixHarness` | `TarqixHarnessTests` | `INTEGRATED` |
| Native & SQLite/FTS5/RRF RAG | `TarqixRAG`, `TarqixSQLiteVec` | `TarqixRAGTests`, `RetrievalBenchmarks` (50k) | `INTEGRATED` |
| Model Lifecycle Manager | `TarqixModelManager` | `TarqixModelManagerTests` | `IMPLEMENTED` |
| Evaluation Metrics & Grounded Checks | `TarqixEvaluations` | `TarqixEvaluationsTests` | `INTEGRATED` |
| Voice Lifecycle & Native Speech | `TarqixVoice` | `TarqixVoiceTests` | `PARTIAL` |
| SwiftUI & UIKit Reference Apps | `TarqixUI`, `Examples/TarqixAI`, `Examples/TarqixUIKit` | `Examples/TarqixAI`, `Examples/TarqixUIKit` builds | `PARTIAL` |
| Agent Definitions & Recursive JSON Schema | `TarqixCore`, `TarqixKit` | `TarqixCoreTests`, `TarqixKitTests` | `INTEGRATED` |
| Runtime Hooks (all 13 events, deadlines, confirmation) | `TarqixHarness`, `TarqixKit` | `TarqixHarnessTests`, `TarqixKitTests` | `INTEGRATED` |
| Runtime Plugins (closed context, rollback, uninstall) | `TarqixKit` (`TarqixPluginRegistry`) | `TarqixKitTests` | `INTEGRATED` |
| MCP Client (JSON-RPC 2.0 HTTP/SSE, schema & typed args; URLProtocol-tested) | `TarqixTools` (`TarqixMCPClient`, `TarqixHTTPMCPTransport`) | `TarqixToolsTests` | `INTEGRATED` |
| A2A Client (HTTP Agent Card, trust, depth bounds; mock-tested) | `TarqixAgents` (`TarqixA2AClient`, `TarqixHTTPA2ATransport`) | `TarqixAgentsTests` | `INTEGRATED` |
