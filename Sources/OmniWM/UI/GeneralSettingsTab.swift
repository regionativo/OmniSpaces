// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

import AppKit
import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var settings: SettingsStore
    @Bindable var controller: WMController
    @State private var loginItems = LoginItemManager()
    @State private var loginRefresh = 0

    var body: some View {
        let startAtLogin = Binding(get: { loginItems.isEnabled }, set: { enabled in
            Task { await loginItems.setEnabled(enabled) }
        })
        Form {
            Section("Startup") {
                Toggle("Start at Login", isOn: startAtLogin)
                    .id("Start at Login")
                    .disabled(loginItems.isRefreshing)
                    .task(id: loginRefresh) { await loginItems.refresh() }
                    .onReceive(
                        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
                    ) { _ in
                        loginRefresh &+= 1
                    }
                if loginItems.requiresApproval {
                    Button("Open Login Items Settings...") {
                        LoginItemManager.openLoginItemsSettings()
                    }
                    .id("Open Login Items Settings...")
                    SettingsCaption(
                        "macOS needs your approval before OmniSpaces can start at login. Approve it under System Settings > General > Login Items."
                    )
                }
                if let loginItemError = loginItems.lastErrorDescription {
                    SettingsCaption("Could not update the login item: \(loginItemError)")
                }
                SettingsCaption("Launches OmniSpaces automatically when you log in.")
            }
            .id("Startup")

            DemoModeSettingsSection(controller: controller)

            Section("Settings Window") {
                Toggle("Tile Settings Window", isOn: $settings.tileSettingsWindow)
                    .id("Tile Settings Window")
                    .settingsField(.generalTileSettingsWindow)
                SettingsCaption("Applies the next time you open Settings.")
            }
            .id("Settings Window")

            Section("Updates") {
                Toggle("Check for Updates Automatically", isOn: $settings.updateChecksEnabled)
                    .id("Check for Updates Automatically")
                    .settingsField(.generalUpdateChecksEnabled)

                SettingsCaption(
                    "Checks GitHub for updates to your community styles on launch, at most once a day. OmniSpaces itself is updated by building it."
                )
            }
            .id("Updates")
        }
        .formStyle(.grouped)
    }
}
