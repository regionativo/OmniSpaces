// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

enum TrackpadScrollStyle: String, CaseIterable, Codable, Identifiable {
    case snap
    case momentum
    /// OmniSpaces: each swipe step focuses the next column, like the focus.left/right commands.
    case focus

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .snap: "Snap to Columns"
        case .momentum: "Momentum"
        case .focus: "Focus Columns"
        }
    }
}
