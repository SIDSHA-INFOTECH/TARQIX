# Third-Party Notices

TARQIX incorporates or optionally integrates with the following third-party Swift packages. See [docs/LICENSING_REVIEW.md](docs/LICENSING_REVIEW.md) for the full dependency license audit.

## Root Package (`Package.swift`)
- **SQLiteVecKit** (`https://github.com/carlosypunto/SQLiteVecKit.git`): Provides `SQLiteVecStore` / `sqlite-vec` integration for `TarqixSQLiteVec`.

## Optional Local MLX Package (`Packages/TarqixMLX/Package.swift`)
- **mlx-swift-lm** (`https://github.com/ml-explore/mlx-swift-lm`): Optional on-device MLX LLM/embedding inference.
- **swift-huggingface** (`https://github.com/huggingface/swift-huggingface`): Model asset utilities (used strictly with explicit host-authorized local directories).
- **swift-transformers** (`https://github.com/huggingface/swift-transformers`): Tokenizers and model configuration utilities.
