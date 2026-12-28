// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation

// Each Desktop's own layout. It is saved by the Space's UUID, which macOS keeps across restarts
// (Space ids it does not), so a layout stays with its Desktop when Desktops are reordered. The
// layouts in the settings' workspace list go by number and are not used while Desktops are linked.
extension NativeSpaceWorkspaceLink {
    private static let layoutsKey = "OmniSpacesDesktopLayouts"

    // Tests replace it.
    static var layoutDefaults = UserDefaults.standard

    private static var savedLayouts: [String: String] {
        layoutDefaults.dictionary(forKey: layoutsKey) as? [String: String] ?? [:]
    }

    // Tells the settings which layout each Desktop has, under the Desktop's number now.
    static func applyDesktopLayouts(_ controller: WMController) {
        let saved = savedLayouts
        controller.settings.workspaces.desktopLayouts = controller.workspaceManager.desktopWorkspaces.desktops
            .map { desktop in
                WorkspaceConfiguration(
                    name: String(desktop.number),
                    layoutType: desktop.uuid.flatMap { saved[$0] }.flatMap(LayoutType.init(rawValue:))
                        ?? .defaultLayout
                )
            }
    }

    // Nil when Desktops are not linked and the settings' list decides, as in OmniWM.
    static func setLayout(
        _ layout: LayoutType, ofWorkspaceNamed name: String, _ controller: WMController
    ) -> ExternalCommandResult? {
        let linked = controller.workspaceManager.desktopWorkspaces
        guard isEnabled, linked.isLinked else { return nil }
        guard let uuid = linked.desktops.first(where: { String($0.number) == name })?.uuid else { return .noChange }
        let workspaces = controller.settings.workspaces
        let previous = workspaces.desktopLayouts ?? []
        guard previous.first(where: { $0.name == name })?.layoutType != layout else { return .noChange }
        var saved = savedLayouts
        saved[uuid] = layout == .defaultLayout ? nil : layout.rawValue
        layoutDefaults.set(saved, forKey: layoutsKey)
        applyDesktopLayouts(controller)
        workspaces.scriptFullscreenObserver?.workspaceLayoutsChanged(
            previous: previous, defaultLayout: workspaces.defaultLayoutType
        )
        log.notice("Desktop \(name): layout \(layout.rawValue)")
        return .executed
    }
}
