// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

import ApplicationServices
import Foundation

@_silgen_name("_AXUIElementCreateWithRemoteToken")
private func _AXUIElementCreateWithRemoteToken(_ token: CFData) -> Unmanaged<AXUIElement>?

/// OmniSpaces: finds the Accessibility elements of windows on Desktops that are not showing.
///
/// An app's AXWindows lists only windows on the current Spaces, so after a (re)launch OmniWM
/// would not know the windows on other Desktops until each Desktop was visited. The window
/// server knows them, so the main thread publishes their ids here, and window enumeration (on
/// each app's own thread) adds their elements, found through a remote token as AltTab does.
enum OtherSpaceWindowLookup {
    struct State {
        var windowIdsByPID: [pid_t: Set<Int>] = [:]
        var elementsByPID: [pid_t: [Int: AXUIElement]] = [:]
        /// When to look again for a window whose element was not found.
        var retryByWindowId: [Int: Date] = [:]

        mutating func publish(_ published: [pid_t: Set<Int>]) {
            windowIdsByPID = published
            elementsByPID = elementsByPID.filter { published[$0.key] != nil }
            let hidden = published.values.reduce(into: Set<Int>()) { $0.formUnion($1) }
            retryByWindowId = retryByWindowId.filter { hidden.contains($0.key) }
        }

        /// The windows worth a search now: not found yet, and not searched for in vain lately.
        func idsToSearch(pid: pid_t, missing: Set<Int>, now: Date) -> Set<Int> {
            let known = elementsByPID[pid] ?? [:]
            return missing.filter { known[$0] == nil && (retryByWindowId[$0].map { $0 <= now } ?? true) }
        }

        mutating func record(pid: pid_t, searched: Set<Int>, found: [Int: AXUIElement], now: Date) {
            elementsByPID[pid, default: [:]].merge(found) { _, new in new }
            for id in searched {
                retryByWindowId[id] = found[id] == nil ? now + OtherSpaceWindowLookup.retryInterval : nil
            }
        }
    }

    /// A search that finds nothing tries every element id, so don't repeat it on every scan.
    static let retryInterval: TimeInterval = 30

    private static let lock = NSLock()
    private nonisolated(unsafe) static var state = State()

    private static func withState<T>(_ body: (inout State) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&state)
    }

    private static let log = LogChannel(category: "native-spaces")

    /// Element ids tried per app. AltTab uses the same bound; a lookup takes about 30ms.
    static let maxElementId: UInt64 = 1000

    /// Records which windows sit on a Desktop that is not showing. Call on the main thread
    /// before enumerating windows.
    @MainActor
    static func refresh() {
        guard NativeSpaceWorkspaceLink.isOnInSettings else { return }
        let spaces = SkyLight.shared.managedSpaces()
        let hidden = Set(spaces.flatMap { display in
            display.spaceIds.filter { $0 != display.currentSpaceId && !display.fullscreenSpaceIds.contains($0) }
        })
        guard case let .authoritative(inventory) = SkyLight.shared.nativeSpaceWindowInventory(spaceIds: hidden)
        else { return }
        var byPID: [pid_t: Set<Int>] = [:]
        var spaceByWindow: [Int: UInt64] = [:]
        for (spaceId, windows) in inventory {
            for window in windows where SkyLight.isSuitableNativeSpaceWindow(window) {
                byPID[pid_t(window.pid), default: []].insert(Int(window.id))
                spaceByWindow[Int(window.id)] = spaceId
            }
        }
        hiddenSpaceByWindowId = spaceByWindow
        withState { $0.publish(byPID) }
    }

    /// The hidden Space each window was on at the last refresh. OmniWM's Space topology learns a
    /// window's Space only once it sees the window there, so a window admitted from another
    /// Desktop would otherwise be parked off-screen on its own Desktop.
    @MainActor static var hiddenSpaceByWindowId: [Int: UInt64] = [:]

    /// The elements of `pid`'s windows on other Desktops that `listed` (AXWindows) lacks.
    static func missingElements(pid: pid_t, listed: [AXUIElement]) -> [AXUIElement] {
        guard NativeSpaceWorkspaceLink.isOnInSettings else { return [] }
        let wanted = withState { $0.windowIdsByPID[pid] } ?? []
        guard !wanted.isEmpty else { return [] }
        let listedIds = Set(listed.compactMap { getWindowId(from: $0).map(Int.init) })
        let missing = wanted.subtracting(listedIds)
        guard !missing.isEmpty else { return [] }

        let search = withState { $0.idsToSearch(pid: pid, missing: missing, now: Date()) }
        if !search.isEmpty {
            let found = remoteWindowElements(pid: pid, wanted: search)
            withState { $0.record(pid: pid, searched: search, found: found, now: Date()) }
            log.notice("pid \(pid): found \(found.count) of \(search.count) windows on other Desktops")
        }
        let known = withState { $0.elementsByPID[pid] } ?? [:]
        return missing.sorted().compactMap { known[$0] }
    }

    /// Tries element ids 0..<maxElementId for `pid` and keeps windows whose id is wanted.
    private static func remoteWindowElements(pid: pid_t, wanted: Set<Int>) -> [Int: AXUIElement] {
        var token = Data(count: 20)
        withUnsafeBytes(of: pid) { token.replaceSubrange(0 ..< 4, with: $0) }
        withUnsafeBytes(of: Int32(0x636F_636F)) { token.replaceSubrange(8 ..< 12, with: $0) }
        var found: [Int: AXUIElement] = [:]
        for elementId in 0 ..< maxElementId where found.count < wanted.count {
            withUnsafeBytes(of: elementId) { token.replaceSubrange(12 ..< 20, with: $0) }
            guard let element = _AXUIElementCreateWithRemoteToken(token as CFData)?.takeRetainedValue(),
                  let windowId = getWindowId(from: element).map(Int.init),
                  wanted.contains(windowId), found[windowId] == nil,
                  isWindow(element)
            else { continue }
            found[windowId] = element
        }
        return found
    }

    /// Views inside a window carry its window id too; only the window itself has the window role.
    private static func isWindow(_ element: AXUIElement) -> Bool {
        AXUIElementSetMessagingTimeout(element, 0.1)
        defer { AXUIElementSetMessagingTimeout(element, 0) }
        var role: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success
            && role as? String == kAXWindowRole as String
    }
}
