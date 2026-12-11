# Integrated results — 2026-12-11

## CI root cause

GitHub run 48634041274 fetched commit `b92958e` on a macOS 15 arm64 runner with Swift 6.1.2. Dependency resolution stopped before compilation because the root package requested `mlx-swift-lm` 3.32.3, whose package tools version is 6.2.0. The failure was dependency/toolchain incompatibility, not a SHA-1 versus SHA-256 repository object-format issue. The current working tree removes MLX from the root package and provides `Packages/TarqixMLX`, keeping the root package consumable by the CI toolchain.

- Unmodified baseline 34 passing tests. Integrated swift build and swift test passed with 51 tests, including direct destructive confirmation, scoped extractive answers, real vec0 and compiled Core ML lookup. git diff --check passed.
- Final continuation build and test pass with 59 root tests. The TarqixVoice target also builds cleanly after actor-isolating native Speech/AVFoundation callbacks.
- Release retrieval benchmark passed at 100, 1,000 and 10,000 records. At 10,000 records, native SQLite indexed 59,355 docs/s with p50 22.534 ms and p95 23.895 ms retrieval, while sqlite-vec indexed 47,433 docs/s with p50 51.293 ms and p95 60.395 ms. These are synthetic 64-dimensional vectors on this development Mac.
- macOS example and generic iOS Simulator example built. No physical-device test. Xcode built the separate TarqixMLX scheme.
- Real local Qwen3 inference on arm64 macOS. First prompt asking for the number after 41 produced six tokens and failed the 42 check. An explicit 41 + 1 prompt produced the correct equation with an empty thinking tag and additional formatting. The assertion checks for 42, so exact formatting and the first prompt remain unresolved. Second run load 0.654 s, first chunk 0.398 s after loading, 14 tokens in 0.217 s of reported generation. Single warm development run only. No live cloud inference.
- Real bge-micro-v2 MLX embedding validation passed through the built Metal XCTest bundle. The verified safetensors asset is 34,785,664 bytes, 384 dimensions, and the test confirmed two distinct normalized vectors. Direct SwiftPM execution was not used for this result because its standalone runner lacked the Xcode-built Metal library.
- Temporary logs under /private/tmp/tqx include test6, sim, metal, real and real2. Retain these distinctions when resuming.

# Validation — 2026-12-11

Apple Swift 6.4.2, Xcode 27.2 (27B52), arm64 macOS. Original checkout clean on main b92958e. No repository Antigravity workflow or implementation plan found. Inspected the stale status, package graph, sources, examples, tests and CI. Swift package describe and dump-package succeeded with compiler cache access. Simulator inventory and TarqixKit-Package destinations included iPhones and iPads.

An initial build overlapped source relocation and was discarded as baseline evidence. An isolated git archive of b92958e built successfully (615.17 s). GitHub run 48634041274 failed with cancelled job 149465413510, no step list and HTTP 404 BlobNotFound for logs. No proven CI root cause. No remote rerun.

After isolation, swift build succeeded (90.18 s) and swift build --package-path Examples/TarqixAI succeeded (191.09 s). These are incremental development timings under concurrent load. Swift 6 diagnostics led to actor-local Core ML prediction and a completion-handler redirect delegate after a compiler crash lowering the async delegate. Focused storage tests passed 9/9 including vec0 operations and namespace isolation. Initial integrated provider fixtures failed to compile due to internal visibility, corrected to package access.

Authorized MLX test asset mlx-community/Qwen3-0.6B-4bit revision 73e3e38d981303bc594367cd910ea6eb48349da8. Checked sizes, Git blob IDs and LFS SHA-256. Weights 335450584 bytes. No release size or device performance claim.

# Validation Report (v0.9.0)

## Environment
- **Swift**: 6.4.2 (`swiftlang-6.4.2.1.9`)
- **Xcode**: 27.2 (`27B52`)
- **Platform**: `arm64-apple-macosx`

## Automated Test Results (`swift test`)
- **TarqixCoreTests**: 2 passed, 0 failed
- **TarqixToolsTests**: 5 passed, 0 failed
- **TarqixLocalTests**: 2 passed, 0 failed
- **TarqixPromptTests**: 4 passed, 0 failed
- **TarqixAgentsTests**: 2 passed, 0 failed
- **TarqixProviderTests**: 3 passed, 0 failed
- **TarqixVoiceTests**: 3 passed, 0 failed
- **TarqixMemoryTests**: 2 passed, 0 failed
- **TarqixKitTests**: 3 passed, 0 failed
- **Total**: **26 passed, 0 failed**

## Reference App Build (`swift build --package-path Examples/TarqixAI`)
- **Result**: Passed
