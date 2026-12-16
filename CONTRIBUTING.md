# Contributing to TARQIX

Thank you for contributing to **TARQIX** (*Think. Reason. Execute.*).

## Engineering Standards
- **Swift 6 Strict Concurrency**: Public types must be `Sendable`; mutable state must be `actor`-isolated.
- **Offline-First**: Default execution must require zero network access, zero API keys, and zero external servers.
- **SPDX Headers**: Every Swift source and test file must include `SPDX-License-Identifier: GPL-3.0-only`.
- **Verification**: Run `./Scripts/ADK/pre-commit-check.sh` and `xcodebuild test -scheme TarqixKit-Package -destination 'platform=macOS'` before submitting changes.

## Contributor License Agreement
Contributions are subject to [CLA.md](CLA.md) (currently a draft pending legal finalization) to preserve dual-licensing readiness while keeping community releases under `GPL-3.0-only`.
