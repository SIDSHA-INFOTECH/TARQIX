# TARQIX Dual-Licensing Legal Approval Checklist

> **STATUS: EXTERNAL RELEASE GATE — PENDING LEGAL REVIEW**

| Item | Status | Evidence |
|---|---|---|
| Copyright Ownership Audit | `COMPLETED` | SidSha InfoTech / Sidharth Shah (`SPDX-License-Identifier: GPL-3.0-only` across all first-party Swift files) |
| Contributor Relicensing Rights | `DRAFTED` | [CLA.md](../CLA.md) drafted for legal review; no external third-party PRs merged without CLA |
| Direct & Transitive Dependency Audit | `COMPLETED` | `SQLiteVecKit` (root); optional `mlx-swift-lm`, `swift-huggingface`, `swift-transformers` (`Packages/TarqixMLX`). See [LICENSING_REVIEW.md](LICENSING_REVIEW.md) & [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md) |
| Model Weight Licensing Review | `COMPLETED` | No model weights bundled in `TarqixKit`; host-authorized local models only |
| Commercial Agreement Terms | `BLOCKED (Legal)` | [COMMERCIAL_LICENSING.md](../COMMERCIAL_LICENSING.md) drafted; awaits legal counsel sign-off |
