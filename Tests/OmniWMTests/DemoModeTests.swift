// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import Foundation
@testable import OmniWM
import XCTest

@MainActor
final class DemoModeTests: XCTestCase {
    @MainActor
    private final class FakeMac {
        var values: [StandardGestures.Key: Int] = [:]
        var applied = 0
        var system: StandardGestures.System {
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
    private let allGestures = Set(StandardGestures.Gesture.allCases)
    private let threeFingerSideways = StandardGestures.trackpads.map {
        StandardGestures.Key(domain: $0, name: "TrackpadThreeFingerHorizSwipeGesture")
    }

    override func setUp() async throws {
        suite = "DemoModeTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        NativeSpaceWorkspaceLink.press = { _ in false }
    }

    private var gestures: StandardGestures {
        StandardGestures(system: mac.system, defaults: defaults)
    }

    private func useStandardValues() {
        for key in StandardGestures.keys(for: allGestures) { mac.values[key] = key.standard }
    }

    private func makeController() -> WMController {
        let controller = WindowAdmissionTestSupport.controller(prefix: "DemoMode")
        controller.demoMode.gestures = gestures
        return controller
    }

    private func set(_ on: Bool, _ controller: WMController) async {
        controller.demoMode.set(on, controller)
        await withCheckedContinuation { done in
            controller.serviceLifecycleManager.stopRestoringWindows { done.resume() }
        }
    }

    func testGesturesChangeAndComeBackExactly() {
        useStandardValues()
        for key in threeFingerSideways { mac.values[key] = 0 }
        mac.values[.init(domain: StandardGestures.dock, name: "showAppExposeGestureEnabled")] = nil
        let before = mac.values

        gestures.setStandard(allGestures)
        for key in StandardGestures.keys(for: allGestures) { XCTAssertEqual(mac.values[key], key.standard, key.id) }
        gestures.restore()
        XCTAssertEqual(mac.values, before)
        XCTAssertEqual(mac.applied, 2)
        XCTAssertFalse(gestures.hasSaved)
    }

    func testNothingIsSavedOrAppliedWhenGesturesAreStandardAlready() {
        useStandardValues()
        gestures.setStandard(allGestures)
        XCTAssertEqual(mac.applied, 0)
        XCTAssertFalse(gestures.hasSaved)
    }

    func testOnlyTheChosenGesturesChange() {
        gestures.setStandard([.missionControl])
        XCTAssertFalse(mac.values.keys.contains { $0.name.contains("Horiz") || $0.name.contains("Expose") })
        XCTAssertEqual(mac.values.count, 5)
    }

    func testValuesSavedEarlierAreNotOverwritten() {
        useStandardValues()
        for key in threeFingerSideways { mac.values[key] = 0 }
        gestures.setStandard(allGestures)
        for key in threeFingerSideways { mac.values[key] = 1 }
        gestures.setStandard(allGestures)
        gestures.restore()
        XCTAssertEqual(threeFingerSideways.map { mac.values[$0] }, [0, 0])
    }

    func testDemoModeStopsOmniSpacesAndASettingsReloadDoesNotStartIt() async {
        let controller = makeController()
        await set(true, controller)
        XCTAssertTrue(controller.demoMode.isOn)
        XCTAssertFalse(controller.desiredEnabled)
        XCTAssertTrue(gestures.hasSaved)
        controller.applyPersistedSettings(controller.settings, startServices: true)
        XCTAssertFalse(controller.desiredEnabled)

        controller.demoMode.set(false, controller)
        XCTAssertTrue(controller.desiredEnabled)
        XCTAssertFalse(gestures.hasSaved)
        XCTAssertTrue(mac.values.isEmpty)
        controller.setEnabled(false)
    }

    func testGesturesStayStandardWhenAskedTo() async {
        defaults.set(false, forKey: DemoMode.restoresGesturesKey)
        defaults.set(false, forKey: StandardGestures.Gesture.desktops.defaultsKey)
        let controller = makeController()
        await set(true, controller)
        let during = mac.values
        XCTAssertFalse(during.isEmpty)
        XCTAssertFalse(during.keys.contains { $0.name.contains("Horiz") })
        controller.demoMode.set(false, controller)
        XCTAssertEqual(mac.values, during)
        XCTAssertFalse(gestures.hasSaved)
        controller.setEnabled(false)
    }

    func testLaunchPutsGesturesBackAfterQuittingInDemoMode() {
        gestures.setStandard(allGestures)
        let controller = makeController()
        controller.demoMode.recoverAtLaunch()
        XCTAssertTrue(mac.values.isEmpty)
        XCTAssertFalse(controller.demoMode.isOn)
    }

    func testOnlyTheChosenShortcutsWork() async {
        var pressed: [NativeSpaceWorkspaceLink.KeyPress] = []
        NativeSpaceWorkspaceLink.press = { pressed.append($0)
            return true
        }
        let controller = makeController()
        let all = HotkeyBindingRegistry.defaults()
        XCTAssertEqual(controller.demoMode.active(all).count, all.count)
        XCTAssertFalse(controller.demoMode.handle(.workspace(.next), controller))
        await set(true, controller)
        XCTAssertEqual(controller.demoMode.active(all).map(\.command), [.toggleDemoMode])
        XCTAssertTrue(controller.demoMode.handle(.workspace(.next), controller))
        XCTAssertTrue(pressed.isEmpty)

        defaults.set(true, forKey: DemoMode.keepsDesktopShortcutsKey)
        XCTAssertEqual(
            Set(controller.demoMode.active(all).map(\.command)),
            [.toggleDemoMode, .workspace(.next), .workspace(.previous)]
        )
        XCTAssertTrue(controller.demoMode.handle(.workspace(.next), controller))
        XCTAssertTrue(controller.demoMode.handle(.workspace(.previous), controller))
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
        XCTAssertEqual(Set(model.visibleToggleTiles.map(\.control)), [.demoMode, .preventSleepEnabled])
        XCTAssertFalse(StatusMenuItem.allCases.contains { $0 != .settings && model.isMenuItemVisible($0) })
    }
}
