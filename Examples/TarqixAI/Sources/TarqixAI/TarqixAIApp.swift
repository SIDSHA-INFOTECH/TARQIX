//
// TarqixAIApp.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import SwiftUI
import TarqixKit
import TarqixModelManager
import TarqixRAG
import TarqixUI

@main
struct TarqixAIApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct TaskItem: Identifiable, Codable, Sendable, Equatable {
    let id: UUID
    let title: String
    let createdAt: Date
}

struct CreateTaskInput: Codable, Sendable {
    let title: String
}

struct CreateTaskOutput: Codable, Sendable {
    let id: String
    let title: String
}

@MainActor
@Observable
final class TarqixViewModel {
    var inputText: String = ""
    var messages: [ChatMessage] = []
    var tasks: [TaskItem] = []
    var lastResponse: TarqixResponse?
    var knowledgeQuery: String = ""
    var knowledgeResults: [TarqixRetrievalResult] = []
    var registeredModels: [TarqixModelDescriptor] = []
    var isProcessing: Bool = false
    var providerStatus: String = "Offline Ready (tarqix.local)"

    private let agent: TarqixAgent
    private let rag = TarqixRAGEngine()
    private let modelManager = TarqixModelManager(maxLoadedModels: 1)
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

        self.agent = TarqixAgent(
            configuration: .offlineFirst,
            localRules: [
                TarqixLocalIntentRule(
                    intentName: "create_task",
                    toolName: "create_task",
                    prefixes: ["create a task called ", "create task ", "add task "],
                    argumentKey: "title"
                )
            ]
        )

        loadTasks()
        Task {
            await registerTools()
            await loadDefaultModels()
        }
    }

    private func loadDefaultModels() async {
        await modelManager.register(
            TarqixModelDescriptor(
                id: "tarqix.local.deterministic",
                name: "TARQIX Local Deterministic",
                format: .appleSystem,
                license: "GPL-3.0-only",
                estimatedMemoryMB: 1
            )
        )
        registeredModels = await modelManager.allModels()
    }

    private func registerTools() async {
        let tool = TarqixTool(
            name: "create_task",
            description: "Creates a persistent task in TARQIX AI",
            requiredArguments: ["title"],
            summaryBuilder: { "Created task: \($0.title)" }
        ) { [weak self] (input: CreateTaskInput) async throws -> CreateTaskOutput in
            guard let self else {
                throw TarqixError.toolExecutionFailed(toolName: "create_task", reason: "App unavailable")
            }
            let item = TaskItem(id: UUID(), title: input.title, createdAt: Date())
            await MainActor.run {
                self.tasks.insert(item, at: 0)
                self.saveTasks()
            }
            return CreateTaskOutput(id: item.id.uuidString, title: item.title)
        }

        try? await agent.register(tool)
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
            try? await rag.index(doc)
            await searchKnowledge()
        }
    }

    func searchKnowledge() async {
        let q = knowledgeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        knowledgeResults = (try? await rag.retrieve(query: q, topK: 3)) ?? []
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
        }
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
            Text("Agent Inspector")
                .font(.title3.bold())
            if let response = viewModel.lastResponse {
                TarqixAgentInspectorView(response: response)
            } else {
                Text("Run a command in Chat to inspect execution details.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding()
        .background(Color(red: 0.031, green: 0.055, blue: 0.11))
        .foregroundStyle(Color(red: 0.973, green: 0.98, blue: 0.988))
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
                HStack {
                    Image(systemName: "circle")
                        .font(.caption)
                    Text(task.title)
                        .font(.subheadline)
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
            TextField("Try: Create a task called Learn Swift Concurrency", text: $viewModel.inputText)
                .textFieldStyle(.roundedBorder)
                .onSubmit { viewModel.send() }
            Button("Send") {
                viewModel.send()
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isProcessing)
        }
    }
}
