// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import CoreGraphics
@testable import OmniWM
import XCTest

@MainActor
final class DockReservationCheckTests: XCTestCase {
    private let frame = CGRect(x: 0, y: 0, width: 5120, height: 1440)

    func testHeldRightEdgeOfHiddenDockCounts() {
        let visible = CGRect(x: 0, y: 0, width: 5062, height: 1440)
        XCTAssertTrue(DockReservationCheck.isHeld(screens: [(frame, visible)], edge: .right, autohides: true))
    }

    func testHiddenDocksFewPointsDoNotCount() {
        let visible = CGRect(x: 0, y: 0, width: 5116, height: 1409)
        XCTAssertFalse(DockReservationCheck.isHeld(screens: [(frame, visible)], edge: .right, autohides: true))
    }

    func testShownDockIsLeftAlone() {
        let visible = CGRect(x: 0, y: 0, width: 5062, height: 1440)
        XCTAssertFalse(DockReservationCheck.isHeld(screens: [(frame, visible)], edge: .right, autohides: false))
    }

    func testMenuBarIsNotTheDock() {
        let visible = CGRect(x: 0, y: 0, width: 5120, height: 1409)
        for edge in [DockReservationCheck.Edge.left, .bottom, .right] {
            XCTAssertFalse(DockReservationCheck.isHeld(screens: [(frame, visible)], edge: edge, autohides: true))
        }
    }

    func testLeftAndBottomEdges() {
        let left = CGRect(x: 60, y: 0, width: 5060, height: 1440)
        let bottom = CGRect(x: 0, y: 60, width: 5120, height: 1380)
        XCTAssertTrue(DockReservationCheck.isHeld(screens: [(frame, left)], edge: .left, autohides: true))
        XCTAssertTrue(DockReservationCheck.isHeld(screens: [(frame, bottom)], edge: .bottom, autohides: true))
        XCTAssertFalse(DockReservationCheck.isHeld(screens: [(frame, bottom)], edge: .left, autohides: true))
    }
}
