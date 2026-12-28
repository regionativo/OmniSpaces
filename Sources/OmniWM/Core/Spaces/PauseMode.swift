// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation
import Observation

// Pausing turns OmniSpaces off without quitting it: windows come back on screen, the bars go, and
// macOS has its shortcuts back, with the menu bar and gestures as the user had them. The OmniSpaces
// icon stays in the menu bar, to resume. Launching OmniSpaces never starts paused.
@MainActor
@Observable
final class PauseMode {
    static let keepsDesktopShortcutsKey = "OmniSpacesPauseKeepsDesktopShortcuts"

    private(set) var isPaused = false
    @ObservationIgnored var gestures = TrackpadGestures()

    var keepsDesktopShortcuts: Bool {
        gestures.defaults.bool(forKey: Self.keepsDesktopShortcutsKey)
    }

    func set(paused: Bool, _ controller: WMController) {
        guard isPaused != paused else { return }
        isPaused = paused
        NativeSpaceWorkspaceLink.log.notice("\(paused ? "paused" : "resumed")")
        controller.statusBarController?.dismissPanel()
        controller.updateHotkeyBindings(controller.settings.hotkeyBindings)
        if paused {
            controller.quakeTerminalController.hideForProviderSwitch()
            controller.setEnabled(false)
            // Joins the stop that just began. New gestures restart the Dock, so windows go first.
            controller.serviceLifecycleManager.stopRestoringWindows { [weak self] in
                guard let self, isPaused else { return }
                gestures.turnOff()
            }
        } else {
            gestures.turnOn()
            controller.setEnabled(true)
        }
        controller.statusBarController?.applyStatusItemVisibility()
        controller.refreshStatusBar()
    }

    func needsShortcuts(_ controller: WMController) -> Bool {
        isPaused && controller.accessibilityPermissionGranted && !controller.serviceLifecycleManager.quitRequested
    }

    // The shortcuts that work now. While paused, that is the one to resume, and if asked the ones
    // for the next and previous Desktop.
    func active(_ bindings: [HotkeyBinding]) -> [HotkeyBinding] {
        isPaused ? bindings.filter { allows($0.command) } : bindings
    }

    private func allows(_ command: HotkeyCommand) -> Bool {
        switch command {
        case .pauseOmniSpaces: true
        case .workspace(.next),
             .workspace(.previous): keepsDesktopShortcuts
        default: false
        }
    }

    // OmniSpaces' commands are off while paused, so its few shortcuts are handled here. Returns
    // whether the shortcut was taken.
    func handle(_ command: HotkeyCommand, _ controller: WMController) -> Bool {
        if command == .pauseOmniSpaces {
            toggleSoon(controller)
            return true
        }
        guard isPaused else { return false }
        if allows(command) { NativeSpaceWorkspaceLink.sendSpaceKey(next: command == .workspace(.next)) }
        return true
    }

    // On the next turn: a shortcut or menu must be done before the services under it stop.
    func toggleSoon(_ controller: WMController) {
        Task { @MainActor in self.set(paused: !self.isPaused, controller) }
    }
}
