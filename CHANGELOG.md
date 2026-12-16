# Changelog

All notable changes to **TARQIX / TarqixKit** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.11.0-dev] - 2026-12-15 (branch: feat/adk-hooks-mcp-a2a-plugins)

### Added
- **Development ADK**: `docs/MASTER_IMPLEMENTATION_SPEC.md`, `GEMINI.md`, `docs/IMPLEMENTATION_TRACKER.md`, `docs/REQUIREMENT_TRACEABILITY.md`, `docs/ROADMAP.md`, `docs/LICENSING_REVIEW.md`, `.agents/skills/` (5 skills), `.agents/agents/` (5 specialist definitions), and `Scripts/ADK/` (`session-init.sh`, `secret-scan.sh`, `architecture-boundary-check.sh`, `pre-commit-check.sh`).
- **Observability, Evaluations & Licensing**: Added `TarqixAuditLogger` (`TarqixHarness`, wired into `TarqixAgent.audit` and `Examples/TarqixAI` Inspector with redacted JSON export), `TarqixEvaluationMetrics.evaluateActions` (`TarqixEvaluations`), `Examples/TarqixUIKit/TarqixUIKitViewController.swift`, and Phase 15 dual-licensing/CLA drafts (`LICENSING.md`, `COMMERCIAL_LICENSING.md`, `CONTRIBUTING.md`, `CLA.md`, `THIRD_PARTY_NOTICES.md`).
- **Agent Definitions & Hooks**: `TarqixAgentDefinition`, `TarqixJSONSchema` (`TarqixCore`), and `TarqixHookRegistry` / `TarqixRuntimeHook` (`TarqixHarness`).
- **Runtime Plugins (`TarqixKit`)**: `TarqixPluginManifest`, `TarqixPlugin`, and `TarqixPluginRegistry` with host approval and namespace isolation.
- **MCP & A2A Clients**: `TarqixMCPClient` (`TarqixTools`) and `TarqixA2AClient` (`TarqixAgents`) gated by host permission policies.
- **Licensing**: Standardized `GPL-3.0-only` SPDX headers with `{FileName}` across all Swift files.
- **Unified `TarqixKit` Facade**: `import TarqixKit` now exports `TarqixRAG`, `TarqixModelManager`, `TarqixMemory`, and `TarqixHarness`, exposing `agent.rag`, `agent.models`, `agent.memory`, and `agent.hooks` on `TarqixAgent`.
- **`TarqixLocal`**: Added exact zero-argument command matching (e.g. `"list tasks"`, `"show tasks"`).
- **`Examples/TarqixAI`**: Added 5 host tools (`create_task`, `complete_task`, `delete_task`, `list_tasks`, `create_note`), Voice STT (`TarqixNativeSpeech` + embedded `Info.plist`), automatic local RAG fallback in Chat, and Inspector/Knowledge/Models tabs.
- **Security & Runtime Hardening**: Wired `TarqixHookRegistry` across `TarqixAgent` & `TarqixOrchestrator` (all 13 lifecycle events, `.requireConfirmation`, deadlines, `unregister`); added `TarqixAgentPermissionMode` (`.denyAll`/`.allowlist`/`.allowAll`); preserved completed mutations on `beforeResponse` failure via `TarqixError.responseGenerationFailed`; upgraded `TarqixPluginRegistry` with `TarqixPluginRegistrationContext`, rollback, `disable`, and `uninstall`.
- **Unified Intelligence, Recursive Schemas & MCP**: Integrated `TarqixProviderRouter` + `TarqixStructuredGenerationProvider` + RAG context fallback into `TarqixAgent`; upgraded `TarqixJSONSchema` to recursive validation (nested objects, `items`, `enum`, bounds, fractional integer rejection); hardened `TarqixHTTPMCPTransport` (`inputSchema` retention, typed `TarqixJSONValue` args, `isError`, ID correlation, SSE, `Mcp-Session-Id`, HTTPS enforcement, `TarqixAgent.registerMCPTools`).

## [0.10.0-dev] - 2026-12-11 (branch: codex/tarqix-implementation)

### Added
- **`TarqixHarness`**: `TarqixHarnessEngine`, `TarqixHarnessBudget`, `TarqixHarnessDecision`, `TarqixContextManager`, and `TarqixSkill`.
- **`TarqixRAG`**: `TarqixRAGEngine`, `TarqixNaturalLanguageEmbeddingProvider`, `TarqixCoreMLEmbeddingProvider`, `TarqixInMemoryVectorStore` (Accelerate `vDSP`), and `TarqixSQLiteVectorStore` (SQLite + FTS5 + RRF hybrid search).
- **`TarqixSQLiteVec`**: `TarqixSQLiteVecStore` backed by `SQLiteVecStore` (`SQLiteVecKit`).
- **`TarqixModelManager`**: `TarqixModelDescriptor`, `TarqixModelFormat`, and bounded loaded-model cache.
- **`TarqixMLX`**: Optional standalone package in `Packages/TarqixMLX`, with local-only MLX generation and embedding providers backed by `mlx-swift-lm` and `swift-transformers`.
- **`TarqixEvaluations`**: `TarqixEvaluationMetrics` (Recall@K, Precision@K, MRR) and `TarqixRetrievalEvalCase`.
- **Runtime security**: confirmation enforcement in the harness, mutation journaling with host reconciliation, scoped namespace persistence, cancellation, live execution events, and permission-revocation coverage.
- **Native integrations**: Core ML tensor validation, on-device Speech/AVFoundation service, durable file memory, model lifecycle management, and real sqlite-vec storage.
- **CI**: standard `actions/checkout@v4` and root-package testing without the Swift 6.1.2-incompatible MLX dependency graph.

