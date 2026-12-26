// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import ApplicationServices
import Foundation
@testable import OmniWM
import XCTest

final class OtherSpaceWindowLookupTests: XCTestCase {
    private let pid: pid_t = 96_001
    private let now = Date(timeIntervalSinceReferenceDate: 1000)

    func testAWindowNotFoundIsLeftAloneForAWhile() {
        var state = OtherSpaceWindowLookup.State()
        state.publish([pid: [1, 2]])
        XCTAssertEqual(state.idsToSearch(pid: pid, missing: [1, 2], now: now), [1, 2])

        state.record(pid: pid, searched: [1, 2], found: [1: AXUIElementCreateApplication(pid)], now: now)

        XCTAssertEqual(state.idsToSearch(pid: pid, missing: [1, 2], now: now + 1), [])
        let later = now + OtherSpaceWindowLookup.retryInterval
        XCTAssertEqual(state.idsToSearch(pid: pid, missing: [1, 2], now: later), [2])
    }

    func testAWindowThatWasVisitedIsSearchedForAgainAtOnce() {
        var state = OtherSpaceWindowLookup.State()
        state.publish([pid: [2]])
        state.record(pid: pid, searched: [2], found: [:], now: now)

        state.publish([:])
        state.publish([pid: [2]])

        XCTAssertEqual(state.idsToSearch(pid: pid, missing: [2], now: now + 1), [2])
    }
}
