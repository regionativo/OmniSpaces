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

    // Anchors of single controls, by the page they are on.
    private static let hiddenAnchors: [SettingsSection: Set<String>] = [
        .appearance: ["Slide Workspace Switches", "Slide Direction", "Fade In Focus Border"],
        .menuBar: ["Use Workspace Number"],
        .workspaces: ["Delete Workspace", "Cancel", "Display Name (optional)", "Layout", "Home Monitor"]
    ]

    static func hides(_ section: SettingsSection) -> Bool {
        isActive && section == .overview
    }

    static func hides(_ route: SettingsRoute) -> Bool {
        guard isActive else { return false }
        return hides(route.section)
            || route.section == .menuBar && route.tab == "hidden"
            || route.anchor.map { hiddenAnchors[route.section]?.contains($0) == true } == true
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
        isActive && item == .hiddenIcons
    }

    static var menuBarAliases: [String] {
        ["status bar", "menu bar", "icons", "status menu", "controls"] + (isActive ? [] : ["hidden bar"])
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
        let demoMode = [
            DemoModeSettingsSection.anchor, "Swipe Between Desktops", "Swipe Up for Mission Control",
            "Swipe Down for App Exposé", "Keep Next and Previous Desktop Shortcuts", "Put My Trackpad Gestures Back"
        ].map {
            SettingsSearchEntry(
                title: $0, route: SettingsRoute(section: .general, anchor: $0),
                keywords: ["demo", "presentation", "disengage", "gestures"]
            )
        }
        return demoMode + [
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
                title: "Peek at the Menu Bar with Option",
                route: SettingsRoute(section: .menuBar, tab: "status", anchor: "Peek at the Menu Bar with Option")
            )
        ]
    }

    // The Desktops an app rule can name. Nil when the settings' workspace list decides.
    static func workspaceNames(_ controller: WMController) -> [String]? {
        guard isActive, controller.workspaceManager.desktopWorkspaces.isLinked else { return nil }
        return controller.workspaceManager.desktopWorkspaces.workspaceNames
    }
}
