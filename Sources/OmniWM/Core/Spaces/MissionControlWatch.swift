// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import CoreGraphics
import Foundation

// Knows whether Mission Control is open, so the bar can step aside: it covers the Desktops at
// the top of Mission Control.
//
// macOS 27.3 no longer sends the Dock's Accessibility events for this. The window server sends
// its front-app event (1508) as Mission Control starts to open and to close. Mission Control is
// drawn in the Dock's full-screen window (layer 20), which is on screen only then, or while a
// hidden Dock is showing. It comes and goes a moment after the event, so look for up to a second.
// While it counts as open, keep checking until it is gone: the window also shows while the Dock
// restarts (demo mode's `killall Dock` right before OmniWM starts), with no event after it.
@MainActor
enum MissionControlWatch {
    private(set) static var isOpen = false
    private static var look: Task<Void, Never>?
    private static var whileOpen: Task<Void, Never>?

    // Tests replace it.
    static var dockOverlayIsOnScreen: () -> Bool = {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains {
            $0[kCGWindowOwnerName as String] as? String == "Dock" && $0[kCGWindowLayer as String] as? Int == 20
        }
    }

    static func windowServerSignalled(_ controller: WMController) {
        guard NativeSpaceWorkspaceLink.isEnabled else { return }
        look?.cancel()
        look = Task { @MainActor [weak controller] in
            for _ in 0 ..< 20 {
                guard !Task.isCancelled, let controller else { return }
                let now = dockOverlayIsOnScreen()
                if now != isOpen {
                    set(open: now, controller)
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    static func set(open: Bool, _ controller: WMController) {
        guard open != isOpen else { return }
        isOpen = open
        NativeSpaceWorkspaceLink.log.notice("Mission Control \(open ? "opened: bar hidden" : "closed: bar back")")
        controller.surfaceReconciler.noteWorldChanged()
        whileOpen?.cancel()
        whileOpen = open ? watchUntilClosed(controller) : nil
    }

    private static func watchUntilClosed(_ controller: WMController) -> Task<Void, Never> {
        Task { @MainActor [weak controller] in
            while !Task.isCancelled, isOpen {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let controller else { return }
                if !dockOverlayIsOnScreen() {
                    set(open: false, controller)
                    return
                }
            }
        }
    }
}
