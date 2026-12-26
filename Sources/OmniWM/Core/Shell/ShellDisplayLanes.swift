// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

import Foundation

// A display's own bar lanes, from a profile's `displays` list in shell.luau:
//
//     displays = {
//         { monitorName = "Sidecar Display (AirPlay)", trailing = { "battery", "clock" } },
//     }
//
// A lane left out comes from the profile; the display name is matched without regard to case.
struct ShellDisplayLanes: Equatable, Sendable {
    var monitorName: String
    var leading: [String]?
    var center: [String]?
    var trailing: [String]?

    init(monitorName: String, leading: [String]? = nil, center: [String]? = nil, trailing: [String]? = nil) {
        self.monitorName = monitorName
        self.leading = leading
        self.center = center
        self.trailing = trailing
    }

    var node: SettingsLuauValue {
        var table: [String: SettingsLuauValue] = ["monitorName": .string(monitorName)]
        func list(_ names: [String]) -> SettingsLuauValue {
            .list(names.map(SettingsLuauValue.string))
        }
        if let leading { table["leading"] = list(leading) }
        if let center { table["center"] = list(center) }
        if let trailing { table["trailing"] = list(trailing) }
        return .record(table)
    }

    var widgets: [String] {
        (leading ?? []) + (center ?? []) + (trailing ?? [])
    }

    func matches(_ name: String) -> Bool {
        monitorName.caseInsensitiveCompare(name) == .orderedSame
    }

    func lane(of widget: String) -> ShellLane? {
        if leading?.contains(widget) == true { return .leading }
        if center?.contains(widget) == true { return .center }
        if trailing?.contains(widget) == true { return .trailing }
        return nil
    }

    static func parse(_ node: SettingsLuauValue?, _ problems: inout [String]) -> [ShellDisplayLanes] {
        guard let node, node != .record([:]) else { return [] }
        guard case let .list(entries) = node else {
            ShellConfig.report("shell.luau: displays must be a list of display entries", &problems)
            return []
        }
        return entries.compactMap { entry in
            guard case let .record(table) = entry, case let .string(name)? = table["monitorName"], !name.isEmpty
            else {
                ShellConfig.report("shell.luau: each displays entry needs a monitorName", &problems)
                return nil
            }
            let known: Set = ["monitorName", "leading", "center", "trailing"]
            for key in table.keys where !known.contains(key) {
                ShellConfig.report(
                    "shell.luau: displays entries take monitorName, leading, center and trailing, not \(key)",
                    &problems
                )
            }
            func lane(_ key: String) -> [String]? {
                table[key].map { ShellConfig.names($0, key: "displays.\(key)", &problems) }
            }
            return ShellDisplayLanes(
                monitorName: name, leading: lane("leading"), center: lane("center"), trailing: lane("trailing")
            )
        }
    }
}
