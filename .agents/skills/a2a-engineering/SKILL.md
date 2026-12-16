---
name: a2a-engineering
description: Implement and verify A2A Agent Card discovery, task lifecycle, and bounded delegation.
---
# A2A Engineering Skill
- **Purpose**: Provide standards-based remote agent delegation gated by host trust and budgets.
- **Activation**: Changes to `Sources/TarqixAgents/TarqixA2AClient.swift` or A2A tests.
- **Required Context**: `https://a2a-protocol.org/latest/specification/`, `Sources/TarqixAgents/TarqixA2AClient.swift`.
- **Workflow**: Validate Agent Cards, enforce trust registry & `.localOnly` egress checks, track task states/artifacts, and bound delegation depth.
- **Constraints**: Never forward credentials or full conversation history automatically.
- **Verification**: `TarqixAgentsTests` A2A suite passes.
