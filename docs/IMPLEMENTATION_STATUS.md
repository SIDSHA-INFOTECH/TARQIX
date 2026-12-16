# TARQIX working checkpoint — 2026-12-17

Branch: `feat/adk-hooks-mcp-a2a-plugins`
Commit: `32e9d1e` (plus doc sync)
Base: `main`

The root `TarqixKit` package builds and passes all macOS `xcodebuild test` suites. Both reference examples (`Examples/TarqixAI` and `Examples/TarqixUIKit`) build cleanly, `xcodebuild docbuild` succeeds, `./Scripts/ADK/pre-commit-check.sh` passes, and the 50,000-record synthetic RAG benchmark is completed and recorded in `docs/VALIDATION_REPORT.md`.

`llama.cpp`/GGUF remains `APPROVED_DEFERRED` and excluded from v1 acceptance. `Packages/TarqixMLX` remains optional outside the root dependency graph.

Open external gates are physical iOS/macOS device validation (Voice STT/TTS & Apple Foundation Models), live external MCP/A2A server interoperability, live paid cloud-provider runs, memory/binary-size profiling on device, and legal counsel sign-off on `COMMERCIAL_LICENSING.md` / `CLA.md`. See `docs/REQUIREMENT_TRACEABILITY.md`, `docs/IMPLEMENTATION_TRACKER.md`, `docs/LICENSING_APPROVAL_CHECKLIST.md`, and `docs/VALIDATION_REPORT.md`.
