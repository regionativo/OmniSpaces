// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation

/// Links each display's native Desktops to that display's workspaces by position: Desktop N shows
/// the display's Nth workspace. macOS owns switching and hiding; OmniWM only follows the Space.
///
/// Prototype switch, on by default: `defaults write com.barut.OmniWM.dev OmniSpacesNativeSpaces -bool false`.
@MainActor
enum NativeSpaceWorkspaceLink {
    static let log = LogChannel(category: "native-spaces")

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "OmniSpacesNativeSpaces") as? Bool ?? true
    }

    struct Target: Equatable {
        let monitorId: Monitor.ID
        let workspaceId: WorkspaceDescriptor.ID
        let desktopNumber: Int
    }

    /// The workspace linked to the Desktop each display shows now. A display showing a full-screen
    /// app, or a Desktop past its last workspace, has none.
    static func currentTargets(_ controller: WMController) -> [Target] {
        let manager = controller.workspaceManager
        let monitors = manager.monitors
        guard !monitors.isEmpty else { return [] }

        var targets: [Target] = []
        for display in SkyLight.shared.managedSpaces() {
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
            guard let index = desktops.firstIndex(of: display.currentSpaceId) else { continue }
            let workspaces = manager.workspaces(on: monitor.id)
            guard index < workspaces.count else { continue }
            targets.append(Target(monitorId: monitor.id, workspaceId: workspaces[index].id, desktopNumber: index + 1))
        }
        return targets
    }

    /// Makes each display's active workspace the one linked to its current Desktop. Windows stay
    /// where macOS put them: the outgoing workspace's windows are on a Space that is no longer
    /// current, which layout already leaves alone.
    static func followActiveSpaces(_ controller: WMController) {
        guard isEnabled else { return }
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
    }
}
