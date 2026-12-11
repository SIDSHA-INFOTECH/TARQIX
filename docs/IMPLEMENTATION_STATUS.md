# TARQIX working checkpoint — 2026-12-11

Base main b92958e. Uncommitted continuation in this checkout. The prior 0.1 prompt checkpoint was obsolete. Follow IMPLEMENTATION_PLAN.md and REQUIREMENT_TRACEABILITY.md. No release operations authorized.

M6 APPROVED_DEFERRED. Existing ignored llama.cpp work preserved. No root dependency.
Next run swift build and swift test, check integration diagnostics, then validate the separate MLX package with Xcode. Authorized test model only in /private/tmp/tqx/qwen. Do not download further assets without approval.

Integrated checks passed on macOS with 51 root tests. The simulator example and separate Metal package built. Model assets remain outside source control. First real generation produced six tokens but failed the expected-answer assertion. Review VALIDATION_REPORT.md for the subsequent run. Continue with runtime recovery and model validation before release.
Follow-up Metal test passed explicit arithmetic with extra formatting. Real MLX embeddings remain unverified.

Latest continuation: native on-device Speech/AVFoundation target builds under Swift 6 strict concurrency. Durable recovery, live events, cancellation, local-only policy, permission revocation and confirmation tests pass. TaylorAI/bge-micro-v2 was downloaded only to temporary storage after authorization, with its 34,785,664-byte safetensors file verified against the pinned SHA-256. The built Metal XCTest bundle completed its four-test run with the real embedding test enabled and passing. Release retrieval benchmarks passed through 10,000 records. The final root build and test suite pass with 59 tests. CI now uses standard actions/checkout@v4 and reports the repository SHA-1 object format. The historical CI failure was traced to Swift 6.1.2 resolving mlx-swift-lm 3.32.3, which requires tools version 6.2.0.
