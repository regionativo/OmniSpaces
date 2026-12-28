// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

@testable import OmniWM
import XCTest

@MainActor
final class DesktopSettingsTests: XCTestCase {
    override func tearDown() async throws {
        NativeSpaceWorkspaceLink.isEnabledForTests = false
    }

    func testSearchLeavesOutWhatMacOSHasTakenOver() {
        let queries = [
            "Enable Overview", "Hidden Bar", "Slide Workspace Switches", "Slide Direction", "Home Monitor",
            "Display Name", "Delete Workspace", "Use Workspace Number"
        ]
        for query in queries {
            XCTAssertFalse(SettingsSearchIndex.results(for: query).isEmpty, query)
        }

        NativeSpaceWorkspaceLink.isEnabledForTests = true
        for query in queries {
            XCTAssertEqual(SettingsSearchIndex.results(for: query).map(\.title), [], query)
        }
        XCTAssertFalse(SettingsSearchIndex.results(for: "Wrap Around").isEmpty)
        XCTAssertFalse(SettingsSearchIndex.results(for: "Layout Algorithm").isEmpty)
    }

    func testSearchFindsTheDesktopsPageAndItsSwitches() throws {
        XCTAssertEqual(SettingsSection.workspaces.displayName, "Workspaces")
        XCTAssertTrue(SettingsSearchIndex.results(for: "Reverse Wheel").isEmpty)

        NativeSpaceWorkspaceLink.isEnabledForTests = true
        XCTAssertEqual(SettingsSection.workspaces.displayName, "Desktops")
        XCTAssertTrue(SettingsSearchIndex.results(for: "Desktops").contains {
            $0.route == SettingsRoute(section: .workspaces)
        })
        XCTAssertTrue(SettingsSearchIndex.results(for: "workspaces").contains { $0.route.section == .workspaces })
        let wheel = try XCTUnwrap(SettingsSearchIndex.results(for: "Reverse Wheel").first)
        XCTAssertEqual(wheel.route.section, .workspaces)
        let peek = try XCTUnwrap(SettingsSearchIndex.results(for: "Peek").first)
        XCTAssertEqual(peek.route.tab, "status")
        XCTAssertEqual(Set(SettingsSearchIndex.entries.map(\.id)).count, SettingsSearchIndex.entries.count)
    }

    func testOmniWMsNameForADesktopStillFindsSettingsAndActions() throws {
        XCTAssertTrue(SettingsSearchIndex.results(for: "Workspace Pills").contains { $0.title == "Desktop Pills" })
        let action = try XCTUnwrap(ActionCatalog.spec(for: "switchWorkspace.0"))
        XCTAssertEqual(action.title, "Switch to Desktop 1")
        XCTAssertTrue(action.searchTerms.contains("Switch to Workspace 1"))
    }

    func testTheFocusBorderFadeIsLeftOutWithDesktops() {
        XCTAssertTrue(SettingsSearchIndex.results(for: "Fade In Focus Border").contains {
            $0.route.anchor == "Fade In Focus Border"
        })
        NativeSpaceWorkspaceLink.isEnabledForTests = true
        XCTAssertFalse(SettingsSearchIndex.results(for: "Fade In Focus Border").contains {
            $0.route.anchor == "Fade In Focus Border"
        })
    }

    func testTheScreenRecordingTextNamesOverviewOnlyWithoutDesktops() {
        XCTAssertTrue(LaunchPermissionKind.screenRecording.detail.contains("Overview"))
        NativeSpaceWorkspaceLink.isEnabledForTests = true
        XCTAssertFalse(LaunchPermissionKind.screenRecording.detail.contains("Overview"))
    }

    func testHiddenPagesGesturesControlsAndCommands() throws {
        let commands = try ["toggleOverview", "moveWorkspaceToMonitor.left", "renameWorkspace", "toggleHiddenBarPanel"]
            .map { try XCTUnwrap(ActionCatalog.spec(for: $0)?.command) }
            + [.workspace(.swapWithMonitor(.left))]
        let kept = try ["switchWorkspace.0", "moveToWorkspace.0", "moveWindowToMonitor.left", "toggleWorkspaceLayout"]
            .map { try XCTUnwrap(ActionCatalog.spec(for: $0)?.command) }
        XCTAssertFalse(SettingsSection.allCases.contains { DesktopSettings.hides($0) })
        XCTAssertFalse(GestureAssignmentAction.allCases.contains { DesktopSettings.hides($0) })
        XCTAssertFalse(commands.contains { DesktopSettings.hides($0) })

        NativeSpaceWorkspaceLink.isEnabledForTests = true
        XCTAssertEqual(SettingsSection.allCases.filter { DesktopSettings.hides($0) }, [.overview])
        XCTAssertEqual(
            GestureAssignmentAction.allCases.filter { !DesktopSettings.hides($0) },
            [.columns, .move, .resize]
        )
        XCTAssertEqual(StatusMenuControl.allCases.filter { DesktopSettings.hides($0) }, [.hiddenBarEnabled])
        XCTAssertTrue(commands.allSatisfy { DesktopSettings.hides($0) })
        XCTAssertFalse(kept.contains { DesktopSettings.hides($0) })
    }
}
