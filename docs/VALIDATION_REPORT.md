# TARQIX validation report — 2026-12-11

## Environment

- Swift 6.4.2
- Xcode 27.2 (27B52)
- arm64 macOS development host
- iOS Simulator SDK available

## Baseline and CI

The unchanged `main` commit `b92958e` built successfully in an isolated checkout. Historical GitHub run `48634041274` failed during dependency resolution on Swift 6.1.2 because `mlx-swift-lm` 3.32.3 requires Swift tools 6.2.0. This was a dependency/toolchain mismatch, not a SHA-1 versus SHA-256 repository issue. The root package now excludes MLX and CI uses standard `actions/checkout@v4` with `swift test`.

## Build and tests

- Root `swift build`: passed.
- Root `swift test`: 59 tests passed.
- `TarqixVoice` target: passed under Swift 6 strict concurrency.
- `swift build --package-path Examples/TarqixAI`: passed.
- Generic iOS Simulator reference-app build: passed.
- Separate `Packages/TarqixMLX` Xcode Metal build: passed.

## Security and runtime coverage

Confirmation enforcement, permission revocation between steps, local-only external-mutation denial, cancellation, durable recovery, live execution events, mutation journaling, namespace isolation, scoped deletion, source validation, and duplicate-mutation protection passed their focused tests.

## Retrieval and storage

Real sqlite-vec, FTS5, atomic replacement, reopen, migration, metadata filtering, namespace collision, hybrid ranking, and stale-deletion tests passed.

Release benchmark results use synthetic 64-dimensional vectors on this development Mac.

| Backend | Records | Indexing rate | Retrieval p50 | Retrieval p95 |
|---|---:|---:|---:|---:|
| Native SQLite | 100 | 43,419 docs/s | 0.168 ms | 0.218 ms |
| sqlite-vec | 100 | 27,662 docs/s | 0.235 ms | 0.266 ms |
| Native SQLite | 1,000 | 67,648 docs/s | 1.948 ms | 2.478 ms |
| sqlite-vec | 1,000 | 50,070 docs/s | 4.016 ms | 4.714 ms |
| Native SQLite | 10,000 | 59,355 docs/s | 22.534 ms | 23.895 ms |
| sqlite-vec | 10,000 | 47,433 docs/s | 51.293 ms | 60.395 ms |

NaturalLanguage embedding measured p50 3.711 ms and p95 4.006 ms per embedding. Accelerate vector lookup measured p50 0.232 ms and p95 0.248 ms for the 100-document probe.

## MLX and Core ML

The optional MLX package uses explicit local model directories and never downloads assets. Qwen3-0.6B-4bit generation passed an explicit arithmetic prompt. The warm run loaded in 0.654 seconds, produced its first chunk in 0.398 seconds, and generated 14 tokens in 0.217 seconds. Output formatting remains model-dependent.

The authorized TaylorAI/bge-micro-v2 asset was verified at 34,785,664 bytes with 384 dimensions. Its real embedding test passed with distinct normalized vectors through the built Metal XCTest bundle. The compiled Core ML lookup test also passed.

## Known open gates

- Physical-device validation is unavailable in this environment.
- Broader grounded-generation quality and cloud-provider integration remain unverified.
- 50,000-record, memory, and binary-size benchmarks remain open.
- Foundation Models runtime validation requires compatible hardware and OS support.
- llama.cpp/GGUF is `APPROVED_DEFERRED` and excluded from v1 acceptance.
- Third-party notices and host distribution compatibility require final release review.

---

## Feature Branch Gap-Closure Validation (`feat/adk-hooks-mcp-a2a-plugins`)

- **Baseline Commit**: `bc36c5b`
- **Root Test Suite (`xcodebuild test -scheme TarqixKit-Package -destination 'platform=macOS'`)**: `** TEST SUCCEEDED **` (exit code 0), including Stage 1 & Stage 2 regression tests for structured `TarqixJSONValue` args/schemas end-to-end, malformed provider tool-call rejection, restricted `toolRegistry`, RAG namespace/tenant isolation, verified tool responses, stream deduplication, A2A state/auth hardening, MCP `protocolVersion` check, plugin context closure, OTLP span export, and grounded/zero-sample evaluation metrics.
- **Reference Apps (`swift build --package-path Examples/TarqixAI` & `swift build --package-path Examples/TarqixUIKit`)**: `Build complete!` (exit code 0).
- **iOS Simulator SDK UIKit Build (`cd Examples/TarqixUIKit && xcodebuild build -scheme TarqixUIKit -destination 'generic/platform=iOS Simulator'`)**: `** BUILD SUCCEEDED **` (`iPhoneSimulator27.2.sdk`, `arm64` + `x86_64`, exit code 0).
- **ADK Pre-Commit (`./Scripts/ADK/pre-commit-check.sh`)**: Passed (0 secret findings, architecture boundary checks passed, SPDX header check passed).
- **50,000-Record Release Benchmark (`TARQIX_BENCHMARK=1 swift test -c release --filter retrievalBenchmarks`, 64-dim synthetic vectors on arm64 macOS)**:
  - `Native SQLite` (50,000 docs): `71,711 docs/s`, `30,871,552 bytes`, `p50 = 136.383 ms`, `p95 = 149.492 ms`
  - `sqlite-vec` (50,000 docs): `27,763 docs/s`, `31,404,032 bytes`, `p50 = 294.269 ms`, `p95 = 333.910 ms`
  - `NaturalLanguage` embedding (`dim=512`, `n=100`): `p50 = 3.171 ms`, `p95 = 3.427 ms` (`185.29 docs/s`); `Accelerate` probe: `p50 = 0.199 ms`, `p95 = 0.207 ms`
