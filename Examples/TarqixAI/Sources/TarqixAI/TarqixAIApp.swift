//
// TarqixAIApp.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

#if os(macOS)
import AppKit
#endif
import SwiftUI
import TarqixKit
import TarqixUI
import TarqixVoice

@main
struct TarqixAIApp: App {
    init() {
        #if os(macOS)
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                #if os(macOS)
                .frame(minWidth: 520, minHeight: 680)
                #endif
        }
    }
}

struct TaskItem: Identifiable, Codable, Sendable, Equatable {
    let id: UUID
    let title: String
    let createdAt: Date
}

struct TaskInput: Codable, Sendable {
    let title: String
}

struct TaskOutput: Codable, Sendable {
    let id: String
    let title: String
}

struct EmptyToolInput: Codable, Sendable {}

struct ListTasksOutput: Codable, Sendable {
    let count: Int
    let titles: [String]
}

struct NoteOutput: Codable, Sendable {
    let id: String
    let text: String
}

@MainActor
@Observable
final class TarqixViewModel {
    var inputText: String = ""
    var messages: [ChatMessage] = []
    var tasks: [TaskItem] = []
    var completedTaskIDs: Set<UUID> = []
    var notes: [String] = []
    var lastResponse: TarqixResponse?
    var auditEvents: [TarqixAuditEvent] = []
    var exportedAuditJSON: String?
    var knowledgeQuery: String = ""
    var knowledgeResults: [TarqixRetrievalResult] = []
    var registeredModels: [TarqixModelDescriptor] = []
    var isProcessing: Bool = false
    var isListening: Bool = false
    var providerStatus: String = "Offline Ready (tarqix.local)"

    private let agent: TarqixAgent
    private let voiceController: TarqixVoiceController
    private let storageURL: URL

    struct ChatMessage: Identifiable, Equatable {
        let id = UUID()
        let isUser: Bool
        let text: String
        let toolResult: TarqixToolCallResult?
    }

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("TarqixAI", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.storageURL = dir.appendingPathComponent("tasks.json")

        let speech = TarqixNativeSpeech()
        self.voiceController = TarqixVoiceController(recognizer: speech, synthesizer: speech)

        self.agent = TarqixAgent(
            configuration: .offlineFirst,
            localRules: [
                TarqixLocalIntentRule(
                    intentName: "create_task",
                    toolName: "create_task",
                    prefixes: ["create a task called ", "create task ", "add task "],
                    argumentKey: "title"
                ),
                TarqixLocalIntentRule(
                    intentName: "complete_task",
                    toolName: "complete_task",
                    prefixes: ["complete task ", "finish task ", "done task "],
                    argumentKey: "title"
                ),
                TarqixLocalIntentRule(
                    intentName: "delete_task",
                    toolName: "delete_task",
                    prefixes: ["delete task ", "remove task "],
                    argumentKey: "title"
                ),
                TarqixLocalIntentRule(
                    intentName: "list_tasks",
                    toolName: "list_tasks",
                    prefixes: ["list of tasks", "list of task", "list tasks", "list task", "show tasks", "show task", "show my tasks", "review tasks", "review my tasks"],
                    argumentKey: "filter"
                ),
                TarqixLocalIntentRule(
                    intentName: "create_note",
                    toolName: "create_note",
                    prefixes: ["create note ", "add note ", "note "],
                    argumentKey: "title"
                )
            ]
        )

        loadTasks()
        Task {
            await registerTools()
            await loadDefaultModels()
            await indexDefaultKnowledge()
        }
    }

    private func indexDefaultKnowledge() async {
        let docs = [
            TarqixDocument(
                id: "tarqix-overview",
                title: "TARQIX Architecture",
                content: "TARQIX (Think. Reason. Execute.) is an offline-first, privacy-first Agentic AI SDK by SidSha InfoTech for iOS 17+ and macOS 14+."
            ),
            TarqixDocument(
                id: "tarqix-rag",
                title: "Native RAG Engine",
                content: "TarqixRAG uses Apple NaturalLanguage embeddings, Accelerate vDSP cosine similarity, SQLite FTS5 lexical search, and Reciprocal Rank Fusion."
            ),
            TarqixDocument(
                id: "tarqix-security",
                title: "Security & Tool Policies",
                content: "All state-changing operations in TarqixKit execute only through explicitly registered typed host tools gated by permission evaluators and runtime hooks."
            )
        ]
        for doc in docs {
            try? await agent.rag.index(doc)
        }
    }

    private func loadDefaultModels() async {
        await agent.models.register(
            TarqixModelDescriptor(
                id: "tarqix.local.deterministic",
                name: "TARQIX Local Deterministic",
                format: .appleSystem,
                license: "GPL-3.0-only",
                estimatedMemoryMB: 1
            )
        )
        registeredModels = await agent.models.allModels()
    }

