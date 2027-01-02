// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: upstream features that don't fit native Spaces.

@testable import OmniWM
import XCTest

extension CrossDisplayDragTests {
    func testMoveAllWindowsIsRefusedWhenWorkspacesAreDesktops() throws {
        let fixture = try makeFixture([.niri, .niri])
        let first = addWindow(1, to: fixture.source, fixture)
        let second = addWindow(2, to: fixture.source, fixture)
        NativeSpaceWorkspaceLink.isEnabledForTests = true
        defer { NativeSpaceWorkspaceLink.isEnabledForTests = false }

        let result = fixture.controller.workspaceNavigationHandler.moveAllWindows(
            from: fixture.source, to: fixture.target
        )

        XCTAssertEqual(result, .workspaceStateConflict)
        XCTAssertEqual(Set(fixture.manager.entries(in: fixture.source).map(\.token)), [first, second])
        XCTAssertTrue(fixture.manager.entries(in: fixture.target).isEmpty)
    }
}

final class OmniSpacesWorkspaceMenuTests: XCTestCase {
    func testWorkspaceMenuCanLeaveOutMoveAllWindows() {
        let target = WorkspaceBarWorkspaceMenuTarget(
            id: WorkspaceDescriptor.ID(), monitorId: Monitor.ID(displayId: 1),
            isConfigured: true, hasWindows: true, layout: .niri
        )

        let upstream = titles(WorkspaceBarMenuBuilder.workspaceMenu(for: target, facts: facts))
        let spaces = titles(WorkspaceBarMenuBuilder.workspaceMenu(for: target, facts: facts, canMoveAllWindows: false))

        XCTAssertTrue(upstream.contains("Move All Windows to Workspace"))
        XCTAssertEqual(spaces, upstream.filter { $0 != "Move All Windows to Workspace" })
    }

    func testDesktopsHaveNoRenameOrMoveToMonitor() {
        func menu(isDesktop: Bool) -> [String] {
            titles(WorkspaceBarMenuBuilder.workspaceMenu(for: WorkspaceBarWorkspaceMenuTarget(
                id: WorkspaceDescriptor.ID(), monitorId: Monitor.ID(displayId: 1),
                isConfigured: true, hasWindows: true, layout: .niri, isDesktop: isDesktop
            ), facts: facts))
        }

        let taken = ["Rename…", "Move Workspace to Monitor"]
        XCTAssertTrue(Set(taken).isSubset(of: menu(isDesktop: false)))
        XCTAssertEqual(menu(isDesktop: true), menu(isDesktop: false).filter { !taken.contains($0) })
    }

    private let facts = WorkspaceBarMenuFacts(displays: [], focusedWindowWorkspaceId: nil, scratchpadSlots: [])

    private func titles(_ items: [WorkspaceBarMenuItem]) -> [String] {
        items.compactMap {
            switch $0 {
            case let .action(title, _, _, _, _),
                 let .submenu(title, _, _, _): title
            default: nil
            }
        }
    }
}

final class OmniSpacesWheelDirectionTests: XCTestCase {
    func testReversedWheelSwitchesTheOtherWay() {
        XCTAssertEqual(StatusBarController.wheelOffset(1, reversed: false), 1)
        XCTAssertEqual(StatusBarController.wheelOffset(-1, reversed: false), -1)
        XCTAssertEqual(StatusBarController.wheelOffset(1, reversed: true), -1)
        XCTAssertEqual(StatusBarController.wheelOffset(-1, reversed: true), 1)
    }
}
