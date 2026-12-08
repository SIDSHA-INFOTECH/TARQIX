# AGENTS.md — TARQIX Engineering Instructions

## Overview
**TARQIX** (*Think. Reason. Execute.*) is a modular, privacy-first, offline-capable, provider-independent Agentic AI SDK (**TarqixKit**) and reference iOS/macOS application (**TARQIX AI**) developed by SidSha InfoTech.

## Architecture & Module Boundaries
- **SPM-First**: `Package.swift` at repository root.
- **Swift 6 Strict Concurrency**: All public types must be `Sendable`; shared mutable state must be isolated in `actor`s. Avoid `@unchecked Sendable` and `Task.detached` unless strictly justified.
- **Offline-First**: Default execution must work with zero network, zero API keys, and zero Apple Intelligence hardware requirements.
- **No UI/Business Logic in Core**: `TarqixCore`, `TarqixTools`, `TarqixLocal`, and `TarqixKit` must never import `SwiftUI` or hardcode host-application business domains (e.g., tasks, orders). All state-changing operations must go through explicitly registered host tools.

## Resume Workflow
1. Read `AGENTS.md`.
2. Read `docs/IMPLEMENTATION_STATUS.md`.
3. Read `docs/IMPLEMENTATION_PLAN.md`.
4. Check `git status`.
5. Resume from the next executable task, run `swift build` and `swift test`, and update `docs/IMPLEMENTATION_STATUS.md`.
