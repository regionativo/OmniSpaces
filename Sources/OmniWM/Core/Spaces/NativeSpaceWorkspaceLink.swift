// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
import Foundation

/// Links each display's native Desktops to that display's workspaces by position: Desktop N shows
/// the display's Nth workspace. macOS owns switching and hiding; OmniWM only follows the Space.
///
/// Prototype switch, on by default: `defaults write com.barut.OmniWM.dev OmniSpacesNativeSpaces -bool false`.
@MainActor
enum NativeSpaceWorkspaceLink {
    static let log = LogChannel(category: "native-spaces")

    static var isEnabled: Bool {
        if let isEnabledForTests { return isEnabledForTests }
        return UserDefaults.standard.object(forKey: "OmniSpacesNativeSpaces") as? Bool ?? true
    }

    /// Off under XCTest, so upstream tests keep OmniWM's own behaviour and never press real keys.
    static var isEnabledForTests: Bool? = NSClassFromString("XCTestCase") != nil ? false : nil

    /// The window server's Spaces per display; tests replace it.
    static var managedSpaces: () -> [ManagedDisplaySpaces] = { SkyLight.shared.managedSpaces() }

    struct Target: Equatable {
        let monitorId: Monitor.ID
        let workspaceId: WorkspaceDescriptor.ID
        let desktopNumber: Int
    }

    /// The workspace linked to the Desktop each display shows now. A display showing a full-screen
    /// app, or a Desktop past its last workspace, has none.
    static func currentTargets(_ controller: WMController) -> [Target] {
        linkedDesktops(controller).current
    }

    /// Every Desktop's linked workspace, by Space id, and the ones shown now.
    static func linkedDesktops(_ controller: WMController) -> (bySpace: [UInt64: Target], current: [Target]) {
        let manager = controller.workspaceManager
        let monitors = manager.monitors
        guard !monitors.isEmpty else { return ([:], []) }

        var bySpace: [UInt64: Target] = [:]
        var current: [Target] = []
        for display in managedSpaces() {
            let identifier = SpaceTopology(
                displays: [.init(
                    displayIdentifier: display.displayIdentifier,
                    spaceIds: display.spaceIds,
                    currentSpaceId: display.currentSpaceId
                )]
            ).normalizingDisplayIdentifiers(using: monitors).displays[0].displayIdentifier
            guard let monitor = monitors.first(where: {
                ($0.displayUUID ?? String($0.displayId)).caseInsensitiveCompare(identifier) == .orderedSame
            }) else { continue }

            // Mission Control order; full-screen apps are not Desktops.
            let desktops = display.spaceIds.filter { !display.fullscreenSpaceIds.contains($0) }
            let workspaces = manager.workspaces(on: monitor.id)
            for (index, spaceId) in desktops.enumerated() where index < workspaces.count {
                let target = Target(monitorId: monitor.id, workspaceId: workspaces[index].id, desktopNumber: index + 1)
                bySpace[spaceId] = target
                if spaceId == display.currentSpaceId { current.append(target) }
            }
        }
        return (bySpace, current)
    }

    // MARK: switching through macOS

