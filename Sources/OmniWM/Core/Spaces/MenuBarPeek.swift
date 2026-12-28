// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit

// Peek at the real menu bar: hold Option and push the pointer to the top edge of a display whose
// bar covers the menu bar. The bar steps aside and macOS shows its menu bar on that display.
// The top edge alone does nothing. Once open, Option can be let go (macOS shows other menu items
// while it is held); the peek ends when the pointer leaves the menu bar with no menu open.
//
// Option is watched through modifier events. The pointer is read only while Option is held or a
// peek is open, every 30ms, so nothing runs the rest of the time.
@MainActor
enum MenuBarPeek {
    // The display whose bar is stepping aside, if any.
    private(set) static var monitorId: Monitor.ID?

    // Tests turn it on.
    static var isEnabledForTests: Bool? = NSClassFromString("XCTestCase") != nil ? false : nil
    static let defaultsKey = "OmniSpacesMenuBarPeek"
    static var isEnabled: Bool {
        if let isEnabledForTests { return isEnabledForTests }
        return UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? true
    }

    private weak static var controller: WMController?
    private static var localMonitor: Any?
    private static var globalMonitor: Any?
    private static var optionHeld = false
    private static var poll: Task<Void, Never>?

    static func hides(_ monitor: Monitor.ID) -> Bool {
        monitorId == monitor
    }

    static func start(_ controller: WMController) {
        guard isEnabled else { return }
        self.controller = controller
        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                flagsChanged(event.modifierFlags)
                return event
            }
        }
        if globalMonitor == nil {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { event in
                MainActor.assumeIsolated { flagsChanged(event.modifierFlags) }
            }
        }
    }

    static func stop() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        optionHeld = false
        poll?.cancel()
        poll = nil
        end(reason: "OmniWM stopped")
        controller = nil
    }

    // Option alone: with Command, Control or Shift it is a hotkey, not a peek.
    static func isOptionAlone(_ flags: NSEvent.ModifierFlags) -> Bool {
        flags.intersection([.option, .command, .control, .shift]) == .option
    }

    // The pointer touches the display's top edge (AppKit coordinates, y grows upward).
    static func isAtTopEdge(_ point: CGPoint, of frame: CGRect) -> Bool {
        point.x >= frame.minX && point.x < frame.maxX && point.y >= frame.maxY - 2 && point.y <= frame.maxY
    }

    // The pointer is still on the menu bar, or close enough below it.
    static func isOnMenuBar(_ point: CGPoint, of frame: CGRect, menuBarHeight: CGFloat) -> Bool {
        point.x >= frame.minX && point.x < frame.maxX
            && point.y >= frame.maxY - menuBarHeight - 8 && point.y <= frame.maxY + 1
    }

    private static func flagsChanged(_ flags: NSEvent.ModifierFlags) {
        optionHeld = isOptionAlone(flags)
        if optionHeld || monitorId != nil { startPolling() }
    }

    private static func startPolling() {
        guard poll == nil else { return }
        poll = Task { @MainActor in
            while !Task.isCancelled {
                guard step() else { break }
                try? await Task.sleep(for: .milliseconds(30))
            }
            poll = nil
        }
    }

    // One look at the pointer. Returns whether to keep looking.
    private static func step() -> Bool {
        guard let controller else { return false }
        let point = NSEvent.mouseLocation
        if let monitorId {
            guard let monitor = controller.workspaceManager.monitor(byId: monitorId) else {
                end(reason: "display gone")
                return optionHeld
            }
            if isOnMenuBar(point, of: monitor.frame, menuBarHeight: menuBarHeight(monitor)) { return true }
            if menuIsOpen(below: monitor) { return true }
            end(reason: "pointer left the menu bar")
            return optionHeld
        }
        guard optionHeld else { return false }
        guard !MissionControlWatch.isOpen,
              let monitor = controller.workspaceManager.monitors.first(where: { isAtTopEdge(point, of: $0.frame) }),
              barCoversMenuBar(on: monitor, controller)
        else { return true }
        begin(monitor, controller)
        return true
    }

    private static func barCoversMenuBar(on monitor: Monitor, _ controller: WMController) -> Bool {
        let resolved = controller.settings.workspaceBar.resolved(for: monitor)
        return controller.isWorkspaceBarVisible(on: monitor, resolved: resolved)
            && WorkspaceBarManager.hidesMenuBar(resolved)
    }

    private static func begin(_ monitor: Monitor, _ controller: WMController) {
        monitorId = monitor.id
        NativeSpaceWorkspaceLink.log.notice("menu bar peek on \(monitor.name)")
        controller.surfaceReconciler.noteWorldChanged()
        let display = monitor.displayId
        Task { @MainActor in
            guard let hold = controller.workspaceBarManager.menuBarHold else { return }
            let shown = await hold.beginStatusItemAccess(on: display)
            if !shown, monitorId == monitor.id {
                NativeSpaceWorkspaceLink.log.error("menu bar peek: macOS did not show the menu bar")
            }
        }
    }

    private static func end(reason: String) {
        guard monitorId != nil else { return }
        monitorId = nil
        NativeSpaceWorkspaceLink.log.notice("menu bar peek ended: \(reason)")
        guard let controller else { return }
        controller.workspaceBarManager.menuBarHold?.endStatusItemAccess()
        controller.surfaceReconciler.noteWorldChanged()
    }

    private static func menuBarHeight(_ monitor: Monitor) -> CGFloat {
        max(NSStatusBar.system.thickness, monitor.notchHeight, 24)
    }

    // An open menu, or a status item's panel, on this display: a window of another app at the
    // menu level or above that reaches below the menu bar. A menu is at layer 101; status item
    // panels sit at 25 and up. Windows on the menu bar itself stay inside its height.
    private static func menuIsOpen(below monitor: Monitor) -> Bool {
        let ownPid = ProcessInfo.processInfo.processIdentifier
        let top = CGDisplayBounds(monitor.displayId)
        let barBottom = top.minY + menuBarHeight(monitor) + 2
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard let layer = window[kCGWindowLayer as String] as? Int, layer >= 25, layer < 1000,
                  window[kCGWindowOwnerPID as String] as? Int32 != ownPid,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds)
            else { return false }
            return rect.intersects(top) && rect.maxY > barBottom
        }
    }
}
