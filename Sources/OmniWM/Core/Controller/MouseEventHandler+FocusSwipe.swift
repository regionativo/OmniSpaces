// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: the "focus" trackpad scroll style.

import Foundation

// With `trackpadScrollStyle = "focus"`, a column-scroll swipe never drags the strip. Each step of
// travel runs the same command as the focus.left/right hotkeys, so focus moves one column and the
// strip moves only as far as that command would move it to reveal the column.
extension MouseEventHandler {
    // Travel, in gesture units (the trackpad's width is 500), that moves focus one column.
    static let focusSwipeStepUnits: CGFloat = 60
    // A swipe released before its first step still moves one column if it travelled this far.
    static let focusSwipeReleaseUnits: CGFloat = 25

    var usesFocusSwipe: Bool {
        controller?.settings.gestures.trackpadScrollStyle == .focus
    }

    func handleFocusSwipeFrame(primaryDelta: CGFloat, horizontal: Bool) {
        guard let controller else { return }
        let delta = controller.settings.gestures.invertDirection ? -primaryDelta : primaryDelta
        state.focusSwipeTravel += delta
        while abs(state.focusSwipeTravel) >= Self.focusSwipeStepUnits {
            let forward = state.focusSwipeTravel > 0
            state.focusSwipeTravel -= forward ? Self.focusSwipeStepUnits : -Self.focusSwipeStepUnits
            state.focusSwipeSteps += 1
            focusSwipeStep(forward: forward, horizontal: horizontal)
        }
    }

    func finishFocusSwipe(horizontal: Bool, allowFlick: Bool) {
        defer {
            state.focusSwipeTravel = 0
            state.focusSwipeSteps = 0
        }
        guard allowFlick, state.focusSwipeSteps == 0,
              abs(state.focusSwipeTravel) >= Self.focusSwipeReleaseUnits
        else { return }
        focusSwipeStep(forward: state.focusSwipeTravel > 0, horizontal: horizontal)
    }

    private func focusSwipeStep(forward: Bool, horizontal: Bool) {
        let direction: Direction = horizontal ? (forward ? .right : .left) : (forward ? .down : .up)
        _ = controller?.commandHandler.performCommand(.focus(direction))
    }
}