    private func registerTools() async {
        let createTask = TarqixTool(
            name: "create_task",
            description: "Creates a persistent task in TARQIX AI",
            requiredArguments: ["title"],
            summaryBuilder: { "Created task: \($0.title)" }
        ) { [weak self] (input: TaskInput) async throws -> TaskOutput in
            guard let self else {
                throw TarqixError.toolExecutionFailed(toolName: "create_task", reason: "App unavailable")
            }
            let item = TaskItem(id: UUID(), title: input.title, createdAt: Date())
            await MainActor.run {
                self.tasks.insert(item, at: 0)
                self.saveTasks()
            }
            return TaskOutput(id: item.id.uuidString, title: item.title)
        }

        let completeTask = TarqixTool(
            name: "complete_task",
            description: "Marks a matching task as completed",
            requiredArguments: ["title"],
            summaryBuilder: { "Completed task: \($0.title)" }
        ) { [weak self] (input: TaskInput) async throws -> TaskOutput in
            guard let self else {
                throw TarqixError.toolExecutionFailed(toolName: "complete_task", reason: "App unavailable")
            }
            let match = await MainActor.run { () -> TaskItem? in
                guard let found = self.tasks.first(where: { $0.title.localizedCaseInsensitiveContains(input.title) }) else {
                    return nil
                }
                self.completedTaskIDs.insert(found.id)
                return found
            }
            guard let match else {
                throw TarqixError.toolExecutionFailed(toolName: "complete_task", reason: "No task matching '\(input.title)'")
            }
            return TaskOutput(id: match.id.uuidString, title: match.title)
        }

        let deleteTask = TarqixTool(
            name: "delete_task",
            description: "Deletes a matching task",
            sideEffect: .destructive,
            requiredArguments: ["title"],
            summaryBuilder: { "Deleted task: \($0.title)" }
        ) { [weak self] (input: TaskInput) async throws -> TaskOutput in
            guard let self else {
                throw TarqixError.toolExecutionFailed(toolName: "delete_task", reason: "App unavailable")
            }
            let removed = await MainActor.run { () -> TaskItem? in
                guard let idx = self.tasks.firstIndex(where: { $0.title.localizedCaseInsensitiveContains(input.title) }) else {
                    return nil
                }
                let item = self.tasks.remove(at: idx)
                self.completedTaskIDs.remove(item.id)
                self.saveTasks()
                return item
            }
            guard let removed else {
                throw TarqixError.toolExecutionFailed(toolName: "delete_task", reason: "No task matching '\(input.title)'")
            }
            return TaskOutput(id: removed.id.uuidString, title: removed.title)
        }

        let listTasks = TarqixTool(
            name: "list_tasks",
            description: "Lists current tasks",
            sideEffect: .readOnly,
            summaryBuilder: { $0.titles.isEmpty ? "No tasks yet." : "Tasks (\($0.count)): " + $0.titles.joined(separator: ", ") }
        ) { [weak self] (_: EmptyToolInput) async throws -> ListTasksOutput in
            guard let self else {
                return ListTasksOutput(count: 0, titles: [])
            }
            let titles = await MainActor.run { self.tasks.map(\.title) }
            return ListTasksOutput(count: titles.count, titles: titles)
        }

        let createNote = TarqixTool(
            name: "create_note",
            description: "Saves a quick note and indexes it in offline RAG",
            requiredArguments: ["title"],
            summaryBuilder: { "Saved & indexed note: \($0.text)" }
        ) { [weak self] (input: TaskInput) async throws -> NoteOutput in
            guard let self else {
                throw TarqixError.toolExecutionFailed(toolName: "create_note", reason: "App unavailable")
            }
            let noteID = "note-\(UUID().uuidString.prefix(8))"
            await MainActor.run {
                self.notes.insert(input.title, at: 0)
            }
            try? await self.agent.rag.index(TarqixDocument(id: noteID, title: "Quick Note", content: input.title))
            return NoteOutput(id: noteID, text: input.title)
        }

        try? await agent.register(createTask)
        try? await agent.register(completeTask)
        try? await agent.register(deleteTask)
        try? await agent.register(listTasks)
        try? await agent.register(createNote)
    }

    func send() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isProcessing else { return }

        inputText = ""
        messages.append(ChatMessage(isUser: true, text: trimmed, toolResult: nil))
        isProcessing = true

