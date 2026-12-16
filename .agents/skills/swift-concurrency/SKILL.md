---
name: swift-concurrency
description: Enforce Swift 6 strict concurrency across TarqixKit modules.
---
# Swift 6 Concurrency Skill
- **Purpose**: Guarantee zero data races under Swift 6 strict concurrency.
- **Activation**: Any edit to `Sources/` or `Tests/`.
- **Required Context**: `AGENTS.md`, `Package.swift`, `docs/MASTER_IMPLEMENTATION_SPEC.md`.
- **Workflow**: Use `Sendable` value types for public models; isolate shared mutable state in `actor`s; avoid `@unchecked Sendable` and `Task.detached` unless justified.
- **Constraints**: No blocking locks on cooperative thread pools; propagate `CancellationError`.
- **Verification**: `xcodebuild test -scheme TarqixKit-Package -destination 'platform=macOS'` passes with zero concurrency warnings/errors.
