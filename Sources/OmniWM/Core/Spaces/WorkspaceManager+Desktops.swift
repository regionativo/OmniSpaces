// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// OmniSpaces: each native Space is a workspace.

import Foundation

// A Desktop as macOS lists it now.
struct NativeDesktop: Equatable {
    let spaceId: UInt64
    // macOS's number for the Desktop, counted across all displays. It is also its workspace's name.
    let number: Int
    // Nil while OmniWM does not know the display.
    let output: OutputId?
    // Stays the same across restarts, unlike the id.
    var uuid: String?
}

// What the workspace manager knows about Desktops. While `desktops` is empty, workspaces come from
// the settings, as in OmniWM.
struct DesktopWorkspaces {
    fileprivate(set) var desktops: [NativeDesktop] = []
    // Kept for a Space that is gone while its workspace still has windows: a display that drops out
    // for a moment gets the same workspaces back.
    fileprivate(set) var workspaceBySpace: [UInt64: WorkspaceDescriptor.ID] = [:]

    var isLinked: Bool {
        !desktops.isEmpty
    }

    var workspaceNames: [String] {
        desktops.map { String($0.number) }
    }

    var monitorDescriptions: [String: MonitorDescription] {
        desktops.reduce(into: [:]) { result, desktop in
            result[String(desktop.number)] = desktop.output.map(MonitorDescription.output)
        }
    }
}

extension WorkspaceManager {
    // Gives every Desktop its own workspace, named by the Desktop's number. A workspace belongs to
    // its Space for good, so reordering Desktops only renames workspaces: windows and layouts stay.
    // Returns whether anything changed.
    @discardableResult
    func linkDesktops(_ listed: [NativeDesktop]) -> Bool {
        let isFirst = !desktopWorkspaces.isLinked
        let known = desktopWorkspaces.workspaceBySpace.filter { descriptor(for: $0.value) != nil }
        let desktops = listed.filter { $0.output != nil || known[$0.spaceId] != nil }
        guard !desktops.isEmpty else { return false }
        guard desktops != desktopWorkspaces.desktops || desktops.contains(where: { known[$0.spaceId] == nil })
        else { return false }

        var linked = known
        if isFirst { linked.merge(configuredWorkspaces(for: desktops)) { current, _ in current } }

        let last = listed.map(\.number).max() ?? 0
        var names: [WorkspaceDescriptor.ID: String] = [:]
        for desktop in desktops {
            if let id = linked[desktop.spaceId] { names[id] = String(desktop.number) }
        }
        // Workspaces with no Desktop get out of the way. Their windows are about to follow macOS to
        // another Desktop, and an empty one goes at once.
        let leftOver = sortedWorkspaces().map(\.id).filter { names[$0] == nil }
        for (index, id) in leftOver.enumerated() {
            names[id] = String(last + 1 + index)
        }
        renameWorkspaces(names)
        for desktop in desktops where linked[desktop.spaceId] == nil {
            linked[desktop.spaceId] = createWorkspace(named: String(desktop.number), requiresConfiguration: false)
        }

        desktopWorkspaces.desktops = desktops
        desktopWorkspaces.workspaceBySpace = linked
        for desktop in desktops {
            guard let id = linked[desktop.spaceId], let monitor = desktop.output?.resolveMonitor(in: monitors)
            else { continue }
            updateWorkspace(id) { workspace in
                workspace.assignedMonitorPoint = monitor.workspaceAnchorPoint
                workspace.runtimeMonitorOverride = nil
            }
        }
        invalidateSettingsProjectionCaches()
        invalidateWorkspaceProjectionCaches()
        removeWorkspaces(leftOver.filter { windowQueries.windows(in: $0).isEmpty })
        reconcileConfiguredVisibleWorkspaces()
        settings.reconcileDynamicHotkeys()
        return true
    }

    // At launch the Nth Desktop of a display takes over the display's Nth workspace from the
    // settings, with the windows already in it.
    private func configuredWorkspaces(for desktops: [NativeDesktop]) -> [UInt64: WorkspaceDescriptor.ID] {
        var taken: [Monitor.ID: Int] = [:]
        var result: [UInt64: WorkspaceDescriptor.ID] = [:]
        for desktop in desktops {
            guard let monitor = desktop.output?.resolveMonitor(in: monitors) else { continue }
            let index = taken[monitor.id, default: 0]
            taken[monitor.id] = index + 1
            let workspaces = workspaces(on: monitor.id)
            if index < workspaces.count { result[desktop.spaceId] = workspaces[index].id }
        }
        return result
    }

    private func renameWorkspaces(_ names: [WorkspaceDescriptor.ID: String]) {
        let renamed = workspaceCatalog.renameWorkspaces(names)
        guard !renamed.isEmpty else { return }
        invalidateWorkspaceProjectionCaches()
        for id in renamed {
            noteInvalidation(workspaceId: id, domains: [.workspace, .layout])
        }
        schedulePersistedWindowRestoreCatalogSave()
    }
}
