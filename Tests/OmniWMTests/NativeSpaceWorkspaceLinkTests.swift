// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation
@testable import OmniWM
import XCTest

@MainActor
final class NativeSpaceWorkspaceLinkTests: XCTestCase {
    private let desktop1: UInt64 = 95_101
    private let desktop2: UInt64 = 95_102
    private let fullscreen: UInt64 = 95_103

    func testWindowDraggedToAnotherDesktopJoinsThatDesktopsWorkspace() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let stays = addTiledWindow(controller, pid: 95_001, windowId: 95_201, to: ws1)
        let dragged = addTiledWindow(controller, pid: 95_002, windowId: 95_202, to: ws1)

        NativeSpaceWorkspaceLink.adoptWindowSpaces(
            controller,
            [stays.windowId: desktop1, dragged.windowId: desktop2]
        )

        XCTAssertEqual(manager.workspace(for: stays), ws1)
        XCTAssertEqual(manager.workspace(for: dragged), ws2)
        XCTAssertNotNil(controller.niriEngine?.findNode(for: dragged, in: ws2))
        XCTAssertNil(controller.niriEngine?.findNode(for: dragged, in: ws1))
    }

    func testWindowOnFullscreenOrUnknownSpaceIsLeftAlone() throws {
        let (controller, ws1, _) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let onFullscreen = addTiledWindow(controller, pid: 95_003, windowId: 95_203, to: ws1)
        let onUnknown = addTiledWindow(controller, pid: 95_004, windowId: 95_204, to: ws1)

        NativeSpaceWorkspaceLink.adoptWindowSpaces(
            controller,
            [onFullscreen.windowId: fullscreen, onUnknown.windowId: 99_999]
        )

        XCTAssertEqual(manager.workspace(for: onFullscreen), ws1)
        XCTAssertEqual(manager.workspace(for: onUnknown), ws1)
    }

    func testShownScratchpadWindowMovedByHandStaysAScratchpadOnItsNewDesktop() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let shown = addTiledWindow(controller, pid: 95_005, windowId: 95_205, to: ws1)
        let hidden = addTiledWindow(controller, pid: 95_006, windowId: 95_206, to: ws1)
        XCTAssertTrue(manager.setScratchpadMembership(shown, to: 1))
        XCTAssertTrue(manager.setScratchpadMembership(hidden, to: 1))
        manager.setHiddenState(
            HiddenState(proportionalPosition: .zero, referenceMonitorId: nil, reason: .scratchpad),
            for: hidden
        )

        NativeSpaceWorkspaceLink.adoptWindowSpaces(
            controller,
            [shown.windowId: desktop2, hidden.windowId: desktop2]
        )

        XCTAssertEqual(manager.workspace(for: shown), ws2)
        XCTAssertEqual(manager.scratchpadIndex(for: shown), 1)
        XCTAssertEqual(manager.workspace(for: hidden), ws1)
    }

    func testShownScratchpadStaysOnItsDesktopWhenTheWorkspaceChanges() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let shown = addTiledWindow(controller, pid: 95_007, windowId: 95_207, to: ws1)
        XCTAssertTrue(manager.setScratchpadMembership(shown, to: 1))
        _ = manager.setRevealedScratchpad(1)

        controller.scratchpadStacking.rehomeRevealedScratchpad(activeWorkspaceIds: [ws2])

        XCTAssertEqual(manager.workspace(for: shown), ws1)
    }

    func testDesktopsMapToWorkspacesByPositionSkippingFullscreenSpaces() throws {
        let (controller, ws1, ws2) = try makeController()
        let desktops = NativeSpaceWorkspaceLink.linkedDesktops(controller)

        XCTAssertEqual(desktops.bySpace[desktop1]?.workspaceId, ws1)
        XCTAssertEqual(desktops.bySpace[desktop2]?.workspaceId, ws2)
        XCTAssertEqual(desktops.bySpace[desktop2]?.desktopNumber, 2)
        XCTAssertNil(desktops.bySpace[fullscreen])
        XCTAssertEqual(desktops.current.map(\.workspaceId), [ws1])
    }

    // MARK: fixture

    private func makeController() throws -> (WMController, WorkspaceDescriptor.ID, WorkspaceDescriptor.ID) {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let monitor = Monitor(
            id: .init(displayId: 95_000),
            displayId: 95_000,
            frame: frame,
            visibleFrame: frame,
            hasNotch: false,
            name: "Test"
        )
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "OmniWMNativeSpaceWorkspaceLinkTests-\(UUID().uuidString)",
            isDirectory: true
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let settings = SettingsStore(
            persistence: SettingsFilePersistence(
                directory: root.appendingPathComponent("config", isDirectory: true),
                startWatching: false,
                deferSaves: false
            ),
            runtimeState: RuntimeStateStore(
                directory: root.appendingPathComponent("state", isDirectory: true),
                deferSaves: false
            ),
            autosaveEnabled: false
        )
        settings.workspaces.configurations = ["1", "2"].map {
            WorkspaceConfiguration(
                name: $0,
                monitorAssignment: .specificDisplay(OutputId(from: monitor)),
                layoutType: .niri
            )
        }
        let controller = WMController(
            settings: settings,
            windowFocusOperations: WindowFocusOperations(
                activateApp: { _ in },
                focusSpecificWindow: { _, _, _ in },
                raiseWindow: { _ in }
            )
        )
        let manager = controller.workspaceManager
        manager.applyMonitorConfigurationChange([monitor])
        manager.applySettings()
        controller.niriLayoutHandler.enableNiriLayout()
        let ws1 = try XCTUnwrap(manager.workspaceId(named: "1"))
        let ws2 = try XCTUnwrap(manager.workspaceId(named: "2"))
        XCTAssertTrue(manager.setActiveWorkspace(ws1, on: monitor.id, updateInteractionMonitor: false))
        controller.layoutRefreshController.resetState()

        // Mission Control order: Desktop 1, a full-screen app, Desktop 2.
        let display = ManagedDisplaySpaces(
            displayIdentifier: monitor.displayUUID ?? String(monitor.displayId),
            spaceIds: [desktop1, fullscreen, desktop2],
            currentSpaceId: desktop1,
            fullscreenSpaceIds: [fullscreen]
        )
        let original = NativeSpaceWorkspaceLink.managedSpaces
        NativeSpaceWorkspaceLink.managedSpaces = { [display] }
        NativeSpaceWorkspaceLink.isEnabledForTests = true
        addTeardownBlock { @MainActor in
            NativeSpaceWorkspaceLink.managedSpaces = original
            NativeSpaceWorkspaceLink.isEnabledForTests = false
        }
        return (controller, ws1, ws2)
    }

    private func addTiledWindow(
        _ controller: WMController,
        pid: pid_t,
        windowId: Int,
        to workspace: WorkspaceDescriptor.ID
    ) -> WindowToken {
        let token = controller.workspaceManager.addWindow(
            AXWindowRef(element: AXUIElementCreateApplication(pid), windowId: windowId),
            pid: pid,
            windowId: windowId,
            to: workspace
        )
        _ = controller.niriEngine?.addWindow(token: token, to: workspace, afterSelection: nil)
        return token
    }
}
