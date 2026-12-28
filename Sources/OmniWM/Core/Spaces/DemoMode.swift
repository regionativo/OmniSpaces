// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation
import Observation

// Demo Mode disengages OmniSpaces without quitting it: windows come back on screen, the bars go,
// and macOS has its menu bar, gestures and shortcuts back. The OmniSpaces icon in the menu bar
// stays, to engage it again. Launching OmniSpaces always starts engaged.
@MainActor
@Observable
final class DemoMode {
    static let restoresGesturesKey = "OmniSpacesDemoModeRestoresGestures"
    static let keepsDesktopShortcutsKey = "OmniSpacesDemoModeKeepsDesktopShortcuts"

    private(set) var isOn = false
    @ObservationIgnored var gestures = StandardGestures()

    private var defaults: UserDefaults {
        gestures.defaults
    }

    var standardGestures: Set<StandardGestures.Gesture> {
        Set(StandardGestures.Gesture.allCases.filter { defaults.object(forKey: $0.defaultsKey) as? Bool ?? true })
    }

    var restoresGestures: Bool {
        defaults.object(forKey: Self.restoresGesturesKey) as? Bool ?? true
    }

    var keepsDesktopShortcuts: Bool {
        defaults.bool(forKey: Self.keepsDesktopShortcutsKey)
    }

    // Demo Mode was on when OmniSpaces last quit.
    func recoverAtLaunch() {
        endGestures()
    }

    func set(_ on: Bool, _ controller: WMController) {
        guard isOn != on else { return }
        isOn = on
        NativeSpaceWorkspaceLink.log.notice("Demo Mode \(on ? "on" : "off")")
        controller.statusBarController?.dismissPanel()
        controller.updateHotkeyBindings(controller.settings.hotkeyBindings)
        if on {
            controller.quakeTerminalController.hideForProviderSwitch()
            controller.setEnabled(false)
            // Joins the stop that just began. Gestures restart the Dock, so windows go first.
            controller.serviceLifecycleManager.stopRestoringWindows { [weak self] in
                guard let self, isOn else { return }
                gestures.setStandard(standardGestures)
            }
        } else {
            endGestures()
            controller.setEnabled(true)
        }
        controller.statusBarController?.applyStatusItemVisibility()
        controller.refreshStatusBar()
    }

    private func endGestures() {
        guard gestures.hasSaved else { return }
        if restoresGestures { gestures.restore() } else { gestures.forget() }
    }

    func needsShortcuts(_ controller: WMController) -> Bool {
        isOn && controller.accessibilityPermissionGranted && !controller.serviceLifecycleManager.quitRequested
    }

    // The shortcuts that work now. Demo Mode keeps its own, to get back out, and if asked the ones
    // for the next and previous Desktop.
    func active(_ bindings: [HotkeyBinding]) -> [HotkeyBinding] {
        isOn ? bindings.filter { allows($0.command) } : bindings
    }

    private func allows(_ command: HotkeyCommand) -> Bool {
        switch command {
        case .toggleDemoMode: true
        case .workspace(.next),
             .workspace(.previous): keepsDesktopShortcuts
        default: false
        }
    }

    // OmniSpaces' commands are off in Demo Mode, so its few shortcuts are handled here. Returns
    // whether the shortcut was taken.
    func handle(_ command: HotkeyCommand, _ controller: WMController) -> Bool {
        if command == .toggleDemoMode {
            toggleSoon(controller)
            return true
        }
        guard isOn else { return false }
        if allows(command) { NativeSpaceWorkspaceLink.sendSpaceKey(next: command == .workspace(.next)) }
        return true
    }

    // On the next turn: a shortcut or menu must be done before the services under it stop.
    func toggleSoon(_ controller: WMController) {
        Task { @MainActor in self.set(!self.isOn, controller) }
    }
}
