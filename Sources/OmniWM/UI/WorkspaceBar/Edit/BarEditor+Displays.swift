// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: a display can have bar widgets of its own.

import Foundation

extension BarEditor {
    // The display the editor is open on.
    var displayName: String? {
        monitor.flatMap { id in Monitor.current().first { $0.id == id }?.name }
    }

    // The display whose own widgets the editor changes. Nil when the display shows the style's
    // widgets: then the edit is for all displays that do.
    var ownLanesDisplay: String? {
        guard let displayName,
              desktop.configuration.config.displays.contains(where: { $0.matches(displayName) })
        else { return nil }
        return displayName
    }
}
