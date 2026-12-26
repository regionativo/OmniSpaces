// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
@testable import OmniWM
import XCTest

@MainActor
final class MenuBarPeekTests: XCTestCase {
    private let display = CGRect(x: 0, y: 0, width: 5120, height: 1440)

    func testOnlyOptionAloneArmsThePeek() {
        XCTAssertTrue(MenuBarPeek.isOptionAlone([.option]))
        XCTAssertTrue(MenuBarPeek.isOptionAlone([.option, .capsLock]))
        XCTAssertFalse(MenuBarPeek.isOptionAlone([]))
        XCTAssertFalse(MenuBarPeek.isOptionAlone([.option, .command]))
        XCTAssertFalse(MenuBarPeek.isOptionAlone([.option, .shift]))
        XCTAssertFalse(MenuBarPeek.isOptionAlone([.control]))
    }

    func testTopEdgeIsTheLastTwoPointsOfTheDisplay() {
        XCTAssertTrue(MenuBarPeek.isAtTopEdge(CGPoint(x: 100, y: 1440), of: display))
        XCTAssertTrue(MenuBarPeek.isAtTopEdge(CGPoint(x: 100, y: 1438.5), of: display))
        XCTAssertFalse(MenuBarPeek.isAtTopEdge(CGPoint(x: 100, y: 1430), of: display))
        XCTAssertFalse(MenuBarPeek.isAtTopEdge(CGPoint(x: 5200, y: 1440), of: display))
    }

    func testPeekHoldsWhileThePointerIsOnTheMenuBar() {
        XCTAssertTrue(MenuBarPeek.isOnMenuBar(CGPoint(x: 900, y: 1430), of: display, menuBarHeight: 24))
        XCTAssertTrue(MenuBarPeek.isOnMenuBar(CGPoint(x: 900, y: 1410), of: display, menuBarHeight: 24))
        XCTAssertFalse(MenuBarPeek.isOnMenuBar(CGPoint(x: 900, y: 1300), of: display, menuBarHeight: 24))
    }

    func testABarStepsAsideOnlyOnThePeekedDisplay() {
        XCTAssertFalse(MenuBarPeek.hides(Monitor.ID(displayId: 1)))
    }
}
