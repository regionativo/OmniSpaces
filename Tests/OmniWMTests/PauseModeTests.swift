// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation
@testable import OmniWM
import XCTest

@MainActor
final class PauseModeTests: XCTestCase {
    @MainActor
    private final class FakeMac {
        var values: [TrackpadGestures.Key: Int] = [:]
        var applied = 0
        var system: TrackpadGestures.System {
            .init(
                read: { self.values[$0] },
                write: { self.values[$0] = $1 },
                apply: { self.applied += 1 }
            )
        }
    }

    private var suite = ""
    private var defaults = UserDefaults.standard
    private let mac = FakeMac()
    private let sideways = TrackpadGestures.keys[0]

    override func setUp() async throws {
        suite = "PauseModeTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        for key in TrackpadGestures.keys.dropLast() { mac.values[key] = key.isBoolean ? 1 : 2 }
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        NativeSpaceWorkspaceLink.press = { _ in false }
    }

    private var gestures: TrackpadGestures {
        TrackpadGestures(system: mac.system, defaults: defaults)
    }

    private func makeController() -> WMController {
        let controller = WindowAdmissionTestSupport.controller(prefix: "PauseMode")
        controller.pauseMode.gestures = gestures
        return controller
    }

    private func set(_ paused: Bool, _ controller: WMController) async {
        controller.pauseMode.set(paused: paused, controller)
        await withCheckedContinuation { done in
            controller.serviceLifecycleManager.stopRestoringWindows { done.resume() }
        }
    }

    func testEachSetOfGesturesComesBack() {
        let own = mac.values
        gestures.turnOn()
        mac.values[sideways] = 0
        mac.values[TrackpadGestures.keys.last!] = 0
        let whileOn = mac.values

        gestures.turnOff()
        XCTAssertEqual(mac.values, own)
        gestures.turnOn()
        XCTAssertEqual(mac.values, whileOn)
        XCTAssertEqual(mac.applied, 2)

        gestures.turnOff()
        mac.values[sideways] = 1
        gestures.turnOn()
        XCTAssertEqual(mac.values[sideways], 0)
        gestures.turnOff()
        XCTAssertEqual(mac.values[sideways], 1)
    }

    func testNothingIsAppliedWhenBothSetsAreTheSame() {
        gestures.turnOn()
        gestures.turnOff()
        gestures.turnOn()
        XCTAssertEqual(mac.applied, 0)
    }

    func testACrashDoesNotLoseTheUsersOwnGestures() {
        let own = mac.values
        gestures.turnOn()
        mac.values[sideways] = 0
        gestures.turnOn()
        XCTAssertEqual(mac.values[sideways], 0)
        gestures.turnOff()
        XCTAssertEqual(mac.values, own)
    }

    func testTurningOffWithoutHavingTurnedOnChangesNothing() {
        let own = mac.values
        gestures.turnOff()
        XCTAssertEqual(mac.values, own)
        XCTAssertNil(defaults.dictionary(forKey: TrackpadGestures.whileOnKey))
    }

    func testPausingStopsOmniSpacesAndASettingsReloadDoesNotResumeIt() async {
        let controller = makeController()
        let own = mac.values
        gestures.turnOn()
        mac.values[sideways] = 0
        await set(true, controller)
        XCTAssertTrue(controller.pauseMode.isPaused)
        XCTAssertFalse(controller.desiredEnabled)
        XCTAssertEqual(mac.values, own)
        controller.applyPersistedSettings(controller.settings, startServices: true)
        XCTAssertFalse(controller.desiredEnabled)

        controller.pauseMode.set(paused: false, controller)
        XCTAssertTrue(controller.desiredEnabled)
        XCTAssertEqual(mac.values[sideways], 0)
        controller.setEnabled(false)
    }

    func testOnlyTheChosenShortcutsWork() async {
        var pressed: [NativeSpaceWorkspaceLink.KeyPress] = []
        NativeSpaceWorkspaceLink.press = { pressed.append($0)
            return true
        }
        let controller = makeController()
        let all = HotkeyBindingRegistry.defaults()
        XCTAssertEqual(controller.pauseMode.active(all).count, all.count)
        XCTAssertFalse(controller.pauseMode.handle(.workspace(.next), controller))
        await set(true, controller)
        XCTAssertEqual(controller.pauseMode.active(all).map(\.command), [.pauseOmniSpaces])
        XCTAssertTrue(controller.pauseMode.handle(.workspace(.next), controller))
        XCTAssertTrue(pressed.isEmpty)

        defaults.set(true, forKey: PauseMode.keepsDesktopShortcutsKey)
        XCTAssertEqual(
            Set(controller.pauseMode.active(all).map(\.command)),
            [.pauseOmniSpaces, .workspace(.next), .workspace(.previous)]
        )
        XCTAssertTrue(controller.pauseMode.handle(.workspace(.next), controller))
        XCTAssertTrue(controller.pauseMode.handle(.workspace(.previous), controller))
        XCTAssertEqual(pressed.map(\.key), [124, 123])
    }

    func testTheMenuKeepsTheWayBack() async {
        let controller = makeController()
        let settings = controller.settings
        settings.statusMenu.showControls = false
        let model = StatusMenuModel(settings: settings, controller: controller)
        XCTAssertFalse(model.showsControls)
        await set(true, controller)
        XCTAssertTrue(model.showsControls)
        XCTAssertEqual(Set(model.visibleToggleTiles.map(\.control)), [.pause, .preventSleepEnabled])
        XCTAssertFalse(StatusMenuItem.allCases.contains { $0 != .settings && model.isMenuItemVisible($0) })
    }
}
