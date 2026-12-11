# Known Limitations (v0.10.0-dev)

1. **Cloud Provider Inference**: `TarqixGemini`, `TarqixOpenAI`, and `TarqixAnthropic` implement `TarqixProvider` availability and configuration contracts; live HTTP request/response bodies are not yet wired.
2. **Apple Foundation Models**: `TarqixFoundationModels` implements OS/hardware availability gating (`iOS 26+` / `macOS 26+`); `LanguageModelSession` inference is not yet wired.
3. **Voice Hardware Bindings**: `TarqixVoice` implements `TarqixVoiceController` and replaceable recognizer/synthesizer protocols; concrete `Speech`/`AVFoundation` hardware implementations are left to the host or a future release.
4. **iOS Simulator Testing**: `xcrun simctl` was unavailable in the local CLI environment due to `CoreSimulatorService` XPC restrictions; macOS SPM builds and tests are verified.
5. **llama.cpp XCFramework Build**: `cmake` is not installed in the local environment (`command -v cmake` failed), blocking automated `llama.xcframework` compilation from source until `cmake` is installed (`brew install cmake`).