### Validation
- Root build and 59 Swift tests pass on Swift 6.4.2 and Xcode 27.2.
- Reference app builds for macOS and generic iOS Simulator.
- Real Qwen3 MLX generation and bge-micro-v2 MLX embeddings pass through the Xcode Metal test bundle.
- Retrieval benchmarks cover 100, 1,000 and 10,000 synthetic records.
- llama.cpp/GGUF remains `APPROVED_DEFERRED` for v1.

## [0.9.0] - 2026-12-09

### Added
- **CI/CD**: `.github/workflows/ci.yml` for automated `swift test` and `Examples/TarqixAI` builds.
- **Release & Security Docs**: `SECURITY.md`, `docs/INTEGRATION_GUIDE.md`, `docs/KNOWN_LIMITATIONS.md`, and `docs/VALIDATION_REPORT.md`.

## [0.8.0] - 2026-12-09

### Added
- **Documentation & Diagrams**: Full integration guide and end-to-end demonstrations in `README.md` and `docs/INTEGRATION_GUIDE.md` with Mermaid architecture and execution flow diagrams.

## [0.7.0] - 2026-12-09

### Added
- **`TarqixMemory`**: `TarqixMemoryRole`, `TarqixMemoryEntry`, `TarqixRetentionPolicy`, `TarqixMemoryStore` protocol, and `TarqixInMemoryStore` (`actor`) supporting session isolation, context trimming, JSON export, and deletion.
- **Tests**: Added `TarqixMemoryTests` (26 total passing tests across 9 suites).

## [0.6.0] - 2026-12-09

### Added
- **`TarqixUI`**: Optional SwiftUI module with `TarqixTheme`, `TarqixOrbView`, `TarqixProviderStatusView`, and `TarqixExecutionCard`.
- **`Examples/TarqixAI`**: Updated reference SwiftUI application to use `TarqixUI` components.

## [0.5.0] - 2026-12-09

### Added
- **`TarqixVoice`**: `TarqixVoiceState`, `TarqixVoiceError`, `TarqixSpeechRecognizer`, `TarqixSpeechSynthesizer`, and `TarqixVoiceController` (`actor`) for safe voice lifecycle management, concurrent session prevention, and cancellation.
- **Tests**: Added `TarqixVoiceTests` (24 total passing tests across 8 suites).

## [0.4.0] - 2026-12-09

### Added
- **Optional Provider Modules**:
  - `TarqixFoundationModels`: Availability-aware Apple on-device Foundation Models adapter (`TarqixFoundationModelProvider`).
  - `TarqixGemini`: Configurable Google Gemini adapter (`TarqixGeminiProvider`).
  - `TarqixOpenAI`: Configurable OpenAI adapter (`TarqixOpenAIProvider`).
  - `TarqixAnthropic`: Configurable Anthropic Claude adapter (`TarqixAnthropicProvider`).
- **Tests**: Added `TarqixProviderTests` (21 total passing tests across 7 suites).

## [0.3.0] - 2026-12-09

### Added
- **`TarqixAgents`**: `TarqixExecutionStep`, `TarqixExecutionPlan`, `TarqixConfirmationRequest`, and `TarqixOrchestrator` (`actor`) for bounded multi-step execution, confirmation pauses, and `confirmAndResume(planID:)`.
- **`TarqixKit` Integration**: Wired `TarqixPromptRefiner` and `TarqixOrchestrator` into `TarqixAgent.execute` for single- and multi-intent orchestration.
- **Tests**: Added `TarqixAgentsTests` (18 total passing tests across 6 suites).

## [0.2.0] - 2026-12-09

### Added
- **`TarqixPrompt`**: `TarqixPromptContext` (injectable locale, calendar, timezone, clock, vocabulary), `TarqixPromptSegment`, `TarqixPromptResult`, and `TarqixPromptRefiner` for offline normalization, multi-intent segmentation, negation detection, date/time extraction, quantity extraction, and ambiguity detection.
- **Tests**: Added `TarqixPromptTests`.

## [0.1.0] - 2026-12-09

### Added
- **Root Swift Package (`Package.swift`)** with Swift 6 (`ApproachableConcurrency`), iOS 17+, and macOS 14+ support.
- **`TarqixCore`**: `TarqixError`, `TarqixExecutionState`, `TarqixRoutingPolicy`, `TarqixConfiguration`, `TarqixIntent`, `TarqixRequest`, `TarqixToolCallResult`, `TarqixResponse`, `TarqixExecutionEvent`, and `TarqixProvider`.
- **`TarqixTools`**: `TarqixTool<Input, Output>`, `TarqixAnyTool`, `TarqixToolRegistry` (`actor`), `TarqixToolSideEffect`, `TarqixToolConfirmationPolicy`, and `TarqixToolPermissionEvaluator`.
- **`TarqixLocal`**: `TarqixLocalProvider` (`actor`) and configurable `TarqixLocalIntentRule`s for deterministic offline-first intent recognition.
- **`TarqixKit`**: `TarqixAgent` (`actor`) public facade supporting `register`, `registerIntentRule`, `execute`, and `stream`.
- **`Examples/TarqixAI`**: Standalone SwiftUI reference application consuming `TarqixKit` via SPM.
- **Automated Tests**: 12 Swift Testing tests across `TarqixCoreTests`, `TarqixToolsTests`, `TarqixLocalTests`, and `TarqixKitTests`.
- **Licensing & Branding**: GPL-3.0-only headers, TARQIX logo SVG, and brand artwork.
