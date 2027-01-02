// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
import Foundation

// Gives every native Desktop a workspace of its own, named by the Desktop's number. macOS owns
// Desktops, switching and hiding; OmniWM only follows.
//
// Prototype switch, on by default: `defaults write com.regionativo.omnispaces OmniSpacesNativeSpaces -bool false`.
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

    nonisolated(unsafe) static var isEnabledForTests: Bool?

    // For what is read off the main actor, such as Settings page titles.
    nonisolated static var isEnabledAnywhere: Bool {
        isEnabledForTests ?? isOnInSettings
    }

    // The window server's Spaces per display; tests replace it.
    static var managedSpaces: () -> [ManagedDisplaySpaces] = { SkyLight.shared.managedSpaces() }

    struct Target: Equatable {
        let monitorId: Monitor.ID
        let workspaceId: WorkspaceDescriptor.ID
        // macOS's number for the Desktop, counted across all displays.
        let desktopNumber: Int
    }

    // The workspace of the Desktop each display shows now. A display showing a full-screen app has
    // none.
    static func currentTargets(_ controller: WMController) -> [Target] {
        linkedDesktops(controller).current
    }

    // Every Desktop's workspace, by Space id, and the ones shown now. Desktops added, removed or
    // reordered since the last look are taken in first.
    static func linkedDesktops(_ controller: WMController) -> (bySpace: [UInt64: Target], current: [Target]) {
        let displays = managedSpaces()
        linkDesktops(controller, displays)
        let manager = controller.workspaceManager
        let shown = Set(displays.map(\.currentSpaceId))
        var bySpace: [UInt64: Target] = [:]
        var current: [Target] = []
        for desktop in manager.desktopWorkspaces.desktops {
            guard let monitor = desktop.output?.resolveMonitor(in: manager.monitors),
                  let workspaceId = manager.desktopWorkspaces.workspaceBySpace[desktop.spaceId]
            else { continue }
            let target = Target(monitorId: monitor.id, workspaceId: workspaceId, desktopNumber: desktop.number)
            bySpace[desktop.spaceId] = target
            if shown.contains(desktop.spaceId) { current.append(target) }
        }
        return (bySpace, current)
    }

    // Returns whether Desktops were added, removed, reordered or moved to another display.
    @discardableResult
    static func linkDesktops(_ controller: WMController, _ displays: [ManagedDisplaySpaces]? = nil) -> Bool {
        guard isEnabled else { return false }
        let manager = controller.workspaceManager
        let desktops = nativeDesktops(displays ?? managedSpaces(), monitors: manager.monitors)
        let layouts = manager.workspaces.map { ($0.id, manager.activeLayoutKind(for: $0.id)) }
        guard manager.linkDesktops(desktops) else { return false }
        applyDesktopLayouts(controller)
        if layouts.contains(where: { manager.descriptor(for: $0) != nil && manager.activeLayoutKind(for: $0) != $1 }) {
            controller.layoutRefreshController.requestRelayout(reason: .workspaceLayoutToggled)
        }
        controller.syncMonitorsToNiriEngine()
        // Whoever noticed first, look at every window and at the shown Desktops again.
        needsFullCheck = true
        checkWindowSpacesSoon(controller)
        log.notice("Desktops: \(desktops.map { "\($0.number)=\($0.spaceId)" }.joined(separator: " "))")
        return true
    }

    // Desktops in Mission Control order. macOS numbers them in one sequence across displays: with
    // four on the first display, the second display starts at Desktop 5. Full-screen Spaces, with
    // one app or two side by side, are not Desktops and have no number.
    static func nativeDesktops(_ displays: [ManagedDisplaySpaces], monitors: [Monitor]) -> [NativeDesktop] {
        var result: [NativeDesktop] = []
        for display in displays {
            let identifier = SpaceTopology(
                displays: [.init(
                    displayIdentifier: display.displayIdentifier,
                    spaceIds: display.spaceIds,
                    currentSpaceId: display.currentSpaceId
                )]
            ).normalizingDisplayIdentifiers(using: monitors).displays[0].displayIdentifier
            let monitor = monitors.first {
                ($0.displayUUID ?? String($0.displayId)).caseInsensitiveCompare(identifier) == .orderedSame
            }
            for spaceId in display.spaceIds where !display.fullscreenSpaceIds.contains(spaceId) {
                result.append(NativeDesktop(
                    spaceId: spaceId, number: result.count + 1, output: monitor.map(OutputId.init(from:)),
                    // macOS leaves it empty on a display's first Desktop.
                    uuid: display.spaceUUIDs[spaceId].map { $0.isEmpty ? "first-\(identifier)" : $0 }
                ))
            }
        }
        return result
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
