# TARQIX working checkpoint — 2026-12-11

Branch: `codex/tarqix-implementation`
Commit: `502d79e` before this documentation follow-up
Base: `main` at `b92958e`

The root package builds and its 59-test suite passes. The reference app builds for macOS and generic iOS Simulator. The optional `Packages/TarqixMLX` package builds with Xcode Metal and has passing real Qwen3 generation and bge-micro-v2 embedding validation.

M6 llama.cpp/GGUF is `APPROVED_DEFERRED` and excluded from v1 acceptance. Existing deferred work remains preserved outside the root dependency graph.

Open gates are physical-device validation, broader grounded-generation evaluation, Foundation Models runtime validation, 50,000-record and memory benchmarks, binary-size measurement, and final third-party distribution review. See `docs/REQUIREMENT_TRACEABILITY.md` and `docs/VALIDATION_REPORT.md`.
