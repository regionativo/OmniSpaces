// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

import AppKit
import Observation
import SwiftUI

enum StatusMenuControlPreview: Equatable {
    case focusedWindow
    case workspaceBar
    case keepAwake
    case pause
    case focusMouse
    case focusEdge
    case mouseToFocused
    case followMonitor
    case moveEdge
    case mouseWarp
    case hiddenMenuIcons
    case dimInactiveWindows
}

enum StatusMenuControl: String, CaseIterable, Identifiable {
    case bordersEnabled
    case workspaceBarEnabled
    case preventSleepEnabled
    case pause
    case focusFollowsMouse
    case focusCrossesMonitorAtEdge
    case moveMouseToFocusedWindow
    case focusFollowsWindowToMonitor
    case moveCrossesMonitorAtEdge
    case mouseWarpEnabled
    case hiddenBarEnabled
    case inactiveDimmingEnabled

    var id: String {
        rawValue
    }

    var icon: String {
        switch self {
        case .bordersEnabled:
            "square.dashed"
        case .workspaceBarEnabled:
            "menubar.rectangle"
        case .preventSleepEnabled:
            "cup.and.saucer.fill"
        case .pause:
            "pause.circle"
        case .focusFollowsMouse:
            "cursorarrow.motionlines"
        case .focusCrossesMonitorAtEdge:
            "display.2"
        case .moveMouseToFocusedWindow:
            "scope"
        case .focusFollowsWindowToMonitor:
            "figure.walk"
        case .moveCrossesMonitorAtEdge:
            "macwindow.on.rectangle"
        case .mouseWarpEnabled:
            "arrow.left.arrow.right"
        case .hiddenBarEnabled:
            "eye.slash"
        case .inactiveDimmingEnabled:
            "circle.lefthalf.filled"
        }
    }

    var label: String {
        switch self {
        case .bordersEnabled: "Borders"
        case .workspaceBarEnabled: "Bar"
        case .preventSleepEnabled: "Keep Awake"
        case .pause: "Pause"
        case .focusFollowsMouse: "Focus Follows Mouse"
        case .focusCrossesMonitorAtEdge: "Focus Crosses Displays"
        case .moveMouseToFocusedWindow: "Mouse Follows Focus"
        case .focusFollowsWindowToMonitor: "Follow Sent Windows"
        case .moveCrossesMonitorAtEdge: "Windows Cross Displays"
        case .mouseWarpEnabled: "Mouse Crosses Displays"
        case .hiddenBarEnabled: "Hide Menu Icons"
        case .inactiveDimmingEnabled: "Dim Others"
        }
    }

    var name: String {
        switch self {
        case .bordersEnabled: "Window Borders"
        case .workspaceBarEnabled: "Desktop Bar"
        case .preventSleepEnabled: "Keep Display Awake"
        case .hiddenBarEnabled: "Hide Menu Bar Icons"
        case .inactiveDimmingEnabled: "Dim Other Windows"
        default: label
        }
    }

    var explanation: String {
        switch self {
        case .bordersEnabled:
            "Draws a colored outline around the window you’re in. Its color and width are in Settings."
        case .workspaceBarEnabled:
            "Shows your Desktops and their windows in a bar you can click. A single display can be set differently in Settings."
        case .preventSleepEnabled:
            "Keeps your display from going to sleep on its own. Sleep in the Apple menu and closing the lid still work."
        case .pause:
            "Turns OmniSpaces off without quitting it. Your windows come back on screen, and the menu bar and trackpad gestures go back to how you had them. Resume it here."
        case .focusFollowsMouse:
            "The window under the pointer gets the focus, no click needed. In Settings you choose whether OmniSpaces also raises it. Hold Focus Lock to cross windows without changing the focus."
        case .focusCrossesMonitorAtEdge:
            "At the last window left, right, up or down, moving the focus further takes you to the display next to it."
        case .moveMouseToFocusedWindow:
            "When you move the focus with the keyboard, the pointer goes along into that window. If it’s already there, it stays put."
        case .focusFollowsWindowToMonitor:
            "When you send a window to another Desktop, you go with it. When this is off, you stay where you are."
        case .moveCrossesMonitorAtEdge:
            "At the edge of a Desktop, moving a window left, right, up or down sends it on to the next display, and you follow it."
        case .mouseWarpEnabled:
            "The pointer crosses from display to display the way they stand on your desk or in your Custom Map. It stays on while OmniSpaces arranges your displays."
        case .hiddenBarEnabled:
            "Hides the menu bar icons you picked in Settings. Right-click or Option-click OmniSpaces’ icon to see them."
        case .inactiveDimmingEnabled:
            "Dims every window except the one you’re in. How much, and on which displays, is in Settings."
        }
    }

    var preview: StatusMenuControlPreview {
        switch self {
        case .bordersEnabled:
            .focusedWindow
        case .workspaceBarEnabled:
            .workspaceBar
        case .preventSleepEnabled:
            .keepAwake
        case .pause:
            .pause
        case .focusFollowsMouse:
            .focusMouse
        case .focusCrossesMonitorAtEdge:
            .focusEdge
        case .moveMouseToFocusedWindow:
            .mouseToFocused
        case .focusFollowsWindowToMonitor:
            .followMonitor
        case .moveCrossesMonitorAtEdge:
            .moveEdge
        case .mouseWarpEnabled:
            .mouseWarp
        case .hiddenBarEnabled:
            .hiddenMenuIcons
        case .inactiveDimmingEnabled:
            .dimInactiveWindows
        }
    }
}

struct ToggleTileSpec: Identifiable {
    let control: StatusMenuControl
    let isOn: Binding<Bool>
    var isHeldOn = false

    var id: String {
        control.id
    }
}
