# Security & Privacy Policy

**TARQIX / TarqixKit** is designed with a privacy-first, offline-capable architecture:

- **Offline-First**: Default execution (`TarqixConfiguration.offlineFirst`) initiates zero outbound network requests and requires no API keys.
- **Host-Controlled Execution**: All state-changing operations must pass through explicitly registered `TarqixTool`s with typed `Codable & Sendable` arguments and `TarqixToolPermissionEvaluator` checks.
- **Confirmation Enforcement**: Sensitive or destructive tools can require explicit confirmation via `TarqixToolConfirmationPolicy` and `TarqixOrchestrator.confirmAndResume(planID:)`.
- **No Committed Secrets**: Never commit API keys, tokens, or personal data. Use Keychain or backend-mediated authentication in production.

## Reporting a Vulnerability
Please report security issues privately to **SidSha InfoTech** via the repository's private security advisory channel.
