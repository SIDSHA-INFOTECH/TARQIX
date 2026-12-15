---
name: security-review
description: Audit TARQIX changes for offline-first, deny-by-default, hook, and egress safety.
---
# Security Review Skill
- **Purpose**: Prevent unauthorized tool execution, silent cloud egress, credential leaks, and hook bypasses.
- **Activation**: Changes to `TarqixCore`, `TarqixTools`, `TarqixHarness`, `TarqixAgents`, `TarqixKit`, or `Scripts/ADK`.
- **Required Context**: `docs/MASTER_IMPLEMENTATION_SPEC.md` (Phase 06).
- **Workflow**: Verify `.localOnly` default, fail-closed `TarqixAgentPermissionMode.denyAll`, `TarqixHookRegistry` enforcement, confirmation binding, and Keychain/provider credential isolation.
- **Constraints**: Models propose; host policies authorize. No hardcoded secrets.
- **Verification**: `./Scripts/ADK/pre-commit-check.sh` and security regression tests pass.
