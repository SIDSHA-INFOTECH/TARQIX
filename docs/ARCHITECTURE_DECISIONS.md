# Architecture decisions

- M6 APPROVED_DEFERRED. Keep existing llama.cpp work and generated artifacts untouched outside the root graph. GGUF metadata remains readable. No v1 runtime or distribution requirement.
- Keep iOS 17 and macOS 14. The optional MLX product moved to Packages/TarqixMLX. Existing MLX clients must add this local package from a checkout and select TarqixMLX there. Use Xcode with Metal and Swift 6.3+ for it. TarqixKit clients retain the root package.
- Pin SQLiteVecKit to 07c446657c25a521ab88475fa1bb899b4d19f5eb and use its extension with system SQLite. Use separate database files for native and vec indexes.
- The host controls scope, model directories, authorization and reconciliation. Remote providers require explicit routing. An ambiguous mutation reservation requires reconciliation before replay.
- The owner confirmed GPL-3.0-only on 2026-12-11. The existing LICENSE remains authoritative. SQLiteVecKit, MLX Swift, MLX Swift LM, EventSource and yyjson carry MIT notices. Retain sqlite-vec dual-license notices and Apache 2.0 notices and applicable Swift exceptions for Swift dependencies including Transformers, Hugging Face, Jinja, ASN1, Collections, Crypto, Numerics and Syntax. Review bundled third-party notices and host copyleft compatibility before commercial use. Qwen3 test weights are separate Apache-2.0 assets.
