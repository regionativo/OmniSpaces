// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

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

    func testDesktopNumbersCountOnAcrossDisplays() throws {
        let (controller, ws1, ws2) = try makeController()
        let own = NativeSpaceWorkspaceLink.managedSpaces()
        // A display ahead of this one, with two Desktops and a full-screen app, takes numbers 1 and 2.
        let other = ManagedDisplaySpaces(
            displayIdentifier: "another-display",
            spaceIds: [95_301, 95_302, 95_303],
            currentSpaceId: 95_301,
            fullscreenSpaceIds: [95_302]
        )
        NativeSpaceWorkspaceLink.managedSpaces = { [other] + own }

        let desktops = NativeSpaceWorkspaceLink.linkedDesktops(controller).bySpace

        XCTAssertEqual(desktops[desktop1]?.desktopNumber, 3)
        XCTAssertEqual(desktops[desktop1]?.workspaceId, ws1)
        XCTAssertEqual(desktops[desktop2]?.desktopNumber, 4)
        XCTAssertEqual(desktops[desktop2]?.workspaceId, ws2)
    }

    func testSwitchingPressesTheShortcutOfTheWorkspacesDesktop() throws {
        let (controller, ws1, ws2) = try makeController()
        let keys = recordKeys(shortcuts: [1: 18, 2: 19])

        XCTAssertFalse(NativeSpaceWorkspaceLink.handlesSwitch(to: ws1, controller))
        XCTAssertTrue(NativeSpaceWorkspaceLink.handlesSwitch(to: ws2, controller))
        XCTAssertTrue(controller.windowActionHandler.focusWorkspaceFromBar(id: ws2))

        XCTAssertEqual(keys.pressed, [.init(key: 19, flags: .maskControl)])
        XCTAssertEqual(keys.notices, [])
        // OmniWM waits for macOS: the workspace changes when the Space does.
        XCTAssertNotEqual(controller.activeWorkspace()?.id, ws2)
    }

    func testAMissingShortcutIsExplainedOnScreen() throws {
        let (controller, _, ws2) = try makeController()
        let keys = recordKeys(shortcuts: [1: 18])

        XCTAssertFalse(NativeSpaceWorkspaceLink.switchToDesktop(of: ws2, controller))

        XCTAssertEqual(keys.pressed, [])
        XCTAssertEqual(keys.notices.count, 1)
        XCTAssertTrue(keys.notices[0].contains("Switch to Desktop 2"))
    }

    func testAWorkspaceWithoutADesktopIsExplainedOnScreen() throws {
        let (controller, _, ws2) = try makeController()
        let keys = recordKeys(shortcuts: [1: 18, 2: 19])
        NativeSpaceWorkspaceLink.managedSpaces = { [] }

        XCTAssertFalse(NativeSpaceWorkspaceLink.switchToDesktop(of: ws2, controller))

        XCTAssertEqual(keys.pressed, [])
        XCTAssertEqual(keys.notices, ["Workspace 2 has no Desktop. Add one in Mission Control."])
    }

    func testNextAndPreviousPressControlArrows() {
        let keys = recordKeys(shortcuts: [:])

        NativeSpaceWorkspaceLink.sendSpaceKey(next: true)
        NativeSpaceWorkspaceLink.sendSpaceKey(next: false)

        XCTAssertEqual(keys.pressed.map(\.key), [124, 123])
        XCTAssertTrue(keys.pressed.allSatisfy { $0.flags.contains(.maskControl) && !$0.flags.contains(.maskAlternate) })
    }

    func testMissionControlIsSeenOpeningAndClosing() async throws {
        let (controller, _, _) = try makeController()
        let original = MissionControlWatch.dockOverlayIsOnScreen
        defer { MissionControlWatch.dockOverlayIsOnScreen = original }

        MissionControlWatch.dockOverlayIsOnScreen = { true }
        MissionControlWatch.windowServerSignalled(controller)
        try await waitUntil { MissionControlWatch.isOpen }

        // No second event: the watch notices by itself that the overlay is gone.
        MissionControlWatch.dockOverlayIsOnScreen = { false }
        try await waitUntil { !MissionControlWatch.isOpen }
    }

    // MARK: Desktops added, reordered and removed

    func testADesktopAddedInBetweenGetsItsOwnWorkspaceAndShiftsTheRest() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let window = addTiledWindow(controller, pid: 95_010, windowId: 95_210, to: ws2)
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        show([desktop1, 95_110, desktop2], on: 0)
        XCTAssertTrue(NativeSpaceWorkspaceLink.linkDesktops(controller))

        let added = try XCTUnwrap(NativeSpaceWorkspaceLink.linkedDesktops(controller).bySpace[95_110])
        XCTAssertEqual(manager.workspaces.map(\.id), [ws1, added.workspaceId, ws2])
        XCTAssertEqual(manager.workspaces.map(\.name), ["1", "2", "3"])
        XCTAssertEqual(manager.workspace(for: window), ws2)
        XCTAssertFalse(NativeSpaceWorkspaceLink.linkDesktops(controller))
    }

    func testReorderingDesktopsOnlyTradesNumbers() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let first = addTiledWindow(controller, pid: 95_011, windowId: 95_211, to: ws1)
        let second = addTiledWindow(controller, pid: 95_012, windowId: 95_212, to: ws2)
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        show([desktop2, desktop1], on: 0, current: desktop1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        NativeSpaceWorkspaceLink.adoptWindowSpaces(controller, [first.windowId: desktop1, second.windowId: desktop2])
        NativeSpaceWorkspaceLink.followActiveSpaces(controller)

        XCTAssertEqual(manager.workspaceId(named: "1"), ws2)
        XCTAssertEqual(manager.workspaceId(named: "2"), ws1)
        XCTAssertEqual(manager.workspace(for: first), ws1)
        XCTAssertEqual(manager.workspace(for: second), ws2)
        XCTAssertNotNil(controller.niriEngine?.findNode(for: first, in: ws1))
        // The Desktop on screen is the same one, so its workspace is still the active one.
        XCTAssertEqual(manager.activeWorkspace(on: monitors[0].id)?.id, ws1)
    }

    func testARemovedDesktopsWindowsJoinWhereMacOSPutThemAndItsWorkspaceGoes() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let window = addTiledWindow(controller, pid: 95_013, windowId: 95_213, to: ws1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        show([desktop2], on: 0)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        XCTAssertEqual(manager.workspaceId(named: "1"), ws2)
        XCTAssertEqual(manager.workspace(for: window), ws1)

        NativeSpaceWorkspaceLink.followActiveSpaces(controller)
        NativeSpaceWorkspaceLink.adoptWindowSpaces(controller, [window.windowId: desktop2])
        manager.garbageCollectUnusedWorkspaces(focusedWorkspaceId: nil)

        XCTAssertEqual(manager.workspace(for: window), ws2)
        XCTAssertEqual(manager.workspaces.map(\.id), [ws2])
        XCTAssertEqual(manager.activeWorkspace(on: monitors[0].id)?.id, ws2)
    }

    func testARemovedEmptyDesktopsWorkspaceGoesAtOnce() throws {
        let (controller, ws1, _) = try makeController()
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        show([desktop1], on: 0)
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        XCTAssertEqual(controller.workspaceManager.workspaces.map(\.id), [ws1])
    }

    func testAFullScreenSpaceChangesNoNumbers() throws {
        let (controller, _, _) = try makeController()
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        let before = controller.workspaceManager.workspaces

        // Two full-screen Spaces, one of them holding two apps: a Space is a Space.
        show([desktop1, fullscreen, 95_120, desktop2], on: 0, fullscreen: [fullscreen, 95_120])

        XCTAssertFalse(NativeSpaceWorkspaceLink.linkDesktops(controller))
        XCTAssertEqual(controller.workspaceManager.workspaces, before)
    }

    func testNumbersPastNineStayInDesktopOrder() throws {
        let (controller, _, _) = try makeController()
        let spaces = (0 ..< 12).map { UInt64(95_400 + $0) }

        show(spaces, on: 0)
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        XCTAssertEqual(controller.workspaceManager.workspaces.map(\.name), (1 ... 12).map(String.init))
        let desktops = NativeSpaceWorkspaceLink.linkedDesktops(controller).bySpace
        XCTAssertEqual(spaces.map { desktops[$0]?.desktopNumber }, Array(1 ... 12))
    }

    func testADesktopDraggedToAnotherDisplayTakesItsWorkspaceAlong() throws {
        let (controller, ws1, ws2) = try makeController(secondDisplay: true)
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        let window = addTiledWindow(controller, pid: 95_014, windowId: 95_214, to: ws2)
        show([95_501], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        let other = try XCTUnwrap(manager.workspaceId(named: "3"))
        XCTAssertEqual(manager.monitorId(for: other), monitors[1].id)

        show([desktop1], on: 0)
        show([desktop2, 95_501], on: 1, current: desktop2)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        NativeSpaceWorkspaceLink.followActiveSpaces(controller)

        XCTAssertEqual(manager.workspaces.map(\.id), [ws1, ws2, other])
        XCTAssertEqual(manager.monitorId(for: ws2), monitors[1].id)
        XCTAssertEqual(manager.workspace(for: window), ws2)
        XCTAssertEqual(manager.activeWorkspace(on: monitors[0].id)?.id, ws1)
        XCTAssertEqual(manager.activeWorkspace(on: monitors[1].id)?.id, ws2)
    }

    func testAWindowMovedToAnotherDisplayTakesThatDisplaysColumnWidth() throws {
        let (controller, ws1, _) = try makeController(secondDisplay: true)
        defer { controller.layoutRefreshController.resetState() }
        let engine = try XCTUnwrap(controller.niriEngine)
        controller.settings.niri.monitorOverrides = zip(monitors, [3, 1]).map { monitor, count in
            MonitorNiriSettings(
                monitorName: monitor.name, monitorDisplayId: monitor.displayId, visibleContainerCount: count,
                fitToVisibleContainerCount: true, defaultContainerPrimarySpan: .auto
            )
        }
        show([95_501], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        controller.syncMonitorsToNiriEngine()
        let other = try XCTUnwrap(controller.workspaceManager.workspaceId(named: "3"))
        let automatic = addTiledWindow(controller, pid: 95_016, windowId: 95_216, to: other)
        let resized = addTiledWindow(controller, pid: 95_017, windowId: 95_217, to: other)
        func column(_ token: WindowToken, in workspace: WorkspaceDescriptor.ID) throws -> NiriContainer {
            let node = try XCTUnwrap(engine.findNode(for: token, in: workspace))
            return try XCTUnwrap(engine.findColumn(containing: node, in: workspace))
        }
        XCTAssertEqual(try column(automatic, in: other).width, .proportion(1))
        try column(resized, in: other).width = .proportion(0.7)
        try column(resized, in: other).hasManualSingleWindowWidthOverride = true

        // One at a time: OmniWM forgets a hand-set width once its window is alone in a workspace.
        NativeSpaceWorkspaceLink.adoptWindowSpaces(controller, [resized.windowId: desktop1])
        NativeSpaceWorkspaceLink.adoptWindowSpaces(controller, [automatic.windowId: desktop1])

        XCTAssertEqual(try column(automatic, in: ws1).width, .proportion(1.0 / 3))
        // A width set by hand is kept, as when a whole workspace changes display.
        XCTAssertEqual(try column(resized, in: ws1).width, .proportion(0.7))
    }

    func testADisplayThatDropsOutForAMomentGetsItsWorkspacesBack() throws {
        let (controller, _, _) = try makeController(secondDisplay: true)
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        show([95_501], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        let other = try XCTUnwrap(manager.workspaceId(named: "3"))
        let window = addTiledWindow(controller, pid: 95_015, windowId: 95_215, to: other)

        show([], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        XCTAssertEqual(manager.workspace(for: window), other)

        show([95_501], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        XCTAssertEqual(manager.workspaceId(named: "3"), other)
        XCTAssertEqual(manager.monitorId(for: other), monitors[1].id)
        XCTAssertEqual(manager.workspace(for: window), other)
    }

    func testAWorkspaceStaysOnItsDesktopsDisplayEvenWhenForced() throws {
        let (controller, _, ws2) = try makeController(secondDisplay: true)
        let manager = controller.workspaceManager
        show([95_501], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        _ = manager.moveWorkspaceToMonitor(ws2, to: monitors[1].id, force: true)

        XCTAssertEqual(manager.monitorId(for: ws2), monitors[0].id)
    }

    func testSettingsNeitherNameNorAddWorkspacesOnceDesktopsAreKnown() throws {
        let (controller, _, _) = try makeController()
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        controller.settings.workspaces.configurations = ["1", "2", "7"].map {
            WorkspaceConfiguration(name: $0, displayName: "Name \($0)", monitorAssignment: .main, layoutType: .niri)
        }
        controller.workspaceManager.applySettings()

        XCTAssertEqual(controller.workspaceManager.workspaces.map(\.name), ["1", "2"])
        XCTAssertEqual(controller.settings.workspaces.displayName(for: "1"), "1")
        XCTAssertNil(controller.workspaceNavigationHandler.createOverviewWorkspace(on: monitors[0].id))
    }

    // MARK: every switch goes through macOS

    func testBackAndForthPressesTheShortcutOfTheDesktopShownBefore() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let keys = recordKeys(shortcuts: [1: 18, 2: 19])
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        XCTAssertEqual(perform(.backAndForth, controller), .noChange)

        show([desktop1, desktop2], on: 0, current: desktop2)
        NativeSpaceWorkspaceLink.followActiveSpaces(controller)
        XCTAssertEqual(controller.activeWorkspace()?.id, ws2)

        XCTAssertEqual(perform(.backAndForth, controller), .executed)
        XCTAssertEqual(perform(.backAndForth, source: .shell(monitors[0].id), controller), .executed)
        XCTAssertEqual(keys.pressed.map(\.key), [18, 18])
        XCTAssertEqual(controller.activeWorkspace()?.id, ws2)

        show([desktop1, desktop2], on: 0, current: desktop1)
        NativeSpaceWorkspaceLink.followActiveSpaces(controller)
        XCTAssertEqual(controller.activeWorkspace()?.id, ws1)
        XCTAssertEqual(perform(.backAndForth, controller), .executed)
        XCTAssertEqual(keys.pressed.last?.key, 19)
    }

    func testSlotsAnywhereAndABarsNextPressTheDesktopsShortcut() throws {
        let (controller, ws1, _) = try makeController()
        let keys = recordKeys(shortcuts: [1: 18, 2: 19])
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        XCTAssertEqual(perform(.switchSlot(2), controller), .executed)
        XCTAssertEqual(perform(.switchAnywhere(1), controller), .executed)
        XCTAssertEqual(perform(.next, source: .shell(monitors[0].id), controller), .executed)

        XCTAssertEqual(keys.pressed.map(\.key), [19, 19, 19])
        XCTAssertEqual(controller.activeWorkspace()?.id, ws1)
    }

    func testWrapAroundJumpsToTheOtherEndOnlyFromAnEnd() throws {
        let (controller, _, _) = try makeController()
        let keys = recordKeys(shortcuts: [1: 18, 2: 19, 3: 20])
        let monitor = monitors[0]
        let original = NativeSpaceWorkspaceLink.spaceKeyMonitor
        NativeSpaceWorkspaceLink.spaceKeyMonitor = { _ in monitor }
        defer { NativeSpaceWorkspaceLink.spaceKeyMonitor = original }
        controller.settings.workspaces.switchWrapAround = true

        show([desktop1, desktop2, 95_110], on: 0, current: desktop1)
        perform(.previous, controller)
        perform(.next, controller)
        show([desktop1, desktop2, 95_110], on: 0, current: 95_110)
        perform(.next, controller)
        // A full-screen app after the last Desktop is still ahead.
        show([desktop1, desktop2, 95_110, fullscreen], on: 0, current: 95_110, fullscreen: [fullscreen])
        perform(.next, controller)
        controller.settings.workspaces.switchWrapAround = false
        show([desktop1, desktop2], on: 0, current: desktop1)
        perform(.previous, controller)

        XCTAssertEqual(keys.pressed.map(\.key), [20, 124, 18, 124, 123])
    }

    func testOverviewAndWorkspaceSwipeAreInactiveAndTheirSettingsKept() throws {
        let (controller, _, _) = try makeController()
        controller.settings.overview.enabled = true
        controller.settings.gestures.workspaceSwipeEnabled = true

        XCTAssertFalse(controller.settings.overview.isActive)
        XCTAssertFalse(controller.settings.gestures.isWorkspaceSwipeActive)
        XCTAssertEqual(controller.commandHandler.perform(.overview, controller: controller), .ignoredDisabled)
        controller.toggleOverview()
        XCTAssertFalse(controller.isOverviewOpen())
        XCTAssertTrue(controller.settings.overview.enabled)

        NativeSpaceWorkspaceLink.isEnabledForTests = false
        XCTAssertTrue(controller.settings.overview.isActive)
        XCTAssertTrue(controller.settings.gestures.isWorkspaceSwipeActive)
    }

    // MARK: settings

    func testTheDesktopsPageListsNumberDisplayLayoutAndShortcut() throws {
        let (controller, _, _) = try makeController(secondDisplay: true)
        defer { controller.layoutRefreshController.resetState() }
        useOwnLayoutDefaults()
        _ = recordKeys(shortcuts: [1: 18])
        XCTAssertTrue(DesktopsSettingsSection.rows(controller).isEmpty)

        show([95_111], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        XCTAssertEqual(controller.commandHandler.setWorkspaceLayout(.dwindle, forWorkspaceNamed: "3"), .executed)

        let rows = DesktopsSettingsSection.rows(controller)
        XCTAssertEqual(rows.map(\.desktop.number), [1, 2, 3])
        XCTAssertEqual(rows.map(\.display), ["Test", "Test", "Second"])
        XCTAssertEqual(rows.map(\.layout), [.defaultLayout, .defaultLayout, .dwindle])
        XCTAssertEqual(rows.map(\.shortcut), [.on, .off, .off])
        XCTAssertEqual(DesktopSettings.workspaceNames(controller), ["1", "2", "3"])

        NativeSpaceWorkspaceLink.isEnabledForTests = false
        XCTAssertNil(DesktopSettings.workspaceNames(controller))
    }

    func testDesktopsPastSixteenHaveNoShortcutToTurnOn() throws {
        let (controller, _, _) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        _ = recordKeys(shortcuts: [:])
        show((0 ..< 17).map { 95_120 + $0 }, on: 0)
        NativeSpaceWorkspaceLink.linkDesktops(controller)

        XCTAssertEqual(DesktopsSettingsSection.rows(controller).map(\.shortcut).suffix(2), [.off, .unavailable])
    }

    func testThePaletteLeavesOutCommandsMacOSHasTakenOver() throws {
        let (controller, _, _) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let hidden: Set = [
            "toggleOverview", "renameWorkspace", "toggleHiddenBarPanel",
            "moveWorkspaceToMonitor.left", "moveWorkspaceToMonitor.right",
            "moveWorkspaceToMonitor.up", "moveWorkspaceToMonitor.down"
        ]
        func ids() -> Set<String> {
            Set(CommandPaletteSearch.buildCommandItems(from: controller).map(\.spec.id))
        }

        let spaces = ids()
        NativeSpaceWorkspaceLink.isEnabledForTests = false
        let upstream = ids()

        XCTAssertTrue(hidden.isSubset(of: upstream))
        XCTAssertEqual(upstream.subtracting(spaces).filter { !$0.hasPrefix("swapWorkspaceWithMonitor") }, hidden)
    }

    // MARK: moving windows

    func testAMoveToAHiddenDesktopIsRefusedWithANotice() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let keys = recordKeys(shortcuts: [:])
        let manager = controller.workspaceManager
        let navigation = controller.workspaceNavigationHandler
        let window = addTiledWindow(controller, pid: 95_020, windowId: 95_220, to: ws1)
        let hidden = addTiledWindow(controller, pid: 95_021, windowId: 95_221, to: ws2)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        let handle = try XCTUnwrap(manager.handle(for: window))

        XCTAssertFalse(navigation.commitWindowMove(handle: handle, toWorkspaceId: ws2).didMutate)
        XCTAssertFalse(navigation.moveColumn(containing: handle, toWorkspaceId: ws2).didMutate)
        XCTAssertFalse(navigation.moveWindowsFromBar([window], toWorkspaceId: ws2))
        XCTAssertFalse(controller.windowActionHandler.summonWindowRight(
            handle: try XCTUnwrap(manager.handle(for: hidden)), anchorToken: window, anchorWorkspaceId: ws1
        ))

        XCTAssertEqual(keys.notices.count, 4)
        XCTAssertTrue(keys.notices.allSatisfy { $0.contains("Mission Control") })
        XCTAssertEqual(manager.workspace(for: window), ws1)
        XCTAssertEqual(manager.workspace(for: hidden), ws2)
        XCTAssertNotNil(controller.niriEngine?.findNode(for: window, in: ws1))
    }

    func testAWindowMovesBetweenTheTwoDesktopsShowing() throws {
        let (controller, ws1, ws2) = try makeController(secondDisplay: true)
        defer { controller.layoutRefreshController.resetState() }
        let keys = recordKeys(shortcuts: [:])
        let manager = controller.workspaceManager
        show([95_501, 95_502], on: 1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        NativeSpaceWorkspaceLink.followActiveSpaces(controller)
        let shown = try XCTUnwrap(manager.workspaceId(named: "3"))
        let hidden = try XCTUnwrap(manager.workspaceId(named: "4"))
        let window = addTiledWindow(controller, pid: 95_022, windowId: 95_222, to: ws1)
        let handle = try XCTUnwrap(manager.handle(for: window))
        let navigation = controller.workspaceNavigationHandler

        XCTAssertFalse(navigation.commitWindowMove(handle: handle, toWorkspaceId: hidden).didMutate)
        XCTAssertEqual(keys.notices.count, 1)
        XCTAssertTrue(navigation.commitWindowMove(handle: handle, toWorkspaceId: shown).didMutate)
        XCTAssertEqual(manager.workspace(for: window), shown)
        XCTAssertEqual(keys.notices.count, 1)

        XCTAssertEqual(navigation.swapCurrentWorkspaceWithMonitor(direction: .right), .workspaceStateConflict)
        XCTAssertEqual(manager.monitorId(for: ws2), monitors[0].id)
    }

    func testBarMenusOfferOnlyMovesBetweenShowingDesktops() throws {
        let (controller, ws1, ws2) = try makeController(secondDisplay: true)
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        show([95_111], on: 1)
        let window = addTiledWindow(controller, pid: 95_026, windowId: 95_226, to: ws1)
        let hidden = addTiledWindow(controller, pid: 95_027, windowId: 95_227, to: ws2)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        let other = try XCTUnwrap(manager.workspaceId(named: "3"))
        XCTAssertTrue(manager.setActiveWorkspace(other, on: monitors[1].id))
        func facts(focused: WorkspaceDescriptor.ID) -> WorkspaceBarMenuFacts {
            let live = controller.workspaceBarMenuFacts()
            return .init(
                displays: live.displays, focusedWindowWorkspaceId: focused, scratchpadSlots: [], showing: live.showing
            )
        }
        func offersMoveHere(_ id: WorkspaceDescriptor.ID) throws -> Bool {
            let target = try XCTUnwrap(controller.workspaceBarWorkspaceMenuTarget(for: id))
            return WorkspaceBarMenuBuilder.workspaceMenu(for: target, facts: facts(focused: ws1))
                .contains(.action("Move Focused Window Here", .moveFocusedWindow(toWorkspace: id)))
        }
        func moves(_ token: WindowToken) throws -> [WorkspaceBarMenuItem] {
            let target = try XCTUnwrap(controller.workspaceBarWindowMenuTarget(for: token, title: "W"))
            return Array(WorkspaceBarMenuBuilder.windowMenu(for: [target], facts: facts(focused: ws1)).prefix(2))
        }

        XCTAssertEqual(facts(focused: ws1).showing, [ws1, other])
        XCTAssertFalse(try offersMoveHere(ws1))
        XCTAssertFalse(try offersMoveHere(ws2))
        XCTAssertTrue(try offersMoveHere(other))
        XCTAssertEqual(try moves(window), [
            .submenu("Move to Workspace", [
                .header("Second"), .action("3", .moveWindowsToWorkspace([window], other))
            ]),
            .submenu("Move to Monitor", [.action("Second", .moveWindowsToMonitor([window], monitors[1].id))])
        ])
        XCTAssertEqual(try moves(hidden), [
            .submenu("Move to Workspace", [], isEnabled: false),
            .submenu("Move to Monitor", [], isEnabled: false)
        ])
        XCTAssertEqual(controller.workspaceBarWindowMenuTarget(for: hidden, title: "H")?.canSummon, false)
    }

    func testUndoDoesNotPullBackAWindowThatWentToAHiddenDesktop() throws {
        let (controller, ws1, ws2) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let keys = recordKeys(shortcuts: [:])
        let manager = controller.workspaceManager
        _ = addTiledWindow(controller, pid: 95_023, windowId: 95_223, to: ws1)
        let dragged = addTiledWindow(controller, pid: 95_024, windowId: 95_224, to: ws1)
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        let start = controller.niriLayoutHandler.layoutChangeStartCoveringEveryNiriWorkspace(in: ws1)
        NativeSpaceWorkspaceLink.adoptWindowSpaces(controller, [dragged.windowId: desktop2])
        controller.niriLayoutHandler.recordLayoutChange(since: start)

        XCTAssertFalse(controller.niriLayoutHandler.stepLayoutHistory(.undo, in: ws1))

        XCTAssertEqual(manager.workspace(for: dragged), ws2)
        XCTAssertEqual(keys.notices.count, 1)
    }

    func testAnAppRuleAppliesOnlyWhenItsDesktopIsShowing() throws {
        let (controller, ws1, _) = try makeController()
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        func place(_ name: String) -> WorkspacePlacementResolution {
            PlacementResolver(workspaceManager: controller.workspaceManager).resolveWorkspacePlacement(
                window: .init(
                    axRef: nil, pid: 95_025, parentWindowId: nil, placementMode: .tiling, appKitFrame: nil,
                    existingEntry: nil
                ),
                rules: .init(
                    workspaceName: name, assignToWorkspaceForAllWindows: true, inheritTrackedParentWorkspace: false,
                    structuralReplacementWorkspaceId: nil, allowsFloatingSpawnPlacement: false
                ),
                context: .init(
                    origin: .liveCreate, createPlacementContext: nil, fallbackWorkspaceId: nil,
                    reevaluation: .automatic
                )
            )
        }

        XCTAssertEqual(place("1").rung, .workspaceRule)
        let refused = place("2")
        XCTAssertEqual(refused.workspaceId, ws1)
        XCTAssertEqual(refused.ruleSkipReason, .desktopNotShowing)
    }

    // MARK: a layout per Desktop

    func testALayoutStaysWithItsDesktopWhenReorderedAndAfterARestart() throws {
        useOwnLayoutDefaults()
        // Seven Desktops, more than the settings list.
        let spaces = (0 ..< 7).map { UInt64(95_600 + $0) }
        let (controller, _, _) = try makeController()
        defer { controller.layoutRefreshController.resetState() }
        let manager = controller.workspaceManager
        show(spaces, on: 0, current: spaces[6])
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        NativeSpaceWorkspaceLink.followActiveSpaces(controller)
        let seventh = try XCTUnwrap(manager.workspaceId(named: "7"))
        let configured = controller.settings.workspaces.configurations
        let target = try XCTUnwrap(controller.workspaceBarWorkspaceMenuTarget(for: seventh))
        XCTAssertFalse(target.isConfigured)
        XCTAssertTrue(target.canSetLayout)

        XCTAssertEqual(controller.commandHandler.toggleWorkspaceLayout(), .executed)
        XCTAssertEqual(manager.activeLayoutKind(for: seventh), .dwindle)
        XCTAssertEqual(controller.commandHandler.setWorkspaceLayout(.dwindle), .noChange)
        XCTAssertEqual(controller.settings.workspaces.configurations, configured)

        show([spaces[6]] + spaces[0 ..< 6], on: 0, current: spaces[6])
        NativeSpaceWorkspaceLink.linkDesktops(controller)
        XCTAssertEqual(manager.descriptor(for: seventh)?.name, "1")
        XCTAssertEqual(manager.activeLayoutKind(for: seventh), .dwindle)
        XCTAssertEqual(
            manager.workspaces.filter { manager.activeLayoutKind(for: $0.id) == .dwindle }.map(\.id), [seventh]
        )

        // After a restart macOS gives the same Desktops new ids; only the UUIDs last.
        let (restarted, _, _) = try makeController()
        defer { restarted.layoutRefreshController.resetState() }
        let monitor = monitors[0]
        NativeSpaceWorkspaceLink.managedSpaces = { [ManagedDisplaySpaces(
            displayIdentifier: monitor.displayUUID ?? String(monitor.displayId), spaceIds: [1, 2], currentSpaceId: 1,
            fullscreenSpaceIds: [], spaceUUIDs: [1: "uuid-95600", 2: "uuid-95606"]
        )] }
        NativeSpaceWorkspaceLink.linkDesktops(restarted)
        let after = restarted.workspaceManager
        XCTAssertEqual(
            after.workspaces.map { after.activeLayoutKind(for: $0.id) }, [.niri, .dwindle]
        )
    }

    // MARK: fixture

    @discardableResult
    private func perform(
        _ action: WorkspaceAction, source: CommandHandler.Source = .shortcut, _ controller: WMController
    ) -> ExternalCommandResult {
        controller.commandHandler.perform(action, source: source, controller: controller)
    }

    private func useOwnLayoutDefaults() {
        let name = "NativeSpaceWorkspaceLinkTests-\(UUID().uuidString)"
        let original = NativeSpaceWorkspaceLink.layoutDefaults
        NativeSpaceWorkspaceLink.layoutDefaults = UserDefaults(suiteName: name)!
        addTeardownBlock { @MainActor in
            NativeSpaceWorkspaceLink.layoutDefaults.removePersistentDomain(forName: name)
            NativeSpaceWorkspaceLink.layoutDefaults = original
        }
    }

    private var displays: [ManagedDisplaySpaces] = []
    private var monitors: [Monitor] = []

    private func show(
        _ spaces: [UInt64], on display: Int, current: UInt64? = nil, fullscreen: Set<UInt64> = []
    ) {
        let monitor = monitors[display]
        let shown = ManagedDisplaySpaces(
            displayIdentifier: monitor.displayUUID ?? String(monitor.displayId),
            spaceIds: spaces,
            currentSpaceId: current ?? spaces.first ?? 0,
            fullscreenSpaceIds: fullscreen,
            spaceUUIDs: Dictionary(uniqueKeysWithValues: spaces.map { ($0, "uuid-\($0)") })
        )
        if display < displays.count { displays[display] = shown } else { displays.append(shown) }
        let listed = displays.filter { !$0.spaceIds.isEmpty }
        NativeSpaceWorkspaceLink.managedSpaces = { listed }
    }

    private final class KeyRecorder {
        var pressed: [NativeSpaceWorkspaceLink.KeyPress] = []
        var notices: [String] = []
    }

    private func recordKeys(shortcuts: [Int: CGKeyCode]) -> KeyRecorder {
        let recorder = KeyRecorder()
        let press = NativeSpaceWorkspaceLink.press
        let shortcut = NativeSpaceWorkspaceLink.desktopShortcut
        let notice = NativeSpaceWorkspaceLink.showNotice
        NativeSpaceWorkspaceLink.press = { recorder.pressed.append($0)
            return true
        }
        NativeSpaceWorkspaceLink.desktopShortcut = { number in
            shortcuts[number].map { .init(key: $0, flags: .maskControl) }
        }
        NativeSpaceWorkspaceLink.showNotice = { message, _ in recorder.notices.append(message) }
        addTeardownBlock { @MainActor in
            NativeSpaceWorkspaceLink.press = press
            NativeSpaceWorkspaceLink.desktopShortcut = shortcut
            NativeSpaceWorkspaceLink.showNotice = notice
        }
        return recorder
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0 ..< 200 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(condition())
    }

    private func makeController(
        secondDisplay: Bool = false
    ) throws -> (WMController, WorkspaceDescriptor.ID, WorkspaceDescriptor.ID) {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let monitor = Monitor(
            id: .init(displayId: 95_000),
            displayId: 95_000,
            frame: frame,
            visibleFrame: frame,
            hasNotch: false,
            name: "Test"
        )
        let secondFrame = CGRect(x: 1000, y: 0, width: 800, height: 600)
        monitors = [monitor] + (secondDisplay ? [Monitor(
            id: .init(displayId: 95_001),
            displayId: 95_001,
            frame: secondFrame,
            visibleFrame: secondFrame,
            hasNotch: false,
            name: "Second"
        )] : [])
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
        manager.applyMonitorConfigurationChange(monitors)
        manager.applySettings()
        controller.niriLayoutHandler.enableNiriLayout()
        let ws1 = try XCTUnwrap(manager.workspaceId(named: "1"))
        let ws2 = try XCTUnwrap(manager.workspaceId(named: "2"))
        XCTAssertTrue(manager.setActiveWorkspace(ws1, on: monitor.id, updateInteractionMonitor: false))
        controller.layoutRefreshController.resetState()

        // Mission Control order: Desktop 1, a full-screen app, Desktop 2.
        let original = NativeSpaceWorkspaceLink.managedSpaces
        displays = []
        show([desktop1, fullscreen, desktop2], on: 0, fullscreen: [fullscreen])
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
