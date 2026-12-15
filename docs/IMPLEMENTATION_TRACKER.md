# TARQIX — Implementation Tracker

> Baseline audited at commit `447c222` on branch `feat/adk-hooks-mcp-a2a-plugins`. Statuses follow the strict evidence scale (`NOT_STARTED`, `IN_PROGRESS`, `IMPLEMENTED`, `INTEGRATED`, `PARTIAL`, `VERIFIED`, `BLOCKED`, `APPROVED_DEFERRED`).

| Milestone | Description | Status | Evidence Level |
|---|---|---|---|
| M00 | Development ADK & Canonical Spec | `PARTIAL` | Canonical spec & basic ADK scripts (`secret-scan.sh`, `pre-commit-check.sh`); full skills/agents/hooks pending |
| M01 | Repo Audit, Baseline Validation, Dual-Licensing Review | `PARTIAL` | Baseline builds & passes tests; licensing review drafted, legal approval pending |
| M02 | Unified Pipeline, Agent Definitions, JSON Schema | `INTEGRATED` | `TarqixAgent` routes unmatched local intents through `TarqixProviderRouter` + RAG/tool declarations; recursive `TarqixJSONSchema` with fractional integer rejection & bounds |
| M03 | Provider Improvements, Routing, Streaming | `PARTIAL` | `TarqixStructuredGenerationProvider`, `TarqixGenerationRequest`/`Response`/`Event`, and policy-aware `TarqixProviderRouter` unit-tested; live cloud/FoundationModels integration pending |
| M04 | Enterprise Security, Runtime Hooks, Egress Policies | `INTEGRATED` | All 13 hook events, `.requireConfirmation`, deadlines, unregister, `TarqixAgentPermissionMode` (`.denyAll`/`.allowlist`/`.allowAll`), and `responseGenerationFailed` mutation preservation tested |
| M05 | Persistent Memory, Agentic RAG, Runtime Skills | `IN_PROGRESS` | `TarqixMemory` & `TarqixRAG` unit-tested; full runtime pipeline & skills pending |
| M06 | Execution Harness, Durable Workflows, Specialists | `IN_PROGRESS` | `TarqixHarness` & `TarqixMutationJournal` unit-tested; specialist orchestration pending |
| M07 | MCP Client Interoperability (JSON-RPC 2.0 HTTP + registry bridge; URLProtocol-tested) | `INTEGRATED` | `TarqixHTTPMCPTransport` preserves `inputSchema`, typed JSON args, `isError`, JSON-RPC ID correlation, SSE, HTTPS enforcement, and `TarqixAgent.registerMCPTools`; live external MCP server test pending |
| M08 | Observability, Evaluations, Benchmarks | `IN_PROGRESS` | `TarqixEvaluations` & synthetic benchmarks exist; full observability & grounded evals pending |
| M09 | TARQIX AI Reference App, Voice, Diagnostics | `PARTIAL` | macOS SwiftUI app builds & runs; physical-device voice & UIKit example pending |
| M10 | Production Validation, CI/CD, DocC, Release | `IN_PROGRESS` | CI workflow exists; DocC, API stability & release gates pending |
| M11 | Optional SPM Plugin Architecture | `INTEGRATED` | `TarqixPluginRegistry` with `TarqixPluginRegistrationContext`, namespace enforcement, rollback on partial failure, disable/uninstall, and SDK/dependency checks unit-tested |
| M12 | A2A Client Interoperability (transport abstraction only) | `PARTIAL` | Transport abstraction & fail-closed defaults; concrete protocol & policy integration pending |
| M13 | Optional Enterprise Gateway | `NOT_STARTED` | Deferred until core SDK gates pass |
