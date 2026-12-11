//
// TarqixTheme.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import SwiftUI

/// Configurable semantic theme tokens for `TarqixUI`.
public struct TarqixTheme: Sendable {
    public let midnight: Color
    public let deepNavy: Color
    public let electricBlue: Color
    public let violet: Color
    public let cyan: Color
    public let success: Color
    public let primaryText: Color
    public let secondaryText: Color

    public init(
        midnight: Color = Color(red: 0.031, green: 0.055, blue: 0.11),
        deepNavy: Color = Color(red: 0.063, green: 0.106, blue: 0.188),
        electricBlue: Color = Color(red: 0.145, green: 0.388, blue: 0.922),
        violet: Color = Color(red: 0.506, green: 0.549, blue: 0.973),
        cyan: Color = Color(red: 0.133, green: 0.827, blue: 0.933),
        success: Color = Color(red: 0.204, green: 0.827, blue: 0.6),
        primaryText: Color = Color(red: 0.973, green: 0.98, blue: 0.988),
        secondaryText: Color = Color(red: 0.58, green: 0.639, blue: 0.722)
    ) {
        self.midnight = midnight
        self.deepNavy = deepNavy
        self.electricBlue = electricBlue
        self.violet = violet
        self.cyan = cyan
        self.success = success
        self.primaryText = primaryText
        self.secondaryText = secondaryText
    }

    public static let `default` = TarqixTheme()
}