        Task {
            defer { isProcessing = false }
            do {
                let response = try await agent.execute(trimmed)
                lastResponse = response
                messages.append(
                    ChatMessage(
                        isUser: false,
                        text: response.text,
                        toolResult: response.toolResults.first
                    )
                )
            } catch TarqixError.unsupportedIntent {
                let hits = (try? await agent.rag.retrieve(query: trimmed, topK: 2)) ?? []
                if let top = hits.first, top.score > 0.15 {
                    let sources = hits.map { "[\($0.chunk.documentID)] \($0.chunk.content)" }.joined(separator: "\n\n")
                    messages.append(
                        ChatMessage(
                            isUser: false,
                            text: "Local RAG Match (score: \(String(format: "%.2f", top.score))):\n\(sources)",
                            toolResult: nil
                        )
                    )
                } else {
                    messages.append(
                        ChatMessage(
                            isUser: false,
                            text: "I'm running offline (tarqix.local). Try:\n• \"add task <title>\"\n• \"list tasks\"\n• \"complete task <title>\"\n• \"delete task <title>\"\n• \"note <text>\"\n• Or ask about TARQIX architecture, RAG, or security!",
                            toolResult: nil
                        )
                    )
                }
            } catch {
                messages.append(
                    ChatMessage(
                        isUser: false,
                        text: error.localizedDescription,
                        toolResult: nil
                    )
                )
            }
        }
    }

    func toggleVoiceInput() {
        if isListening {
            isListening = false
            Task { await voiceController.cancel() }
            return
        }
        isListening = true
        Task {
            defer { isListening = false }
            do {
                let transcript = try await voiceController.listen()
                guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                inputText = transcript
                send()
            } catch is CancellationError {
                // User cancelled voice input intentionally
            } catch {
                messages.append(
                    ChatMessage(
                        isUser: false,
                        text: "Voice: \(error.localizedDescription)",
                        toolResult: nil
                    )
                )
            }
        }
    }

    private func loadTasks() {
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([TaskItem].self, from: data) else {
            return
        }
        tasks = decoded
    }

    private func saveTasks() {
        guard let data = try? JSONEncoder().encode(tasks) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }

    func indexSampleKnowledge() {
        Task {
            let doc = TarqixDocument(
                id: "tarqix-guide",
                title: "TARQIX Architecture",
                content: "TARQIX executes offline-first using deterministic rules, typed host tools, and native RAG."
            )
            try? await agent.rag.index(doc)
            await searchKnowledge()
        }
    }

    func searchKnowledge() async {
        let q = knowledgeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        knowledgeResults = (try? await agent.rag.retrieve(query: q, topK: 3)) ?? []
    }

    func refreshAuditLogs() async {
        auditEvents = await agent.audit.events()
    }

    func exportAuditJSON() async {
        if let data = try? await agent.audit.exportRedactedJSON(),
           let json = String(data: data, encoding: .utf8) {
            exportedAuditJSON = json
        }
    }
}

struct ContentView: View {
    @State private var viewModel = TarqixViewModel()

    var body: some View {
        TabView {
            NavigationStack {
                VStack(spacing: 16) {
                    headerView
                    orbView
                    chatListView
                    if !viewModel.tasks.isEmpty {
                        taskListView
                    }
                    inputBar
                }
                .padding()
                .background(Color(red: 0.031, green: 0.055, blue: 0.11))
                .foregroundStyle(Color(red: 0.973, green: 0.98, blue: 0.988))
            }
            .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right.fill") }

            inspectorTab
                .tabItem { Label("Inspector", systemImage: "waveform.path.ecg") }

            knowledgeTab
                .tabItem { Label("Knowledge", systemImage: "books.vertical.fill") }

            modelsTab
                .tabItem { Label("Models", systemImage: "cpu.fill") }

            settingsTab
                .tabItem { Label("Settings", systemImage: "lock.shield.fill") }
        }
    }

