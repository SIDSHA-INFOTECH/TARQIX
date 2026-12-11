//
// TarqixComponents.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import SwiftUI
import TarqixCore

/// Animated intelligence orb representing TARQIX processing state.
public struct TarqixOrbView: View {
    public let isActive: Bool
    public let size: CGFloat
    public let theme: TarqixTheme

    public init(isActive: Bool, size: CGFloat = 64, theme: TarqixTheme = .default) {
        self.isActive = isActive
        self.size = size
        self.theme = theme
    }

    public var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        theme.cyan,
                        theme.electricBlue,
                        theme.violet.opacity(0.45)
                    ],
                    center: .center,
                    startRadius: 4,
                    endRadius: size * 0.65
                )
            )
            .frame(width: size, height: size)
            .scaleEffect(isActive ? 1.12 : 1.0)
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isActive)
            .accessibilityLabel("TARQIX Intelligence Orb")
    }
}

/// Compact badge showing the active provider and offline/online status.
public struct TarqixProviderStatusView: View {
    public let statusText: String
    public let isOffline: Bool
    public let theme: TarqixTheme

    public init(statusText: String, isOffline: Bool = true, theme: TarqixTheme = .default) {
        self.statusText = statusText
        self.isOffline = isOffline
        self.theme = theme
    }

    public var body: some View {
        Label(statusText, systemImage: isOffline ? "bolt.shield.fill" : "icloud.fill")
            .font(.caption2)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.deepNavy)
            .foregroundStyle(theme.primaryText)
            .clipShape(Capsule())
    }
}

/// Card displaying a verified tool execution result.
public struct TarqixExecutionCard: View {
    public let result: TarqixToolCallResult
    public let theme: TarqixTheme

    public init(result: TarqixToolCallResult, theme: TarqixTheme = .default) {
        self.result = result
        self.theme = theme
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: result.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(result.success ? theme.success : .red)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.toolName)
                    .font(.caption.monospaced().bold())
                    .foregroundStyle(theme.primaryText)
                Text(result.summary)
                    .font(.caption2)
                    .foregroundStyle(theme.secondaryText)
            }
            Spacer()
            Text(String(format: "%.1f ms", result.durationMilliseconds))
                .font(.caption2.monospaced())
                .foregroundStyle(theme.secondaryText)
        }
        .padding(10)
        .background(theme.deepNavy)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// Actionable confirmation card for human-in-the-loop tool execution.
public struct TarqixConfirmationCard: View {
    public let toolName: String
    public let summary: String
    public let theme: TarqixTheme
    public let onConfirm: () -> Void
    public let onDeny: () -> Void

    public init(
        toolName: String,
        summary: String,
        theme: TarqixTheme = .default,
        onConfirm: @escaping () -> Void,
        onDeny: @escaping () -> Void
    ) {
        self.toolName = toolName
        self.summary = summary
        self.theme = theme
        self.onConfirm = onConfirm
        self.onDeny = onDeny
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundStyle(theme.cyan)
                Text("Confirmation Required: \(toolName)")
                    .font(.caption.bold())
                    .foregroundStyle(theme.primaryText)
            }
            Text(summary)
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            HStack(spacing: 10) {
                Button("Approve", action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .tint(theme.electricBlue)
                Button("Deny", role: .cancel, action: onDeny)
                    .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .background(theme.deepNavy)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Inspector view displaying execution metadata, recognized intent, and tool results.
public struct TarqixAgentInspectorView: View {
    public let response: TarqixResponse
    public let theme: TarqixTheme

    public init(response: TarqixResponse, theme: TarqixTheme = .default) {
        self.response = response
        self.theme = theme
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Agent Inspector")
                    .font(.caption.bold())
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Text(response.providerID)
                    .font(.caption2.monospaced())
                    .foregroundStyle(theme.cyan)
            }
            if let intent = response.intent {
                Text("Intent: \(intent.name) (\(Int(intent.confidence * 100))%)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(theme.secondaryText)
            }
            ForEach(response.toolResults, id: \.toolName) { result in
                TarqixExecutionCard(result: result, theme: theme)
            }
        }
        .padding(12)
        .background(theme.midnight)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
