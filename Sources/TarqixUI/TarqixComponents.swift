//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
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
