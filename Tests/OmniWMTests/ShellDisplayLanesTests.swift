// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

import Foundation
@testable import OmniWM
import XCTest

final class ShellDisplayLanesTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try write("return { leading = {} }\n", to: "default/shell.luau")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testADisplaySetsItsOwnLanesAndTakesTheRestFromTheProfile() throws {
        try write("""
        return {
            profiles = { default = {
                leading = { "apple-menu" },
                center = { "workspaces" },
                trailing = { "volume", "battery", "clock" },
                displays = {
                    { monitorName = "Sidecar Display (AirPlay)", trailing = { "clock" } },
                },
            } },
        }
        """, to: "shell.luau")
        var problems: [String] = []
        let config = try XCTUnwrap(ShellConfig.load(shellDirectory: root, problems: &problems))
        XCTAssertEqual(problems, [])

        let sidecar = config.lanes(onMonitorNamed: "sidecar display (airplay)")
        XCTAssertEqual(sidecar.leading, ["apple-menu"])
        XCTAssertEqual(sidecar.center, ["workspaces"])
        XCTAssertEqual(sidecar.trailing, ["clock"])
        XCTAssertNil(config.lane(of: "volume", onMonitorNamed: "Sidecar Display (AirPlay)"))
        XCTAssertEqual(config.lane(of: "clock", onMonitorNamed: "Sidecar Display (AirPlay)")?.lane, .trailing)

        let ultrawide = config.lanes(onMonitorNamed: "Odyssey G95C")
        XCTAssertEqual(ultrawide.trailing, ["volume", "battery", "clock"])
        XCTAssertEqual(config.lane(of: "volume", onMonitorNamed: "Odyssey G95C")?.rank, 0)
    }

    func testAWidgetOnlyOneDisplayListsIsStillLoaded() throws {
        try write("""
        return { profiles = { default = {
            trailing = { "clock" },
            displays = { { monitorName = "Odyssey G95C", trailing = { "system-stats", "clock" } } },
        } } }
        """, to: "shell.luau")
        var problems: [String] = []
        let config = try XCTUnwrap(ShellConfig.load(shellDirectory: root, problems: &problems))
        XCTAssertTrue(config.widgetReferences.contains("system-stats"))
        XCTAssertEqual(config.barLane(of: "system-stats"), .trailing)
        XCTAssertNil(config.lane(of: "system-stats", onMonitorNamed: "Built-in Retina Display"))
    }

    func testBadEntriesAreReported() throws {
        try write("""
        return { profiles = { default = {
            displays = { { trailing = { "clock" } }, { monitorName = "X", theme = "dark" } },
        } } }
        """, to: "shell.luau")
        var problems: [String] = []
        let config = try XCTUnwrap(ShellConfig.load(shellDirectory: root, problems: &problems))
        XCTAssertEqual(config.displays.map(\.monitorName), ["X"])
        XCTAssertTrue(problems.contains { $0.contains("needs a monitorName") })
        XCTAssertTrue(problems.contains { $0.contains("not theme") })
    }

    private func write(_ text: String, to path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
}
