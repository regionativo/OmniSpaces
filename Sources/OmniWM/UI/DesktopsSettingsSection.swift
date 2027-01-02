// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
import SwiftUI

// The Desktops macOS has now. They are added, removed and reordered in Mission Control, so only
// the layout can be set here.
struct DesktopsSettingsSection: View {
    enum Shortcut: Equatable {
        case on, off
        // macOS has "Switch to Desktop N" for the first 16 only.
        case unavailable
    }

    struct Row: Identifiable, Equatable {
        let desktop: NativeDesktop
        let display: String
        let layout: LayoutType
        let shortcut: Shortcut

        var id: UInt64 {
            desktop.spaceId
        }
    }

    static let anchor = "Desktops"
    static let group = SettingsGroup(
        title: "Your Desktops", icon: "rectangle.3.group", tint: .blue, otherAnchors: [anchor]
    )
    static let keyboardSettingsURLString = "x-apple.systempreferences:com.apple.Keyboard-Settings.extension"

    let settings: SettingsStore
    let controller: WMController
    @State private var refreshes = 0

    var body: some View {
        // Reading the count draws the list again when the shortcuts may have changed.
        let rows = refreshes >= 0 ? Self.rows(controller) : []
        Group {
            if rows.isEmpty {
                Text("macOS has not listed its Desktops yet.")
                    .foregroundStyle(.secondary)
            }
            ForEach(rows, content: row)
            SettingsCaption(
                "Add, remove and reorder Desktops in Mission Control. A layout stays with its Desktop when its number changes. To switch to a Desktop by number, its “Switch to Desktop” shortcut must be on in macOS: Keyboard Shortcuts → Mission Control."
            )
            Button("Open Keyboard Settings…") {
                if let url = URL(string: Self.keyboardSettingsURLString) { NSWorkspace.shared.open(url) }
            }
        }
        .id(Self.anchor)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func row(_ row: Row) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Desktop \(row.desktop.number)")
                Text(row.display).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            shortcutLabel(row)
            Picker("Layout of Desktop \(row.desktop.number)", selection: Binding(
                get: { row.layout },
                set: {
                    controller.commandHandler.setWorkspaceLayout($0, forWorkspaceNamed: String(row.desktop.number))
                }
            )) {
                ForEach(LayoutType.allCases) { layout in
                    Text(layout.localizedDisplayName).tag(layout)
                }
            }
            .labelsHidden()
            .frame(width: 160, alignment: .trailing)
            // Without a UUID there is nothing to save the layout under.
            .disabled(row.desktop.uuid == nil)
        }
    }

    @ViewBuilder
    private func shortcutLabel(_ row: Row) -> some View {
        switch row.shortcut {
        case .on:
            Label("Shortcut on", systemImage: "checkmark.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .off:
            Label("Shortcut off", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
                .help("Turn on “Switch to Desktop \(row.desktop.number)” in macOS to switch to it by number.")
        case .unavailable:
            Text("No macOS shortcut")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func refresh() {
        MissionControlGestureProbe.synchronizePreferences(in: "com.apple.symbolichotkeys")
        refreshes += 1
    }

    static func rows(_ controller: WMController) -> [Row] {
        // Set again whenever Desktops change, so the list follows Mission Control.
        let layouts = controller.settings.workspaces.desktopLayouts ?? []
        let monitors = controller.workspaceManager.monitors
        let labels = MonitorSettingsTabModel.displayLabels(for: monitors)
        return controller.workspaceManager.desktopWorkspaces.desktops.map { desktop in
            let monitor = desktop.output?.resolveMonitor(in: monitors)
            let shortcut: Shortcut = if desktop.number > 16 {
                .unavailable
            } else {
                NativeSpaceWorkspaceLink.desktopShortcut(desktop.number) == nil ? .off : .on
            }
            return Row(
                desktop: desktop,
                display: monitor.map { labels[$0.id]?.numberedName ?? $0.name }
                    ?? desktop.output?.name ?? "Unknown display",
                layout: layouts.first { $0.name == String(desktop.number) }?.layoutType ?? .defaultLayout,
                shortcut: shortcut
            )
        }
    }
}

struct ReverseWheelSwitchToggle: View {
    @AppStorage(StatusBarController.reverseWheelKey) private var isOn = false

    var body: some View {
        Toggle("Reverse Wheel Direction", isOn: $isOn)
            .id("Reverse Wheel Direction")
        SettingsCaption(
            "Turns the wheel the other way when you scroll over the menu bar icon, the OmniShell logo or the Desktop strip to switch Desktops."
        )
    }
}

struct MenuBarPeekToggle: View {
    static let anchor = "Peek at the Menu Bar with Option"
    static let group = SettingsGroup(
        title: "The macOS menu bar", icon: "menubar.rectangle", tint: .mint, otherAnchors: [anchor]
    )

    let controller: WMController
    @AppStorage(MenuBarPeek.defaultsKey) private var isOn = true

    var body: some View {
        Toggle(Self.anchor, isOn: $isOn)
            .id(Self.anchor)
            .onChange(of: isOn) { _, isOn in
                if isOn { MenuBarPeek.start(controller) } else { MenuBarPeek.stop() }
            }
        SettingsCaption(
            "Where a bar covers the macOS menu bar, hold Option and push the pointer to the top edge of the display to show the menu bar."
        )
    }
}

// The Workspaces page while workspaces are Desktops: macOS adds, removes and places them, so the
// page lists them and keeps the settings for all of them.
struct DesktopsSettingsPage: View {
    let settings: SettingsStore
    let controller: WMController
    @Bindable var navigation: SettingsNavigationModel

    static var groups: [SettingsGroup] {
        [DesktopsSettingsSection.group] + WorkspacesSettingsPage.groups.map { group in
            var renamed = SettingsGroup(
                title: DesktopSettings.title(group.title), icon: group.icon, tint: group.tint,
                toggle: group.toggle, keys: group.keys, otherAnchors: group.otherAnchors,
                isFolded: group.isFolded, isTrailing: group.isTrailing
            )
            if group == WorkspacesSettingsPage.groups.first {
                renamed = renamed.adding(anchors: ["Reverse Wheel Direction"])
            }
            return renamed
        }
    }

    var body: some View {
        let groups = Self.groups
        SettingsGroupList(
            groups: groups,
            context: SettingsControlContext(settings: settings, controller: controller, undo: navigation.undo),
            navigation: navigation,
            extra: { group in
                if group == DesktopsSettingsSection.group {
                    DesktopsSettingsSection(settings: settings, controller: controller)
                } else if group == groups.dropFirst().first {
                    ReverseWheelSwitchToggle()
                }
            },
            after: { _ in EmptyView() }
        )
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }
}
