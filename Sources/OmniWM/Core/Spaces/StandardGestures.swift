// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation

// macOS's own trackpad gestures, which people often turn off so OmniSpaces can use the same
// swipes. Demo Mode sets the chosen ones to macOS's standard and can put the old values back.
@MainActor
struct StandardGestures {
    enum Gesture: String, CaseIterable, Identifiable {
        case desktops, missionControl, appExpose

        var id: String {
            rawValue
        }

        var defaultsKey: String {
            "OmniSpacesDemoModeGesture.\(rawValue)"
        }
    }

    struct Key: Hashable {
        let domain: String
        let name: String

        var id: String {
            "\(domain)|\(name)"
        }

        var isBoolean: Bool {
            domain == StandardGestures.dock
        }

        // Trackpad values: 0 is off, 2 is the standard swipe.
        var standard: Int {
            isBoolean ? 1 : 2
        }
    }

    struct System {
        var read: @MainActor (Key) -> Int?
        // Nil removes the value, which leaves macOS's default.
        var write: @MainActor (Key, Int?) -> Void
        // Makes macOS take up the values that were written.
        var apply: @MainActor () -> Void
    }

    nonisolated static let dock = "com.apple.dock"
    static let trackpads = ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"]
    static let savedKey = "OmniSpacesDemoModeSavedGestures"
    private static let unset = -1

    var system: System = .live
    var defaults: UserDefaults = .standard

    // The up and down swipes share their trackpad values; the Dock has a switch for each.
    static func keys(for gestures: Set<Gesture>) -> [Key] {
        var names: [String] = []
        if gestures.contains(.desktops) {
            names += ["TrackpadThreeFingerHorizSwipeGesture", "TrackpadFourFingerHorizSwipeGesture"]
        }
        if gestures.contains(.missionControl) || gestures.contains(.appExpose) {
            names += ["TrackpadThreeFingerVertSwipeGesture", "TrackpadFourFingerVertSwipeGesture"]
        }
        var keys = trackpads.flatMap { domain in names.map { Key(domain: domain, name: $0) } }
        if gestures.contains(.missionControl) {
            keys.append(Key(domain: dock, name: "showMissionControlGestureEnabled"))
        }
        if gestures.contains(.appExpose) {
            keys.append(Key(domain: dock, name: "showAppExposeGestureEnabled"))
        }
        return keys
    }

    var hasSaved: Bool {
        defaults.dictionary(forKey: Self.savedKey) != nil
    }

    // The old values are saved before anything changes, so a crash cannot lose them. Values saved
    // earlier and never put back are the real ones and stay.
    func setStandard(_ gestures: Set<Gesture>) {
        var saved = defaults.dictionary(forKey: Self.savedKey) as? [String: Int] ?? [:]
        var changed: [Key] = []
        for key in Self.keys(for: gestures) {
            let value = system.read(key)
            guard value != key.standard else { continue }
            if saved[key.id] == nil { saved[key.id] = value ?? Self.unset }
            changed.append(key)
        }
        guard !changed.isEmpty else { return }
        defaults.set(saved, forKey: Self.savedKey)
        for key in changed { system.write(key, key.standard) }
        system.apply()
    }

    func restore() {
        guard let saved = defaults.dictionary(forKey: Self.savedKey) as? [String: Int] else { return }
        for key in Self.keys(for: Set(Gesture.allCases)) {
            guard let value = saved[key.id] else { continue }
            system.write(key, value == Self.unset ? nil : value)
        }
        system.apply()
        forget()
    }

    func forget() {
        defaults.removeObject(forKey: Self.savedKey)
    }
}

extension StandardGestures.System {
    // Tests never touch the real settings.
    static var live: Self {
        NSClassFromString("XCTestCase") == nil ? macOS : Self(read: { _ in nil }, write: { _, _ in }, apply: {})
    }

    private static let macOS = Self(
        read: { key in
            CFPreferencesAppSynchronize(key.domain as CFString)
            return (CFPreferencesCopyAppValue(key.name as CFString, key.domain as CFString) as? NSNumber)?.intValue
        },
        write: { key, value in
            let stored: CFPropertyList? = value.map { key.isBoolean ? NSNumber(value: $0 != 0) : NSNumber(value: $0) }
            CFPreferencesSetAppValue(key.name as CFString, stored, key.domain as CFString)
            CFPreferencesAppSynchronize(key.domain as CFString)
        },
        apply: {
            // The first reads the trackpad settings again without logging out. The Dock, which macOS
            // starts again by itself, owns Mission Control, App Exposé and the swipe between Desktops.
            Task.detached {
                run(
                    "/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings",
                    ["-u"]
                )
                run("/usr/bin/killall", ["Dock"])
            }
        }
    )

    private nonisolated static func run(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            LogChannel(category: "native-spaces")
                .error("Demo Mode could not run \(path): \(error.localizedDescription)")
        }
    }
}
