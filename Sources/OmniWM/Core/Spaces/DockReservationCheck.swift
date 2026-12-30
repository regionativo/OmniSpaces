// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit

// After OmniSpaces restarts the Dock to apply trackpad gestures, macOS sometimes goes on reserving
// the Dock's edge although the Dock hides itself, so windows leave a strip free there. Seen on
// macOS 27.3 with the Dock on the right; restarting the Dock again clears it. So once the Dock is
// back, look, and if the strip is held, restart it one more time.
@MainActor
enum DockReservationCheck {
    // An auto-hidden Dock keeps a few points of its edge; a shown one keeps its full size.
    static let heldThreshold: CGFloat = 10

    enum Edge: String {
        case left, bottom, right
    }

    static func inset(frame: CGRect, visible: CGRect, edge: Edge) -> CGFloat {
        switch edge {
        case .left: visible.minX - frame.minX
        case .bottom: visible.minY - frame.minY
        case .right: frame.maxX - visible.maxX
        }
    }

    static func isHeld(screens: [(frame: CGRect, visible: CGRect)], edge: Edge, autohides: Bool) -> Bool {
        autohides && screens.contains { inset(frame: $0.frame, visible: $0.visible, edge: edge) > heldThreshold }
    }

    private static var pending: Task<Void, Never>?

    // Called right after the Dock is told to restart. Looks twice, a second apart, so a Dock that is
    // still starting up is not mistaken for a held strip.
    static func scheduleAfterRestart() {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, heldNow() else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, heldNow() else { return }
            NativeSpaceWorkspaceLink.log.notice("macOS still keeps the hidden Dock's edge: restarting the Dock")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            process.arguments = ["Dock"]
            try? process.run()
        }
    }

    private static func heldNow() -> Bool {
        CFPreferencesAppSynchronize("com.apple.dock" as CFString)
        let autohides = CFPreferencesGetAppBooleanValue("autohide" as CFString, "com.apple.dock" as CFString, nil)
        let orientation = CFPreferencesCopyAppValue("orientation" as CFString, "com.apple.dock" as CFString) as? String
        return isHeld(
            screens: NSScreen.screens.map { ($0.frame, $0.visibleFrame) },
            edge: orientation.flatMap(Edge.init(rawValue:)) ?? .bottom,
            autohides: autohides
        )
    }
}
