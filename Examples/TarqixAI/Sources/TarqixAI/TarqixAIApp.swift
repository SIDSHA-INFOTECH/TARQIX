//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import TarqixKit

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
    var isProcessing: Bool = false
    var providerStatus: String = "Offline Ready (tarqix.local)"

    private let agent: TarqixAgent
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
        }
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
}

struct ContentView: View {
    @State private var viewModel = TarqixViewModel()

    var body: some View {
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
            Label(viewModel.providerStatus, systemImage: "bolt.shield.fill")
                .font(.caption2)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(red: 0.063, green: 0.106, blue: 0.188))
                .clipShape(Capsule())
        }
    }

    private var orbView: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Color(red: 0.133, green: 0.827, blue: 0.933),
                        Color(red: 0.145, green: 0.388, blue: 0.922),
                        Color(red: 0.506, green: 0.549, blue: 0.973).opacity(0.4)
                    ],
                    center: .center,
                    startRadius: 4,
                    endRadius: 40
                )
            )
            .frame(width: 64, height: 64)
            .scaleEffect(viewModel.isProcessing ? 1.12 : 1.0)
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: viewModel.isProcessing)
            .accessibilityLabel("TARQIX Intelligence Orb")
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
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.6))
                                Text("Tool: \(result.toolName)")
                                    .font(.caption2.monospaced())
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.06))
                            .clipShape(Capsule())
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
