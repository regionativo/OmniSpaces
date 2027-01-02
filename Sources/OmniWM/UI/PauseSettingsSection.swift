// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import SwiftUI

// The rows of the Pause card on the General page.
struct PauseSettingsSection: View {
    static let anchor = "Pause OmniSpaces"
    static let shortcutsAnchor = "Keep Next and Previous Desktop Shortcuts While Paused"
    static let group = SettingsGroup(
        title: "Pause", icon: "pause.circle", tint: .orange, otherAnchors: [anchor, shortcutsAnchor]
    )

    let controller: WMController
    @AppStorage(PauseMode.keepsDesktopShortcutsKey) private var keepsDesktopShortcuts = false

    var body: some View {
        Group {
            Toggle(Self.anchor, isOn: Binding(
                get: { controller.pauseMode.isPaused },
                set: { _ in controller.pauseMode.toggleSoon(controller) }
            ))
            .id(Self.anchor)
            SettingsCaption(
                "Turns OmniSpaces off without quitting it. Your windows come back on screen, and the menu bar goes back to how you had it. To resume, click the OmniSpaces icon in the menu bar, or assign a shortcut to “Pause or Resume OmniSpaces”."
            )
            SettingsCaption(
                "Trackpad gestures are remembered separately for on and off. Pausing or quitting brings back the ones you had before OmniSpaces turned on. To change either set, use System Settings → Trackpad while OmniSpaces is on, or while it is paused."
            )
            Toggle(Self.shortcutsAnchor, isOn: $keepsDesktopShortcuts)
                .id(Self.shortcutsAnchor)
                .onChange(of: keepsDesktopShortcuts) { _, _ in
                    controller.updateHotkeyBindings(controller.settings.hotkeyBindings)
                }
            SettingsCaption("All other OmniSpaces shortcuts stop while it is paused, except the one that resumes it.")
        }
    }
}
