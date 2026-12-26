// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
import Foundation

// Links each display's native Desktops to that display's workspaces by position: Desktop N shows
// the display's Nth workspace. macOS owns switching and hiding; OmniWM only follows the Space.
//
// Prototype switch, on by default: `defaults write com.barut.OmniWM.dev OmniSpacesNativeSpaces -bool false`.
@MainActor
enum NativeSpaceWorkspaceLink {
    static let log = LogChannel(category: "native-spaces")

    static var isEnabled: Bool {
        if let isEnabledForTests { return isEnabledForTests }
        return isOnInSettings
    }

    // Off under XCTest, so upstream tests keep OmniWM's own behaviour and never press real keys.
    nonisolated static var isOnInSettings: Bool {
        NSClassFromString("XCTestCase") == nil
            && UserDefaults.standard.object(forKey: "OmniSpacesNativeSpaces") as? Bool ?? true
    }

    static var isEnabledForTests: Bool?

    // The window server's Spaces per display; tests replace it.
    static var managedSpaces: () -> [ManagedDisplaySpaces] = { SkyLight.shared.managedSpaces() }

    struct Target: Equatable {
        let monitorId: Monitor.ID
        let workspaceId: WorkspaceDescriptor.ID
        // macOS's number for the Desktop, counted across all displays.
        let desktopNumber: Int
    }

    // The workspace linked to the Desktop each display shows now. A display showing a full-screen
    // app, or a Desktop past its last workspace, has none.
    static func currentTargets(_ controller: WMController) -> [Target] {
        linkedDesktops(controller).current
    }

    // Every Desktop's linked workspace, by Space id, and the ones shown now.
    static func linkedDesktops(_ controller: WMController) -> (bySpace: [UInt64: Target], current: [Target]) {
        let manager = controller.workspaceManager
        let monitors = manager.monitors
        guard !monitors.isEmpty else { return ([:], []) }

        var bySpace: [UInt64: Target] = [:]
        var current: [Target] = []
        // macOS numbers Desktops in one sequence across displays: with four on the first display,
        // the second display starts at Desktop 5.
        var desktopsBefore = 0
        for display in managedSpaces() {
            // Mission Control order; full-screen apps are not Desktops.
            let desktops = display.spaceIds.filter { !display.fullscreenSpaceIds.contains($0) }
            let firstNumber = desktopsBefore + 1
            desktopsBefore += desktops.count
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

            let workspaces = manager.workspaces(on: monitor.id)
            for (index, spaceId) in desktops.enumerated() where index < workspaces.count {
                let target = Target(
                    monitorId: monitor.id, workspaceId: workspaces[index].id, desktopNumber: firstNumber + index
                )
                bySpace[spaceId] = target
                if spaceId == display.currentSpaceId { current.append(target) }
            }
        }
        return (bySpace, current)
    }

    // Makes each display's active workspace the one linked to its current Desktop. Windows stay
    // where macOS put them: the outgoing workspace's windows are on a Space that is no longer
    // current, which layout already leaves alone.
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
        focusPendingWindow(controller, switched: switched)
    }
}
