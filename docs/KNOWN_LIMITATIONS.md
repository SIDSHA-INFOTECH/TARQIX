# Known Limitations (v0.11.0-dev)

1. **Cloud Provider Inference**: `TarqixGemini`, `TarqixOpenAI`, and `TarqixAnthropic` implement `TarqixProvider` availability, configuration, and transport contracts; live end-to-end inference requires API credentials and is not executed in offline CI.
2. **Apple Foundation Models**: `TarqixFoundationModels` implements OS/hardware availability gating (`iOS 26+` / `macOS 26+`); `LanguageModelSession` inference requires compatible Apple Intelligence hardware.
3. **MCP Interoperability**: `TarqixHTTPMCPTransport` implements JSON-RPC 2.0 over HTTP/SSE (`initialize`, `notifications/initialized`, `tools/list`, `tools/call`) with `inputSchema` retention, typed `TarqixJSONValue` arguments, `isError`, ID correlation, HTTPS enforcement, and `TarqixAgent.registerMCPTools`, verified via `URLProtocol` tests; live external MCP server integration tests are pending.
4. **A2A Interoperability**: `TarqixA2AClient` and `TarqixHTTPA2ATransport` implement Agent Card discovery, `tasks/send`/`get`/`cancel`, trust registry, depth limits, HTTPS enforcement, and remote delegation hooks (verified via unit/mock tests); live external A2A server integration tests and SSE streaming are pending.
5. **iOS Simulator Testing**: `xcrun simctl` was unavailable in the local CLI environment due to `CoreSimulatorService` XPC restrictions; macOS `xcodebuild test` and `Examples/TarqixAI` builds are verified.
6. **llama.cpp / GGUF**: Deferred per project architectural directive.
