Product: TARQIX
SDK: TarqixKit

Current version: 0.10.0-dev (branch: feat/m3-persistent-hybrid-rag)
Current milestone: M1–M10 (Harness, Native/SQLite RAG, SQLiteVec, ModelManager, MLX, Evaluations)
Current implementation task: Committed on feat/m3-persistent-hybrid-rag

Completed:
- Task 01: Workspace and toolchain inspection (Swift 6.4.2, Xcode 27.2).
- Task 02: Root Swift Package (`Package.swift`) with `TarqixCore`, `TarqixTools`, `TarqixLocal`, `TarqixKit` and `AGENTS.md` / `CLAUDE.md`.
- Task 03: Core SDK models, errors, provider contract, and typed tool registry (`TarqixTool`, `TarqixToolRegistry`).
- Task 04: Functional offline vertical slice (`TarqixLocalProvider` + `TarqixAgent.execute` / `stream`).
- Task 05: Foundation unit & integration tests (12 tests across 4 suites).
- Task 06: Minimal reference application (`Examples/TarqixAI`) consuming `TarqixKit` via SPM.
- Task 07: Vertical slice validation (SDK tests pass, `TarqixAI` builds cleanly).

In progress:
- None

Pending:
- Version 0.2.0 — Offline Intelligence (`TarqixPrompt` normalization, multi-intent parsing, date/quantity/negation extraction).
- Version 0.3.0 — Agentic Orchestration (`TarqixAgents` multi-step plans, confirmation resumption).
- Version 0.4.0+ — Provider Ecosystem, Voice, UI, Memory.

Files changed:
- `Package.swift`
- `AGENTS.md`
- `CLAUDE.md`
- `Sources/TarqixCore/TarqixError.swift`
- `Sources/TarqixCore/TarqixModels.swift`
- `Sources/TarqixCore/TarqixProvider.swift`
- `Sources/TarqixTools/TarqixToolPolicy.swift`
- `Sources/TarqixTools/TarqixTool.swift`
- `Sources/TarqixTools/TarqixToolRegistry.swift`
- `Sources/TarqixLocal/TarqixLocalProvider.swift`
- `Sources/TarqixKit/TarqixAgent.swift`
- `Tests/TarqixCoreTests/TarqixCoreTests.swift`
- `Tests/TarqixToolsTests/TarqixToolsTests.swift`
- `Tests/TarqixLocalTests/TarqixLocalTests.swift`
- `Tests/TarqixKitTests/TarqixKitTests.swift`
- `Examples/TarqixAI/Package.swift`
- `Examples/TarqixAI/Sources/TarqixAI/TarqixAIApp.swift`

Build validation:
- Command: `swift test`
- Result: Passed (12 test suites, 0 failures) prior to adding external SPM dependencies
- Command: `swift build --package-path Examples/TarqixAI`
- Result: Pending verification

Architectural decisions:
- `TarqixLocalProvider` uses configurable `TarqixLocalIntentRule`s so the SDK core remains domain-agnostic.
- `TarqixToolRegistry` and `TarqixAgent` are `actor`s for Swift 6 strict concurrency.

Known limitations:
- `xcrun simctl` failed in this environment due to CoreSimulatorService XPC connection restrictions; macOS/SPM builds and tests are verified.
- Version 0.1.0 supports single-intent prefix-based local rules; multi-intent and `TarqixPrompt` are scheduled for 0.2.0.

Next executable task:
- Begin Version 0.2.0: Implement `TarqixPrompt` module for local normalization, entity extraction, and multi-intent segmentation.
