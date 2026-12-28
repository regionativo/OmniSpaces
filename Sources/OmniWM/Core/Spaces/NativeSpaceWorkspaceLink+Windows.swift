// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
import Foundation

// Keeps each window in the workspace of the Desktop it sits on.
extension NativeSpaceWorkspaceLink {
    // MARK: windows on other Spaces

    // Windows last seen on a Desktop that is not showing, which the window server still has on a
    // Space. Accessibility does not list them, but they are not gone.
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

    // Logs each window OmniWM stops managing, to find windows dropped while on another Space.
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

    // Puts each window into the workspace of the Desktop it sits on, without moving it: macOS
    // already did. `windowSpaces` holds only windows on exactly one Space; a window on every
    // Space, a full-screen one, or one on a Desktop with no workspace stays where it is.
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
                toWorkspaceId: target.workspaceId,
                alreadyMovedByMacOS: true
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
            controller.layoutRefreshController.requestRelayout(
                reason: .axWindowChanged,
                affectedWorkspaceIds: regrouped
            )
        }
    }

    // Asks the window server which Space each managed window is on, records it, and adopts moves.
    static func checkWindowSpaces(_ controller: WMController) {
        guard isEnabled else { return }
        linkDesktops(controller)
        if needsFullCheck {
            needsFullCheck = false
            if controller.spaceTracker.refresh() != nil { return }
        }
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

    // Desktops were added, removed or reordered since the last check.
    static var needsFullCheck = false

    private static var pendingCheck: Task<Void, Never>?

    // Mission Control sends the window server's front-app event (1508) as it opens and closes,
    // with no event of its own for a drag. Check a moment later, once, after a burst of them.
    static func checkWindowSpacesSoon(_ controller: WMController) {
        guard isEnabled else { return }
        pendingCheck?.cancel()
        pendingCheck = Task { @MainActor [weak controller] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let controller else { return }
            checkWindowSpaces(controller)
        }
    }
}
