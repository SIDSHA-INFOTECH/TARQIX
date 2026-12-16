---
name: mcp-engineering
description: Implement and verify MCP JSON-RPC 2.0 HTTP/SSE interoperability in TarqixTools.
---
# MCP Engineering Skill
- **Purpose**: Maintain standards-compliant MCP client discovery, schema preservation, typed arguments, and runtime bridging.
- **Activation**: Changes to `Sources/TarqixTools/TarqixMCPClient.swift` or MCP tests.
- **Required Context**: `https://modelcontextprotocol.io/specification`, `Sources/TarqixTools/TarqixMCPClient.swift`.
- **Workflow**: Preserve `inputSchema`, validate JSON-RPC `id` correlation, handle `isError`, enforce HTTPS (loopback exception), and bridge via `TarqixAgent.registerMCPTools`.
- **Constraints**: Never auto-register all tools without host authorization.
- **Verification**: `TarqixToolsTests` MCP suite passes.
