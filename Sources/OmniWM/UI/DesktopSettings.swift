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
        .appearance: ["Slide Workspace Switches", "Slide Direction"],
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

    // The settings only OmniSpaces has.
    static var searchEntries: [SettingsSearchEntry] {
        guard isActive else { return [] }
        return [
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
