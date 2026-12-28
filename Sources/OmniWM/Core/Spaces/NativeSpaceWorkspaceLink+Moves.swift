// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation

// macOS 27 lets no app move a window to another Desktop. A window can still cross from one display
// to another, between the two Desktops showing there: that is only a new position on screen.
extension NativeSpaceWorkspaceLink {
    // Whether the workspace's Desktop is on screen. A display showing a full-screen app shows none.
    static func isShowing(_ workspaceId: WorkspaceDescriptor.ID, _ manager: WorkspaceManager) -> Bool {
        guard let monitor = manager.monitor(for: workspaceId),
              manager.activeWorkspace(on: monitor.id)?.id == workspaceId
        else { return false }
        return manager.spaceTopology.isDisplayShowingFullscreenSpace(on: monitor) != true
    }

    // Nil when workspaces are not Desktops.
    static func showingWorkspaces(_ manager: WorkspaceManager) -> Set<WorkspaceDescriptor.ID>? {
        guard isEnabled else { return nil }
        return Set(manager.monitors.compactMap { manager.activeWorkspace(on: $0.id)?.id }.filter {
            isShowing($0, manager)
        })
    }

    static func canMove(
        from source: WorkspaceDescriptor.ID, to target: WorkspaceDescriptor.ID, _ manager: WorkspaceManager
    ) -> Bool {
        !isEnabled || source == target || (isShowing(source, manager) && isShowing(target, manager))
    }

    // Whether a move has to be refused; if so, says why on screen.
    static func refusesMove(
        from source: WorkspaceDescriptor.ID, to target: WorkspaceDescriptor.ID, _ controller: WMController
    ) -> Bool {
        let manager = controller.workspaceManager
        guard !canMove(from: source, to: target, manager) else { return false }
        let from = manager.descriptor(for: source)?.name ?? "?"
        let to = manager.descriptor(for: target)?.name ?? "?"
        log.notice("refused a move from Desktop \(from) to Desktop \(to)")
        showNotice(
            "macOS doesn’t let apps move windows from Desktop \(from) to \(to). Drag them in Mission Control.",
            controller
        )
        return true
    }

    static func refusesMove(
        of tokens: [WindowToken], to target: WorkspaceDescriptor.ID, _ controller: WMController
    ) -> Bool {
        guard isEnabled else { return false }
        let manager = controller.workspaceManager
        let blocked = tokens.lazy.compactMap { manager.workspace(for: $0) }
            .first { !canMove(from: $0, to: target, manager) }
        return blocked.map { refusesMove(from: $0, to: target, controller) } ?? false
    }

    // Undo and redo can bring windows back from, or send them to, other workspaces.
    static func refusesMoves(_ moves: [LayoutHistoryWindowMove], _ controller: WMController) -> Bool {
        guard isEnabled else { return false }
        let blocked = moves.first { !canMove(from: $0.source, to: $0.target, controller.workspaceManager) }
        return blocked.map { refusesMove(from: $0.source, to: $0.target, controller) } ?? false
    }

    static func refusesMoves(
        _ transfers: NiriLayoutTransfers, in workspaceId: WorkspaceDescriptor.ID, _ controller: WMController
    ) -> Bool {
        let arriving = transfers.bringIn.map {
            LayoutHistoryWindowMove(token: $0.token, source: $0.from, target: workspaceId)
        }
        let leaving = transfers.sendAway.flatMap { away in
            away.tokens.map { LayoutHistoryWindowMove(token: $0, source: workspaceId, target: away.workspaceId) }
        }
        return refusesMoves(arriving + leaving, controller)
    }

    // Whether an app rule may put a window in this workspace. A new window opens on the Desktop
    // showing now; `current` is the workspace of a window that is already managed.
    static func allowsRule(
        to target: WorkspaceDescriptor.ID, from current: WorkspaceDescriptor.ID?, _ manager: WorkspaceManager
    ) -> Bool {
        guard isEnabled else { return true }
        if let current { return canMove(from: current, to: target, manager) }
        return isShowing(target, manager)
    }
}
