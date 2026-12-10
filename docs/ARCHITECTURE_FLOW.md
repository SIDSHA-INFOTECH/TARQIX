# TARQIX — Complete Package & Code Flow Architecture

## 1. Whole Code Flow (End-to-End Execution)

```mermaid
flowchart TD
    User["User Input (Text / Voice)"] --> Agent["TarqixAgent (TarqixKit)"]
    Agent --> Refine["TarqixPromptRefiner (TarqixPrompt)"]
    Refine --> Local{"TarqixLocalProvider Match?"}
    Local -- Yes --> Plan["TarqixOrchestrator (TarqixAgents)"]
    Local -- No --> RAG["TarqixRAGEngine (TarqixRAG)"]
    RAG --> Embed["NaturalLanguage / CoreML Embeddings"]
    Embed --> Store["InMemory (vDSP) / SQLite+FTS5+RRF / SQLiteVec"]
    Store --> Context["TarqixContextManager (TarqixHarness)"]
    Context --> Harness["TarqixHarnessEngine (Bounded Loop & Budgets)"]
    Harness --> Providers["TarqixModelManager / MLX / FoundationModels / Cloud"]
    Providers --> Plan
    Plan --> Perm["TarqixToolPermissionEvaluator & Confirmation"]
    Perm --> Registry["TarqixToolRegistry (TarqixTools)"]
    Registry --> Host["Host Business Tools"]
    Host --> Response["TarqixResponse / AsyncThrowingStream<TarqixExecutionEvent>"]
```

---

## 2. SPM Package Dependency Graph

```mermaid
flowchart BT
    Core["TarqixCore"]
    Tools["TarqixTools"] --> Core
    Local["TarqixLocal"] --> Core
    Local --> Tools
    Prompt["TarqixPrompt"] --> Core
    Agents["TarqixAgents"] --> Core
    Agents --> Tools
    Kit["TarqixKit"] --> Core
    Kit --> Tools
    Kit --> Local
    Kit --> Prompt
    Kit --> Agents

    Harness["TarqixHarness"] --> Core
    Harness --> Tools
    RAG["TarqixRAG"] --> Core
    SQLiteVec["TarqixSQLiteVec"] --> Core
    SQLiteVec --> RAG
    ModelMgr["TarqixModelManager"] --> Core
    Eval["TarqixEvaluations"] --> Core
    Eval --> RAG
    Eval --> Harness

    Memory["TarqixMemory"] --> Core
    Voice["TarqixVoice"] --> Core
    UI["TarqixUI"] --> Core

    MLX["TarqixMLX"] --> Core
    FM["TarqixFoundationModels"] --> Core
    Gemini["TarqixGemini"] --> Core
    OpenAI["TarqixOpenAI"] --> Core
    Anthropic["TarqixAnthropic"] --> Core
```
