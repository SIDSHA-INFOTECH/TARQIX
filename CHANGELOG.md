# Changelog

All notable changes to **TARQIX / TarqixKit** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-09

### Added
- **Root Swift Package (`Package.swift`)** with Swift 6 (`ApproachableConcurrency`), iOS 17+, and macOS 14+ support.
- **`TarqixCore`**: `TarqixError`, `TarqixExecutionState`, `TarqixRoutingPolicy`, `TarqixConfiguration`, `TarqixIntent`, `TarqixRequest`, `TarqixToolCallResult`, `TarqixResponse`, `TarqixExecutionEvent`, and `TarqixProvider`.
- **`TarqixTools`**: `TarqixTool<Input, Output>`, `TarqixAnyTool`, `TarqixToolRegistry` (`actor`), `TarqixToolSideEffect`, `TarqixToolConfirmationPolicy`, and `TarqixToolPermissionEvaluator`.
- **`TarqixLocal`**: `TarqixLocalProvider` (`actor`) and configurable `TarqixLocalIntentRule`s for deterministic offline-first intent recognition.
- **`TarqixKit`**: `TarqixAgent` (`actor`) public facade supporting `register`, `registerIntentRule`, `execute`, and `stream`.
- **`Examples/TarqixAI`**: Standalone SwiftUI reference application consuming `TarqixKit` via SPM.
- **Automated Tests**: 12 Swift Testing tests across `TarqixCoreTests`, `TarqixToolsTests`, `TarqixLocalTests`, and `TarqixKitTests`.
- **Licensing & Branding**: AGPL-3.0-only headers, TARQIX logo SVG, and brand artwork.
