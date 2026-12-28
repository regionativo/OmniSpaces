// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

import AppKit
import SwiftUI

struct MenuBarSettingsPage: View {
    @Bindable var settings: SettingsStore
    @Bindable var controller: WMController
    @Environment(SettingsNavigationModel.self) private var navigation

    private var selection: Binding<String> {
        Binding(get: { navigation.route.tab ?? "status" }, set: { navigation.selectTab($0) })
    }

    var body: some View {
        SettingsTabs(
            selection: selection,
            tabs: [
                ("macOS Status Item", "status"),
                ("Status Menu", "statusMenu"),
                ("Hidden Bar", "hidden")
            ].filter { !DesktopSettings.hides(SettingsRoute(section: .menuBar, tab: $0.1)) }
        ) { tab in
            if tab == "hidden" {
                HiddenBarSettingsTab(settings: settings, controller: controller)
            } else if tab == "statusMenu" {
                StatusMenuSettingsTab(settings: settings)
            } else {
                Form {
                    Section("Status Bar") {
                        Toggle("Show OmniSpaces in Menu Bar", isOn: Bindable(settings.statusBar).enabled)
                            .id("Show OmniSpaces in Menu Bar")
                            .settingsField(.statusBarEnabled)
                            .help(
                                "When off, open Settings from the command palette, with a shortcut you assign or omniwmctl, or by opening OmniSpaces again"
                            )
                            .onChange(of: settings.statusBar.enabled) { _, _ in
                                controller.statusBarController?.applyStatusItemVisibility()
                            }
                        Toggle("Show Layout", isOn: Bindable(settings.statusBar).showLayout)
                            .id("Show Layout")
                            .settingsField(.statusBarShowLayout)
                            .onChange(of: settings.statusBar.showLayout) { _, _ in
                                controller.refreshStatusBar()
                                controller.requestWorkspaceBarRefresh()
                            }
                        Toggle("Show Current Desktop", isOn: Bindable(settings.statusBar).showWorkspaceName)
                            .id("Show Current Desktop")
                            .settingsField(.statusBarShowWorkspaceName)
                            .onChange(of: settings.statusBar.showWorkspaceName) { _, _ in
                                controller.refreshStatusBar()
                            }
                            .disabled(settings.statusBar.pillStyle)
                        Toggle("Desktop Pills", isOn: Bindable(settings.statusBar).pillStyle)
                            .id("Desktop Pills")
                            .settingsField(.statusBarPillStyle)
                            .onChange(of: settings.statusBar.pillStyle) { _, _ in
                                controller.refreshStatusBar()
                            }
                        Toggle("Show All Displays", isOn: Bindable(settings.statusBar).showAllMonitors)
                            .id("Show All Displays")
                            .settingsField(.statusBarShowAllMonitors)
                            .onChange(of: settings.statusBar.showAllMonitors) { _, _ in
                                controller.refreshStatusBar()
                            }
                            .disabled(!settings.statusBar.pillStyle)
                        Toggle("Show Desktop State Badges", isOn: Bindable(settings.statusBar).showStateBadges)
                            .id("Show Desktop State Badges")
                            .settingsField(.statusBarShowStateBadges)
                            .onChange(of: settings.statusBar.showStateBadges) { _, _ in
                                controller.refreshStatusBar()
                            }
                            .disabled(!settings.statusBar.pillStyle)
                        // OmniSpaces: a Desktop's number is its only name.
                        if !DesktopSettings.isActive {
                            Toggle("Use Workspace Number", isOn: Bindable(settings.statusBar).useWorkspaceId)
                                .id("Use Workspace Number")
                                .settingsField(.statusBarUseWorkspaceId)
                                .onChange(of: settings.statusBar.useWorkspaceId) { _, _ in
                                    controller.refreshStatusBar()
                                }
                                .disabled(!settings.statusBar.showsWorkspace)
                        }
                        Toggle("Show Focused App", isOn: Bindable(settings.statusBar).showAppNames)
                            .id("Show Focused App")
                            .settingsField(.statusBarShowAppNames)
                            .onChange(of: settings.statusBar.showAppNames) { _, _ in
                                controller.refreshStatusBar()
                            }
                            .disabled(!settings.statusBar.showsWorkspace)
                        Toggle("Show Menu Bar Icon", isOn: Bindable(settings.statusBar).showIcon)
                            .id("Show Menu Bar Icon")
                            .settingsField(.statusBarShowIcon)
                            .onChange(of: settings.statusBar.showIcon) { _, _ in
                                controller.refreshStatusBar()
                            }
                            .disabled(!settings.statusBar.showsWorkspace && !settings.statusBar.showLayout)
                        SettingsCaption(
                            "Controls OmniSpaces’ item in the macOS menu bar. Show Layout adds the active Desktop’s layout to the macOS status item and OmniSpaces buttons on OmniShell bars. Show Current Desktop adds the active Desktop and enables the app name\(DesktopSettings.isActive ? " option" : " and number options")."
                        )
                    }
                    .id("Status Bar")
                    if DesktopSettings.isActive {
                        Section("macOS Menu Bar") { MenuBarPeekToggle(controller: controller) }
                    }
                }
                .formStyle(.grouped)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }
}
