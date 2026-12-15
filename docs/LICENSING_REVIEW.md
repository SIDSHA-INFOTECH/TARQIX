# TARQIX — Dual-Licensing & Dependency Review

- **Community License**: `GPL-3.0-only` (explicitly declared in `LICENSE` and all Swift source headers).
- **Commercial Distribution**: Proprietary commercial licensing requires separate written agreements from **SidSha InfoTech** and contributor CLA/relicensing rights.

## Third-Party Dependency Licenses
| Dependency | Purpose | License | Notes |
|---|---|---|---|
| `mlx-swift` / `mlx-swift-lm` | Optional Apple Silicon inference | MIT | Optional `TarqixMLX` target |
| `swift-huggingface` | HuggingFace client (via `mlx-swift-lm`) | Apache-2.0 | Optional `TarqixMLX` target |
| `swift-transformers` | Tokenizers (via `mlx-swift-lm`) | Apache-2.0 | Optional `TarqixMLX` target |
| `SQLiteVecKit` | Optional `sqlite-vec` store | MIT | Optional `TarqixSQLiteVec` target |
| Apple Frameworks (`NaturalLanguage`, `CoreML`, `Accelerate`, `SQLite3`, `SwiftUI`) | Native OS capabilities | Apple SDK | System-provided |

*Note: Model weights downloaded by host apps (e.g. Qwen, Gemma, Llama) carry their own separate model licenses and must be reviewed independently before commercial redistribution.*
