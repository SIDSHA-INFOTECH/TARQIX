# TARQIX — Features & Roadmap

## Available in v0.11.0-dev (ADK, Unified Facade, Security, Plugins, MCP & A2A)
- **Development ADK**: Canonical spec (`MASTER_IMPLEMENTATION_SPEC.md`), tracker, traceability matrix, licensing review, `.agents/skills/` (5 skills), `.agents/agents/` (5 specialist definitions), and deterministic `Scripts/ADK/` validation scripts (`session-init.sh`, `secret-scan.sh`, `architecture-boundary-check.sh`, `pre-commit-check.sh`).
- **Unified `TarqixKit` Facade**: `import TarqixKit` exports `TarqixRAG`, `TarqixModelManager`, `TarqixMemory`, and `TarqixHarness`, exposing `agent.rag`, `agent.models`, `agent.memory`, `agent.hooks`, and `TarqixProviderRouter` fallback planning in `TarqixAgent`.
- **Runtime Hooks, Security Profiles, State & Agent Definitions**: `TarqixHookRegistry` (all 13 events, `.requireConfirmation`, priority, deadlines, `unregister`) enforced across `TarqixAgent` & `TarqixOrchestrator`; `TarqixSecurityProfile` (`development`, `offlineFirst`, `enterprise`, `restricted`, `custom`); `TarqixExecutionState.responseFailed` / `TarqixError.responseGenerationFailed` preserving completed mutations; `TarqixAgentPermissionMode` (`.denyAll` default, `.allowlist`, `.allowAll`); and recursive `TarqixJSONSchema` (nested objects, `items`, `enum`, numeric/string bounds, fractional integer rejection).
- **Runtime Skills & Specialist Supervisor**: Host-approved `TarqixSkillRegistry` (versioning, dependencies, activation/deactivation) and `TarqixAgentSupervisor` (bounded `maxDelegationDepth` and cycle detection).
- **Structured Provider Ecosystem (`TarqixCore`)**: `TarqixStructuredGenerationProvider`, `TarqixGenerationRequest`, `TarqixGenerationResponse`, `TarqixGenerationEvent`, `TarqixToolDeclaration`, `TarqixToolCall`, and policy-aware `TarqixProviderRouter`.
- **Transactional Plugins (`TarqixPluginRegistry`)**: Host-approved, namespace-isolated registration via `TarqixPluginRegistrationContext` with rollback on partial failure, SDK/dependency validation, `disable`, and `uninstall`.
- **MCP & A2A Interoperability**: `TarqixMCPClient` + `TarqixHTTPMCPTransport` (JSON-RPC 2.0 `initialize`/`notifications/initialized`/`tools/list`/`tools/call`, `inputSchema` retention, typed `TarqixJSONValue` args, `isError`, ID correlation, SSE, HTTPS enforcement, `TarqixAgent.registerMCPTools`, `URLProtocol`-tested) and `TarqixA2AClient` + `TarqixHTTPA2ATransport` (Agent Card discovery, `tasks/send`/`get`/`cancel`, trust registry, depth limits, HTTPS enforcement, and remote delegation hooks).
- **Observability & Evaluations (`TarqixHarness`, `TarqixEvaluations`)**: `TarqixAuditLogger` (`agent.audit`) with automatic sensitive-key redaction, bounded ring buffer, `os.Logger`, and redacted JSON export; `TarqixEvaluationMetrics.evaluateActions` with `TarqixEvalThresholds`.
- **Reference Apps (`Examples/TarqixAI`, `Examples/TarqixUIKit`)**: 5 host tools (`create_task`, `complete_task`, `delete_task`, `list_tasks`, `create_note`), Voice STT (`TarqixNativeSpeech` + embedded `Info.plist`), automatic local RAG fallback in Chat, live audit timeline & redacted JSON export in **Inspector**, **Knowledge / Models** tabs, and a UIKit `TarqixUIKitViewController` integration example.