    private var settingsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Security, Privacy & Licensing")
                .font(.title3.bold())
            GroupBox("Runtime Posture") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Security Profile: offlineFirst (Deny-by-default)")
                    Text("Routing Policy: localOnly (Zero silent cloud egress)")
                    Text("Audit Redaction: Enabled (Credentials & tokens masked)")
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            GroupBox("Licensing") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Community License: GPL-3.0-only")
                    Text("Commercial Dual-Licensing: Draft pending legal approval")
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer()
        }
        .padding()
        .background(Color(red: 0.031, green: 0.055, blue: 0.11))
        .foregroundStyle(Color(red: 0.973, green: 0.98, blue: 0.988))
    }

    private var modelsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Model Manager")
                .font(.title3.bold())
            List(viewModel.registeredModels) { model in
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.name)
                        .font(.headline)
                    Text("\(model.format.rawValue) · \(model.license) · ~\(model.estimatedMemoryMB) MB")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .padding()
        .background(Color(red: 0.031, green: 0.055, blue: 0.11))
        .foregroundStyle(Color(red: 0.973, green: 0.98, blue: 0.988))
    }

    private var inspectorTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Agent Inspector")
                    .font(.title3.bold())
                Spacer()
                Button("Refresh Audit") {
                    Task { await viewModel.refreshAuditLogs() }
                }
                .buttonStyle(.bordered)
                Button("Export Redacted JSON") {
                    Task { await viewModel.exportAuditJSON() }
                }
                .buttonStyle(.borderedProminent)
            }
            if let response = viewModel.lastResponse {
                TarqixAgentInspectorView(response: response)
            } else {
                Text("Run a command in Chat to inspect execution details.")
                    .foregroundStyle(.secondary)
            }
            if !viewModel.auditEvents.isEmpty {
                Text("Audit Timeline (\(viewModel.auditEvents.count))")
                    .font(.headline)
                List(viewModel.auditEvents.reversed()) { event in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("[\(event.category.rawValue)] \(event.action) → \(event.outcome)")
                            .font(.caption.monospaced().bold())
                        Text("req: \(event.requestID.uuidString.prefix(8))")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .scrollContentBackground(.hidden)
                .frame(maxHeight: 220)
            }
            if let json = viewModel.exportedAuditJSON {
                ScrollView {
                    Text(json)
                        .font(.caption2.monospaced())
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 160)
                .padding(8)
                .background(Color(red: 0.063, green: 0.106, blue: 0.188))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            Spacer()
        }
        .padding()
        .background(Color(red: 0.031, green: 0.055, blue: 0.11))
        .foregroundStyle(Color(red: 0.973, green: 0.98, blue: 0.988))
        .task { await viewModel.refreshAuditLogs() }
    }

    private var knowledgeTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Knowledge Base (Offline RAG)")
                    .font(.title3.bold())
                Spacer()
                Button("Index Sample") { viewModel.indexSampleKnowledge() }
                    .buttonStyle(.bordered)
            }
            HStack {
                TextField("Search knowledge...", text: $viewModel.knowledgeQuery)
                    .textFieldStyle(.roundedBorder)
                Button("Search") {
                    Task { await viewModel.searchKnowledge() }
                }
                .buttonStyle(.borderedProminent)
            }
            List(viewModel.knowledgeResults, id: \.chunk.id) { hit in
                VStack(alignment: .leading, spacing: 4) {
                    Text(hit.chunk.documentID)
                        .font(.caption.monospaced().bold())
                    Text(hit.chunk.content)
                        .font(.subheadline)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .padding()
        .background(Color(red: 0.031, green: 0.055, blue: 0.11))
        .foregroundStyle(Color(red: 0.973, green: 0.98, blue: 0.988))
    }

    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("TARQIX")
                    .font(.title2.bold())
                Text("Think. Reason. Execute.")
                    .font(.caption)
                    .foregroundStyle(Color(red: 0.58, green: 0.639, blue: 0.722))
            }
            Spacer()
            TarqixProviderStatusView(statusText: viewModel.providerStatus, isOffline: true)
        }
    }

    private var orbView: some View {
        TarqixOrbView(isActive: viewModel.isProcessing, size: 64)
    }

    private var chatListView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(viewModel.messages) { msg in
                    VStack(alignment: msg.isUser ? .trailing : .leading, spacing: 6) {
                        Text(msg.text)
                            .padding(10)
                            .background(
                                msg.isUser
                                    ? Color(red: 0.145, green: 0.388, blue: 0.922)
                                    : Color(red: 0.063, green: 0.106, blue: 0.188)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        if let result = msg.toolResult {
                            TarqixExecutionCard(result: result)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: msg.isUser ? .trailing : .leading)
                }
            }
        }
    }

    private var taskListView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tasks (\(viewModel.tasks.count))")
                .font(.caption.bold())
                .foregroundStyle(Color(red: 0.58, green: 0.639, blue: 0.722))
            ForEach(viewModel.tasks.prefix(3)) { task in
                let isDone = viewModel.completedTaskIDs.contains(task.id)
                HStack {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                        .font(.caption)
                        .foregroundStyle(isDone ? Color(red: 0.204, green: 0.827, blue: 0.6) : .primary)
                    Text(task.title)
                        .font(.subheadline)
                        .strikethrough(isDone)
                    Spacer()
                }
                .padding(8)
                .background(Color(red: 0.063, green: 0.106, blue: 0.188))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Try: add task Review PR and note Sprint goals", text: $viewModel.inputText)
                .textFieldStyle(.roundedBorder)
                .disabled(viewModel.isListening)
                .onSubmit { viewModel.send() }
            Button {
                viewModel.toggleVoiceInput()
            } label: {
                Image(systemName: viewModel.isListening ? "stop.circle.fill" : "mic.fill")
            }
            .buttonStyle(.bordered)
            .tint(viewModel.isListening ? .red : .blue)
            .accessibilityLabel(viewModel.isListening ? "Stop Listening" : "Start Voice Input")
            Button("Send") {
                viewModel.send()
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isProcessing || viewModel.isListening)
        }
    }
}