    /// Presses ctrl-right or ctrl-left for the user, macOS's own "Move to the next/previous Space",
    /// so the switch is native and smooth. The flags are set outright, so the modifiers of the
    /// hotkey that got us here (still held) do not leak in.
    @discardableResult
    static func sendSpaceKey(next: Bool) -> Bool {
        let key: CGKeyCode = next ? 124 : 123
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        else { return false }
        let flags: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskNumericPad]
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        log.notice("sent ctrl-\(next ? "right" : "left")")
        return true
    }

    /// Whether macOS should handle a switch to this workspace: it is linked to a Desktop that is not
    /// showing now. A workspace already showing on its display is left to OmniWM, which then only
    /// moves focus there.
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

    /// Switches to the workspace's Desktop by pressing macOS's "Switch to Desktop N" shortcut, as
    /// set in System Settings > Keyboard > Keyboard Shortcuts > Mission Control.
    @discardableResult
    static func switchToDesktop(of workspaceId: WorkspaceDescriptor.ID, _ controller: WMController) -> Bool {
        guard let target = linkedDesktops(controller).bySpace.values.first(where: { $0.workspaceId == workspaceId })
        else {
            log.notice("workspace has no Desktop: add Desktops in Mission Control")
            return false
        }
        guard let shortcut = desktopShortcut(target.desktopNumber) else {
            log.notice("Desktop \(target.desktopNumber) has no shortcut: turn on Switch to Desktop \(target.desktopNumber)")
            return false
        }
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: shortcut.key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: shortcut.key, keyDown: false)
        else { return false }
        down.flags = shortcut.flags
        up.flags = shortcut.flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        log.notice("sent Switch to Desktop \(target.desktopNumber)")
        return true
    }

    private struct PendingFocus {
        let token: WindowToken
        let workspaceId: WorkspaceDescriptor.ID
        let origin: ManagedFocusOrigin
        let expires: Date
    }

    private static var pendingFocus: PendingFocus?

    /// Focuses this window once OmniWM has followed macOS to its workspace (within 2 seconds).
    static func focusAfterSwitch(token: WindowToken, workspaceId: WorkspaceDescriptor.ID, origin: ManagedFocusOrigin) {
        pendingFocus = PendingFocus(token: token, workspaceId: workspaceId, origin: origin, expires: Date() + 2)
    }

    /// macOS's shortcut for "Switch to Desktop N" (symbolic hot keys 118 onward), if it is on.
    static func desktopShortcut(_ desktopNumber: Int) -> (key: CGKeyCode, flags: CGEventFlags)? {
        guard (1 ... 16).contains(desktopNumber),
              let all = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
              as? [String: Any],
              let entry = all[String(117 + desktopNumber)] as? [String: Any],
              (entry["enabled"] as? Bool) == true,
              let parameters = (entry["value"] as? [String: Any])?["parameters"] as? [Int],
              parameters.count == 3, parameters[1] != 65535
        else { return nil }
        return (CGKeyCode(parameters[1]), CGEventFlags(rawValue: UInt64(parameters[2])))
    }

    // MARK: windows on other Spaces

    /// Windows last seen on a Desktop that is not showing, which the window server still has on a
    /// Space. Accessibility does not list them, but they are not gone.
    static func windowsOnInactiveSpaces(_ entries: [WindowState], controller: WMController) -> [WindowState] {
        guard isEnabled else { return [] }
        let topology = controller.workspaceManager.spaceTopology
        return entries.filter { entry in
            guard entry.windowId > 0,
                  let spaceId = topology.spaceForWindow(entry.windowId),
                  topology.isKnownSpace(spaceId), !topology.isCurrentSpace(spaceId)
            else { return false }
            return !SkyLight.shared.spacesForWindow(UInt32(entry.windowId)).isEmpty
        }
    }

    /// Logs each window OmniWM stops managing, to find windows dropped while on another Space.
    static func noteWindowRemoved(_ entry: WindowState, manager: WorkspaceManager) {
        guard isEnabled, entry.windowId > 0 else { return }
        let topology = manager.spaceTopology
        let space = topology.spaceForWindow(entry.windowId)
        let onCurrent = space.map(topology.isCurrentSpace) ?? false
        let stillThere = !SkyLight.shared.spacesForWindow(UInt32(entry.windowId)).isEmpty
        let name = NSRunningApplication(processIdentifier: entry.pid)?.localizedName ?? "pid \(entry.pid)"
        log.notice(
            "window \(entry.windowId) (\(name)) removed: last on \(space.map { String($0) } ?? "no Space")"
                + "\(onCurrent ? " (current)" : ""), \(stillThere ? "STILL in the window server" : "gone")"
        )
    }

    // MARK: windows moved between Spaces (Mission Control drag)

    /// Puts each window into the workspace of the Desktop it sits on, without moving it: macOS
    /// already did. `windowSpaces` holds only windows on exactly one Space; a window on every
    /// Space, a full-screen one, or one on a Desktop with no workspace stays where it is.
    static func adoptWindowSpaces(_ controller: WMController, _ windowSpaces: [Int: UInt64]) {
        guard isEnabled, !windowSpaces.isEmpty else { return }
        let manager = controller.workspaceManager
        let navigation = controller.workspaceNavigationHandler
        let desktops = linkedDesktops(controller).bySpace
        var mutations: [StructuralMutation] = []
        var regrouped: Set<WorkspaceDescriptor.ID> = []
        for (windowId, spaceId) in windowSpaces {
            guard let target = desktops[spaceId],
                  let entry = manager.entry(forWindowId: windowId),
                  entry.workspaceId != target.workspaceId
            else { continue }
            let from = manager.descriptor(for: entry.workspaceId)?.name ?? "?"
            // A shown scratchpad window moved by hand stays a scratchpad, on its new Desktop. A
            // hidden one is parked off-screen by OmniWM and is left alone.
            if manager.isScratchpadToken(entry.token) {
                guard manager.hiddenState(for: entry.token) == nil else { continue }
                controller.reassignManagedWindow(entry.token, to: target.workspaceId)
                regrouped.formUnion([entry.workspaceId, target.workspaceId])
                log.notice(
                    "scratchpad window \(windowId) moved to Desktop \(target.desktopNumber): workspace \(from) -> "
                        + (manager.descriptor(for: target.workspaceId)?.name ?? "?")
                )
                continue
            }
            guard case let .changed(mutation) = navigation.moveWindow(
                handle: WindowHandle(id: entry.token),
                toWorkspaceId: target.workspaceId
            ) else {
                log.notice("window \(windowId) on Desktop \(target.desktopNumber): could not adopt it")
                continue
            }
            mutations.append(mutation)
            log.notice(
                "window \(windowId) moved to Desktop \(target.desktopNumber): workspace \(from) -> "
                    + (manager.descriptor(for: target.workspaceId)?.name ?? "?")
            )
        }
        for mutation in mutations {
            navigation.finishWorkspaceMove(mutation, focusPolicy: .retainCurrent)
        }
        if !regrouped.isEmpty {
            controller.layoutRefreshController.requestRelayout(reason: .axWindowChanged, affectedWorkspaceIds: regrouped)
        }
    }

    /// Asks the window server which Space each managed window is on, records it, and adopts moves.
    static func checkWindowSpaces(_ controller: WMController) {
        guard isEnabled else { return }
        let manager = controller.workspaceManager
        var topology = manager.spaceTopology
        var single: [Int: UInt64] = [:]
        for entry in manager.allEntries() where entry.windowId > 0 {
            let spaces = SkyLight.shared.spacesForWindow(UInt32(entry.windowId))
            guard spaces.count == 1, topology.isKnownSpace(spaces[0]) else { continue }
            single[entry.windowId] = spaces[0]
            topology.windowSpace[entry.windowId] = spaces[0]
        }
        if topology != manager.spaceTopology { manager.commitSpaceTopology(topology) }
        adoptWindowSpaces(controller, single)
    }

    private static var pendingCheck: Task<Void, Never>?

    /// Mission Control sends the window server's front-app event (1508) as it opens and closes,
    /// with no event of its own for a drag. Check a moment later, once, after a burst of them.
    static func checkWindowSpacesSoon(_ controller: WMController) {
        guard isEnabled else { return }
        pendingCheck?.cancel()
        pendingCheck = Task { @MainActor [weak controller] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let controller else { return }
            checkWindowSpaces(controller)
        }
    }

    /// Makes each display's active workspace the one linked to its current Desktop. Windows stay
    /// where macOS put them: the outgoing workspace's windows are on a Space that is no longer
    /// current, which layout already leaves alone.
    static func followActiveSpaces(_ controller: WMController) {
        guard isEnabled else { return }
        OtherSpaceWindowLookup.refresh()
        let manager = controller.workspaceManager
        var switched: Set<WorkspaceDescriptor.ID> = []
        for target in currentTargets(controller) {
            let current = manager.activeWorkspace(on: target.monitorId)
            guard current?.id != target.workspaceId else { continue }
            if let current {
                controller.workspaceNavigationHandler.saveNiriViewportState(for: current.id)
                switched.insert(current.id)
            }
            guard manager.setActiveWorkspace(target.workspaceId, on: target.monitorId, updateInteractionMonitor: false)
            else {
                log.notice("Desktop \(target.desktopNumber): could not activate its workspace")
                continue
            }
            switched.insert(target.workspaceId)
            log.notice(
                "Desktop \(target.desktopNumber) on display \(target.monitorId.displayId) -> workspace "
                    + (manager.descriptor(for: target.workspaceId)?.name ?? "?")
            )
        }
        guard !switched.isEmpty else { return }
        controller.syncMonitorsToNiriEngine()
        // No focus handoff: macOS has already focused a window on the new Space.
        controller.layoutRefreshController.commitWorkspaceTransition(affectedWorkspaces: switched)
        if let pending = pendingFocus, switched.contains(pending.workspaceId) {
            pendingFocus = nil
            guard Date() < pending.expires,
                  let monitorId = manager.monitorId(for: pending.workspaceId),
                  manager.activeWorkspace(on: monitorId)?.id == pending.workspaceId
            else { return }
            controller.windowActionHandler.navigateToWindowInternal(
                token: pending.token, workspaceId: pending.workspaceId, focusOrigin: pending.origin
            )
        }
    }
}
