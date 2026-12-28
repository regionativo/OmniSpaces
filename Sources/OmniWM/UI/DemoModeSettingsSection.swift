// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import SwiftUI

struct DemoModeSettingsSection: View {
    static let anchor = "Demo Mode"

    let controller: WMController
    @AppStorage(StandardGestures.Gesture.desktops.defaultsKey) private var desktops = true
    @AppStorage(StandardGestures.Gesture.missionControl.defaultsKey) private var missionControl = true
    @AppStorage(StandardGestures.Gesture.appExpose.defaultsKey) private var appExpose = true
    @AppStorage(DemoMode.restoresGesturesKey) private var restoresGestures = true
    @AppStorage(DemoMode.keepsDesktopShortcutsKey) private var keepsDesktopShortcuts = false

    var body: some View {
        Section("Demo Mode") {
            Toggle("Demo Mode", isOn: Binding(
                get: { controller.demoMode.isOn },
                set: { _ in controller.demoMode.toggleSoon(controller) }
            ))
            SettingsCaption(
                "Turns OmniSpaces off for a while without quitting it, for a presentation or a shared screen: windows come back on screen, bars and borders go, and the Mac works as standard. To turn OmniSpaces back on, click its icon in the menu bar, or assign a shortcut to “Toggle Demo Mode”. Opening OmniSpaces again also ends Demo Mode."
            )
        }
        .id(Self.anchor)
        Section("When Demo Mode Turns On") {
            Toggle("Swipe Between Desktops", isOn: $desktops)
                .id("Swipe Between Desktops")
            Toggle("Swipe Up for Mission Control", isOn: $missionControl)
                .id("Swipe Up for Mission Control")
            Toggle("Swipe Down for App Exposé", isOn: $appExpose)
                .id("Swipe Down for App Exposé")
            SettingsCaption(
                "Sets these trackpad gestures to macOS’s standard, with three or four fingers. A gesture that is off here stays as you have it in System Settings. If a gesture has to change, the Dock restarts."
            )
            Toggle("Keep Next and Previous Desktop Shortcuts", isOn: $keepsDesktopShortcuts)
                .id("Keep Next and Previous Desktop Shortcuts")
                .onChange(of: keepsDesktopShortcuts) { _, _ in
                    controller.updateHotkeyBindings(controller.settings.hotkeyBindings)
                }
            SettingsCaption("All other OmniSpaces shortcuts stop, except the one for Demo Mode.")
        }
        Section("When Demo Mode Turns Off") {
            Toggle("Put My Trackpad Gestures Back", isOn: $restoresGestures)
                .id("Put My Trackpad Gestures Back")
            SettingsCaption("When off, the gestures Demo Mode changed stay as macOS’s standard.")
        }
    }
}
