// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

// What Settings, the Command Palette and the status menu leave out while workspaces are Desktops:
// controls that macOS has taken over. The code and the saved settings stay, so OmniWM's own
// behaviour is all there when native Spaces is off.
@MainActor
enum DesktopSettings {
    static var isActive: Bool {
        NativeSpaceWorkspaceLink.isEnabled
    }

    // Single controls that macOS has taken over.
    private static let hiddenControls: Set<SettingsControlKey> = [
        .slideWorkspaces, .slideDirection, .borderFade, .borderFadeTime, .statusNumber,
        .overviewOn, .overviewZoom, .overviewInvert, .overviewWheel, .overviewButton,
        .overviewBackdrop, .overviewNormal, .overviewHovered, .overviewMatch, .overviewSelected
    ]

    static func hides(_ section: SettingsSection) -> Bool {
        isActive && section == .overview
    }

    static func hides(_ key: SettingsControlKey) -> Bool {
        isActive && (hiddenControls.contains(key) || hides(key.info.section))
    }

    // Page and topic titles are read off the main actor, so these go by the setting alone.
    nonisolated static func hides(_ page: SettingsTopic.Page) -> Bool {
        NativeSpaceWorkspaceLink.isEnabledAnywhere && page.section == .overview
    }

    // Groups of controls on a page, by their anchors: the hidden bar's icons.
    static func hides(_ group: SettingsGroup) -> Bool {
        isActive && group.otherAnchors.contains("Hidden Bar")
    }

    static func hides(_ route: SettingsRoute) -> Bool {
        guard isActive else { return false }
        return hides(route.section) || route.section == .menuBar && route.anchor.map(hiddenBarAnchors.contains) == true
    }

    static func hides(_ entry: SettingsSearchEntry) -> Bool {
        guard isActive else { return false }
        return hides(entry.route) || entry.control.map(hides) == true
            || entry.route.section == .workspaces && hiddenWorkspaceEntries.contains(entry.title)
    }

    // What the Desktops page has no place for: macOS names, adds and places Desktops.
    private static let hiddenWorkspaceEntries: Set = [
        "Workspace name", "Home display of a workspace", "Add or delete a workspace"
    ]

    private static let hiddenBarAnchors: Set = [
        "Hidden Bar", "Enable Hidden Bar", "Open Full Disk Access Settings", "Apps to Hide", "Hidden Icons Bar",
        "Rehide Delay"
    ]

    // Titles that say Desktop instead of workspace. The same title without native Spaces.
    nonisolated static func title(_ title: String) -> String {
        guard NativeSpaceWorkspaceLink.isEnabledAnywhere else { return title }
        return switch title {
        case "Workspaces": "Desktops"
        case "Workspaces and Displays": "Desktops and Displays"
        case "All workspaces": "All Desktops"
        default: title
        }
    }

    static func hides(_ command: HotkeyCommand) -> Bool {
        guard isActive else { return false }
        return switch command {
        case .overviewShortcut,
             .presentation(.hiddenBar),
             .presentation(.overview),
             .renameWorkspace,
             .workspace(.moveWorkspaceToMonitor),
             .workspace(.swapWithMonitor): true
        default: false
        }
    }

    static func hides(_ gesture: GestureAssignmentAction) -> Bool {
        isActive && (gesture == .workspaces || gesture == .overview)
    }

    static func hides(_ control: StatusMenuControl) -> Bool {
        isActive && control == .hiddenBarEnabled
    }

    static func hides(_ item: StatusMenuItem) -> Bool {
        // OmniSpaces never offers OmniWM's releases.
        item == .checkForUpdates || isActive && item == .hiddenIcons
    }

    nonisolated static var menuBarAliases: [String] {
        ["status bar", "menu bar", "icons", "status menu", "controls"]
            + (NativeSpaceWorkspaceLink.isEnabledAnywhere ? [] : ["hidden bar"])
    }

    // Help texts that say "Desktop" instead of "workspace". Nil without native Spaces.
    static var goBackTitle: String? {
        isActive ? "Go Back When Switching to the Current Desktop" : nil
    }

    static var goBackHelp: String? {
        isActive
            ? "A Desktop’s shortcut or Command Palette entry, used while you are on that Desktop, returns to the previous Desktop instead. omniwmctl is not affected."
            : nil
    }

    static var reopenedAppsHelp: String? {
        isActive
            ? "When an app quits and opens again within two minutes, its windows get their Niri column width back if they open on the Desktop they were on. macOS chooses the Desktop. After OmniSpaces or your Mac restarts, this also works for an app’s only window when its title changed."
            : nil
    }

    static var scratchpadHelp: String? {
        isActive
            ? "The revealed scratchpad is parked when a window outside it takes focus, and that window keeps focus. Moving between the scratchpad’s own windows, hovering and scrolling leave it open. An app that brings its own window forward also hides it."
            : nil
    }

    // The settings only OmniSpaces has.
    static var searchEntries: [SettingsSearchEntry] {
        guard isActive else { return [] }
        let pause = [PauseSettingsSection.anchor, PauseSettingsSection.shortcutsAnchor].map {
            SettingsSearchEntry(
                title: $0, route: SettingsRoute(section: .general, anchor: $0),
                keywords: ["pause", "resume", "disable", "demo", "presentation", "gestures"]
            )
        }
        return pause + [
            SettingsSearchEntry(
                title: "Desktops", route: SettingsRoute(section: .workspaces),
                keywords: ["workspaces", "spaces", "mission control"]
            ),
            SettingsSearchEntry(
                title: "Desktop Layouts and Shortcuts",
                route: SettingsRoute(section: .workspaces, anchor: DesktopsSettingsSection.anchor),
                keywords: ["workspace", "spaces", "mission control", "switch to desktop"]
            ),
            SettingsSearchEntry(
                title: "Reverse Wheel Direction",
                route: SettingsRoute(section: .workspaces, anchor: "Reverse Wheel Direction"),
                keywords: ["scroll", "mouse"]
            ),
            SettingsSearchEntry(
                title: MenuBarPeekToggle.anchor,
                route: SettingsRoute(section: .menuBar, anchor: MenuBarPeekToggle.anchor)
            )
        ]
    }

    // The Desktops an app rule can name. Nil when the settings' workspace list decides.
    static func workspaceNames(_ controller: WMController) -> [String]? {
        guard isActive, controller.workspaceManager.desktopWorkspaces.isLinked else { return nil }
        return controller.workspaceManager.desktopWorkspaces.workspaceNames
    }
}
