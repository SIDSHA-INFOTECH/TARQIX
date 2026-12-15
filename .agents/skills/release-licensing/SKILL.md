---
name: release-licensing
description: Maintain GPL-3.0-only compliance, SPDX headers, and dual-licensing readiness.
---
# Release & Licensing Skill
- **Purpose**: Preserve GPL-3.0-only rights and verify dependency/header compliance.
- **Activation**: Adding dependencies, creating Swift files, or preparing releases.
- **Required Context**: `LICENSE`, `docs/LICENSING_REVIEW.md`.
- **Workflow**: Ensure every `.swift` file has the `SPDX-License-Identifier: GPL-3.0-only` header; audit `Package.resolved` licenses.
- **Constraints**: Never alter GPL-3.0-only terms without explicit owner/legal approval.
- **Verification**: `./Scripts/ADK/pre-commit-check.sh` passes.