## Current implementation on `codex/tarqix-implementation`
- **Runtime Agent Harness (`TarqixHarness`)**: `TarqixHarnessEngine`, `TarqixHarnessBudget`, `TarqixHarnessDecision`, and repeated-action loop detection.
- **Native & Persistent RAG (`TarqixRAG`)**: `TarqixRAGEngine`, `TarqixNaturalLanguageEmbeddingProvider`, `TarqixCoreMLEmbeddingProvider`, `TarqixInMemoryVectorStore` (Accelerate `vDSP`), and `TarqixSQLiteVectorStore` (SQLite + FTS5 + RRF hybrid search).
- **Model Lifecycle (`TarqixModelManager`)**: `TarqixModelDescriptor`, `TarqixModelFormat`, and bounded loaded-model cache.
- **External SPM Dependencies**: `SQLiteVecKit` is pinned in the root package. `mlx-swift-lm` is consumed by the optional `Packages/TarqixMLX` package. llama.cpp remains deferred.

## Available in v0.7.0 (Memory & Context)
- **Replaceable Memory (`TarqixMemory`)**: `TarqixMemoryStore` protocol, `TarqixRetentionPolicy`, and `TarqixInMemoryStore` (`actor`) with multi-session isolation, trimming, export, and deletion.

## Available in v0.6.0 (Premium UI)
- **SwiftUI SDK (`TarqixUI`)**: Configurable `TarqixTheme`, `TarqixOrbView`, `TarqixProviderStatusView`, and `TarqixExecutionCard` consumed by `Examples/TarqixAI`.

## Available in v0.5.0 (Voice Intelligence)
- **Voice Lifecycle (`TarqixVoice`)**: `TarqixVoiceController` (`actor`), replaceable `TarqixSpeechRecognizer` & `TarqixSpeechSynthesizer` protocols, concurrent session prevention, and cancellation.

## Available in v0.4.0 (Provider Ecosystem)
- **Optional Provider Adapters**: `TarqixFoundationModels` (availability-aware on-device), `TarqixGemini`, `TarqixOpenAI`, and `TarqixAnthropic` with injectable API key providers and no mandatory cloud dependencies.

## Available in v0.3.0 (Agentic Orchestration)
- **Multi-Step Execution Plans**: `TarqixExecutionPlan` & `TarqixExecutionStep` via `TarqixOrchestrator` (`actor`).
- **Human-in-the-Loop Confirmation**: Confirmation pauses (`TarqixError.confirmationRequired`) and `confirmAndResume(planID:)` with expiry checks.
- **End-to-End Multi-Intent Pipeline**: `TarqixAgent` refines input with `TarqixPromptRefiner` and executes plans via `TarqixOrchestrator`.

## Available in v0.2.0 (Offline Intelligence)
- **Local Prompt Refinement (`TarqixPrompt`)**: Whitespace normalization, configurable domain vocabulary, multi-intent segmentation, negation preservation, relative date/time extraction, quantity extraction, and ambiguity detection.

## Available in v0.1.0 (SDK Foundation)
- **Modular SPM Architecture**: `TarqixCore`, `TarqixTools`, `TarqixLocal`, `TarqixKit`.
- **Swift 6 Strict Concurrency**: `Sendable` models and `actor`-isolated state.
- **Offline-First Execution**: Deterministic local intent recognition with zero network or API key requirements.
- **Typed Tool Registry**: `Codable & Sendable` input/output tools, duplicate registration protection, required argument validation, and host-controlled permission evaluators.
- **Streaming Lifecycle Events**: `AsyncThrowingStream<TarqixExecutionEvent, Error>` via `agent.stream(_:)`.
- **Reference App (`Examples/TarqixAI`)**: Standalone SwiftUI app with TARQIX branding, animated intelligence orb, chat UI, tool execution card, and persistent task list.

## Planned Milestones
- **v0.2.0 — Offline Intelligence**: `TarqixPrompt` normalization, entity/date/quantity/negation extraction, multi-intent segmentation.
- **v0.3.0 — Agentic Orchestration**: `TarqixAgents` multi-step execution plans, dependent/parallel steps, confirmation & resumption.
- **v0.4.0 — Provider Ecosystem**: Apple Foundation Models, Gemini, OpenAI, Anthropic, and capability-based routing.
- **v0.5.0 — Voice Intelligence**: `TarqixVoice` speech-to-text, text-to-speech, and audio lifecycle management.
- **v0.6.0 — Premium UI & Studio**: `TarqixUI` reusable components and TARQIX Studio developer playground.
- **v0.7.0 — Memory & Context**: `TarqixMemory` replaceable session persistence and retention policies.
- **v0.9.0 / v1.0.0 — Release Candidate & Stable SDK**: Security audit, performance benchmarks, DocC, and commercial distribution readiness.
