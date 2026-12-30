// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation

// The trackpad gestures set in System Settings, kept apart for OmniSpaces on and off, so people can
// free the swipes OmniSpaces uses and still have their own ones back when it is paused or quit.
// They are read just before OmniSpaces turns on, and again just before it turns off.
@MainActor
struct TrackpadGestures {
    struct Key: Hashable {
        let domain: String
        let name: String
        var isBoolean = false

        var id: String {
            "\(domain)|\(name)"
        }
    }

    struct System {
        var read: @MainActor (Key) -> Int?
        // Nil removes the value, which leaves macOS's default.
        var write: @MainActor (Key, Int?) -> Void
        // Makes macOS take up the values that were written.
        var apply: @MainActor () -> Void
    }

    static let keys: [Key] = [
        "com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"
    ].flatMap { domain in
        [
            "TrackpadThreeFingerHorizSwipeGesture", "TrackpadFourFingerHorizSwipeGesture",
            "TrackpadThreeFingerVertSwipeGesture", "TrackpadFourFingerVertSwipeGesture"
        ].map { Key(domain: domain, name: $0) }
            + [Key(domain: domain, name: "TrackpadThreeFingerDrag", isBoolean: true)]
    } + ["showMissionControlGestureEnabled", "showAppExposeGestureEnabled"].map {
        Key(domain: "com.apple.dock", name: $0, isBoolean: true)
    }

    static let whileOnKey = "OmniSpacesGesturesWhileOn"
    static let whileOffKey = "OmniSpacesGesturesWhileOff"
    // Whether macOS has the gestures for OmniSpaces on. Still set at launch after a crash; what
    // macOS has then is not the user's own setup, so it must not be saved as that.
    static let areOnKey = "OmniSpacesGesturesAreOn"
    private static let unset = -1

    var system: System = .live
    var defaults: UserDefaults = .standard

    func turnOn() {
        guard !defaults.bool(forKey: Self.areOnKey) else { return }
        save(Self.whileOffKey)
        defaults.set(true, forKey: Self.areOnKey)
        load(Self.whileOnKey)
    }

    func turnOff() {
        guard defaults.bool(forKey: Self.areOnKey) else { return }
        save(Self.whileOnKey)
        load(Self.whileOffKey)
        defaults.set(false, forKey: Self.areOnKey)
        defaults.synchronize()
    }

    private func save(_ name: String) {
        let values = Self.keys.map { ($0.id, system.read($0) ?? Self.unset) }
        defaults.set(Dictionary(uniqueKeysWithValues: values), forKey: name)
    }

    private func load(_ name: String) {
        guard let saved = defaults.dictionary(forKey: name) as? [String: Int] else { return }
        var changed = false
        for key in Self.keys {
            guard let stored = saved[key.id] else { continue }
            let value = stored == Self.unset ? nil : stored
            guard system.read(key) != value else { continue }
            system.write(key, value)
            changed = true
        }
        if changed { system.apply() }
    }
}

extension TrackpadGestures.System {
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
            // The first command reads the trackpad settings again without logging out. The Dock, which
            // macOS starts again by itself, owns Mission Control and the swipe between Desktops. One
            // process of its own, not waited for, so it finishes even when OmniSpaces is quitting.
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [
                "-c",
                "/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u; "
                    + "/usr/bin/killall Dock"
            ]
            do {
                try process.run()
                DockReservationCheck.scheduleAfterRestart()
            } catch {
                NativeSpaceWorkspaceLink.log.error("could not apply gestures: \(error.localizedDescription)")
            }
        }
    )
}
