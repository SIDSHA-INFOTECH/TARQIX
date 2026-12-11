# v1 requirement traceability

Status applies to the whole row. See VALIDATION_REPORT.md for narrower checks.

| Gate | Status | Evidence and outstanding acceptance |
|---|---|---|
| M0 audit and baseline | VERIFIED | Local main b92958e, SwiftPM and Xcode inspected. Historical workflow logs identified the dependency resolution failure. |
| M1 runtime security | VERIFIED | Registry policy, per-plan harness, mutation journal, facade replay, deadline, live events, cancellation and permission revocation tests pass. |
| M2 native RAG | PARTIAL | Shared store, scoped keys, hashing, overlap, identity and cancellation. Verify real language model availability. |
| M3 SQLite and vec | VERIFIED | Real vec0, FTS5, atomic batch, reopen, migration, namespace and hybrid tests pass. Release benchmarks cover 100, 1,000 and 10,000 records. |
| M4 embeddings | VERIFIED | Compiled Core ML lookup and real bge-micro-v2 MLX embedding tests pass with 384 dimensions and normalized vectors. |
| M5 generation | PARTIAL | Metal generation passed explicit arithmetic with measured load and first-token timings. Broader grounded quality remains open. |
| M6 llama.cpp and GGUF | APPROVED_DEFERRED | Excluded from v1. |
| M7 lifecycle and routing | PARTIAL | Registry snapshots, runtime ownership, installer, local-first router and provider adapters. Live cloud and Foundation Models inference remain unverified. |
| M8 agentic RAG and memory | PARTIAL | Authorized file memory and reconciliation. Full pause/resume, token budgeting, skills and specialist coordination pending. |
| M9 reference hosts | PARTIAL | SwiftUI macOS and generic iOS simulator builds passed. Native on-device Speech/AVFoundation target builds and lifecycle contracts pass. Knowledge UI, model UI, UIKit and physical-device validation remain open. |
| M10 evaluation | PARTIAL | Duplicate hits count once while retaining rank slots. Retrieval release benchmarks through 10,000 records pass. 50,000-record, memory and binary-size matrix remains open. |
| M11 release | BLOCKED | Open acceptance gates. |
