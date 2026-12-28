// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
import Foundation

// Switches Desktops by pressing macOS's own shortcuts, so the switch is native and smooth.
extension NativeSpaceWorkspaceLink {
    struct KeyPress: Equatable {
        let key: CGKeyCode
        let flags: CGEventFlags
    }

    struct PendingFocus {
        let token: WindowToken
        let workspaceId: WorkspaceDescriptor.ID
        let origin: ManagedFocusOrigin
        let expires: Date
    }

    // Tests replace these: no real keys, settings, panels or pointer.
    static var press: @MainActor (KeyPress) -> Bool = postKeyPress
    static var desktopShortcut: @MainActor (Int) -> KeyPress? = systemDesktopShortcut
    static var showNotice: @MainActor (String, WMController) -> Void = DesktopSwitchNotice.show

    // The display macOS's ctrl-arrows act on: the one with the pointer.
    static var spaceKeyMonitor: @MainActor (WorkspaceManager) -> Monitor? = {
        NSEvent.mouseLocation.monitorApproximation(in: $0.monitors)
    }

    private static var pendingFocus: PendingFocus?

    // Presses ctrl-right or ctrl-left, macOS's "Move to the next/previous Space".
    @discardableResult
    static func sendSpaceKey(next: Bool) -> Bool {
        let flags: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskNumericPad]
        guard press(KeyPress(key: next ? 124 : 123, flags: flags)) else { return false }
        log.notice("sent ctrl-\(next ? "right" : "left")")
        return true
    }

    // Next, previous and back, all through macOS. Nil with native Spaces off. `monitorId` is set when
    // the action came from one display's bar, whichever display the pointer is on.
    static func switchRelative(
        _ action: WorkspaceAction, on monitorId: Monitor.ID?, _ controller: WMController
    ) -> ExternalCommandResult? {
        guard isEnabled else { return nil }
        let wrapsAround = controller.settings.workspaces.switchWrapAroundUntracked
        switch action {
        case .next,
             .previous:
            return switchToNeighbor(next: action == .next, wrapsAround: wrapsAround, on: monitorId, controller)
        case .backAndForth:
            return goBack(on: monitorId, controller)
        default:
            return nil
        }
    }

    static func switchToNeighbor(
        next: Bool, wrapsAround: Bool, on monitorId: Monitor.ID?, _ controller: WMController
    ) -> ExternalCommandResult {
        if let monitorId {
            let manager = controller.workspaceManager
            guard let current = manager.activeWorkspaceOrFirst(on: monitorId),
                  let target = manager.adjacentWorkspaceInOrder(
                      on: monitorId, from: current.id, offset: next ? 1 : -1, wrapAround: wrapsAround, skipEmpty: false
                  )
            else { return .noChange }
            return switchToDesktop(of: target.id, controller) ? .executed : .noChange
        }
        if wrapsAround, let target = wrapTarget(next: next, controller) {
            return switchToDesktop(of: target, controller) ? .executed : .noChange
        }
        return sendSpaceKey(next: next) ? .executed : .noChange
    }

    // Ctrl-arrows stop at a display's first and last Space. There, the Desktop at the other end.
    private static func wrapTarget(next: Bool, _ controller: WMController) -> WorkspaceDescriptor.ID? {
        guard let monitor = spaceKeyMonitor(controller.workspaceManager) else { return nil }
        let displays = managedSpaces()
        let desktops = linkedDesktops(controller).bySpace
        guard let display = displays.first(where: { display in
            display.spaceIds.contains { desktops[$0]?.monitorId == monitor.id }
        }) else { return nil }
        guard display.currentSpaceId == (next ? display.spaceIds.last : display.spaceIds.first) else { return nil }
        let ordered = next ? display.spaceIds : display.spaceIds.reversed()
        guard let other = ordered.first(where: { desktops[$0] != nil }), other != display.currentSpaceId
        else { return nil }
        return desktops[other]?.workspaceId
    }

    // The Desktop last shown on the display; `followActiveSpaces` records it on every switch.
    @discardableResult
    static func goBack(on monitorId: Monitor.ID?, _ controller: WMController) -> ExternalCommandResult {
        let manager = controller.workspaceManager
        guard let monitorId = monitorId
            ?? controller.workspaceNavigationHandler.interactionMonitorId(for: controller),
            let previous = manager.previousWorkspace(on: monitorId),
            handlesSwitch(to: previous.id, controller)
        else { return .noChange }
        return switchToDesktop(of: previous.id, controller) ? .executed : .noChange
    }

    // Whether macOS should handle a switch to this workspace: it is linked to a Desktop that is not
    // showing now. A workspace already showing on its display is left to OmniWM, which then only
    // moves focus there.
    static func handlesSwitch(to workspaceId: WorkspaceDescriptor.ID, _ controller: WMController) -> Bool {
        guard isEnabled else { return false }
        let manager = controller.workspaceManager
        let name = manager.descriptor(for: workspaceId)?.name ?? "?"
        guard let monitorId = manager.monitorId(for: workspaceId) else {
            log.notice("switch to workspace \(name): it has no display, left to OmniWM")
            return false
        }
        let showing = manager.activeWorkspace(on: monitorId)?.id == workspaceId
        log.notice("switch to workspace \(name): \(showing ? "already showing, left to OmniWM" : "asking macOS")")
        return !showing
    }

    // Switches to the workspace's Desktop by pressing macOS's "Switch to Desktop N" shortcut, as
    // set in System Settings > Keyboard > Keyboard Shortcuts > Mission Control. When it can't,
    // it says why on screen.
    @discardableResult
    static func switchToDesktop(of workspaceId: WorkspaceDescriptor.ID, _ controller: WMController) -> Bool {
        guard let target = linkedDesktops(controller).bySpace.values.first(where: { $0.workspaceId == workspaceId })
        else {
            let name = controller.workspaceManager.descriptor(for: workspaceId)?.name ?? "?"
            log.notice("workspace \(name) has no Desktop")
            showNotice("Workspace \(name) has no Desktop. Add one in Mission Control.", controller)
            return false
        }
        let number = target.desktopNumber
        guard let shortcut = desktopShortcut(number) else {
            log.notice("Desktop \(number) has no shortcut")
            showNotice(
                "Turn on “Switch to Desktop \(number)” in System Settings → Keyboard → "
                    + "Keyboard Shortcuts → Mission Control.",
                controller
            )
            return false
        }
        guard press(shortcut) else { return false }
        log.notice("sent Switch to Desktop \(number)")
        return true
    }

    // Focuses this window once OmniWM has followed macOS to its workspace (within 2 seconds).
    static func focusAfterSwitch(token: WindowToken, workspaceId: WorkspaceDescriptor.ID, origin: ManagedFocusOrigin) {
        pendingFocus = PendingFocus(token: token, workspaceId: workspaceId, origin: origin, expires: Date() + 2)
    }

    static func focusPendingWindow(_ controller: WMController, switched: Set<WorkspaceDescriptor.ID>) {
        guard let pending = pendingFocus, switched.contains(pending.workspaceId) else { return }
        pendingFocus = nil
        let manager = controller.workspaceManager
        guard Date() < pending.expires,
              let monitorId = manager.monitorId(for: pending.workspaceId),
              manager.activeWorkspace(on: monitorId)?.id == pending.workspaceId
        else { return }
        controller.windowActionHandler.navigateToWindowInternal(
            token: pending.token, workspaceId: pending.workspaceId, focusOrigin: pending.origin
        )
    }

    // The flags are set outright, so the modifiers of the hotkey that got us here (still held)
    // do not leak in.
    private static func postKeyPress(_ press: KeyPress) -> Bool {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: press.key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: press.key, keyDown: false)
        else { return false }
        for event in [down, up] {
            event.flags = press.flags
            event.post(tap: .cghidEventTap)
        }
        return true
    }

    // macOS's shortcut for "Switch to Desktop N" (symbolic hot keys 118 onward), if it is on.
    static func systemDesktopShortcut(_ desktopNumber: Int) -> KeyPress? {
        guard (1 ... 16).contains(desktopNumber),
              let all = CFPreferencesCopyAppValue(
                  "AppleSymbolicHotKeys" as CFString,
                  "com.apple.symbolichotkeys" as CFString
              )
              as? [String: Any],
              let entry = all[String(117 + desktopNumber)] as? [String: Any],
              (entry["enabled"] as? Bool) == true,
              let parameters = (entry["value"] as? [String: Any])?["parameters"] as? [Int],
              parameters.count == 3, parameters[1] != 65535
        else { return nil }
        return KeyPress(key: CGKeyCode(parameters[1]), flags: CGEventFlags(rawValue: UInt64(parameters[2])))
    }
}
