// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

// SPDX-License-Identifier: GPL-2.0-only
// OmniSpaces: each native Space is a workspace.

import AppKit
import SwiftUI

// A short message on screen when a Desktop switch can't happen, gone after a few seconds.
@MainActor
enum DesktopSwitchNotice {
    private static let surfaceID = "desktop-switch-notice"
    private static var panel: NoticePanel?
    private static var dismissal: Task<Void, Never>?

    static func show(_ message: String, _ controller: WMController) {
        let panel = panel ?? NoticePanel(
            contentRect: .zero, registry: controller.ownedWindowRegistry, surfaceID: surfaceID
        )
        self.panel = panel
        panel.ignoresMouseEvents = true
        let host = NSHostingView(rootView: DesktopSwitchNoticeView(message: message))
        panel.contentView = host
        if let screen = NSScreen.screen(containing: NSEvent.mouseLocation) ?? NSScreen.main {
            panel.setFrame(
                SecureInputIndicatorController.panelFrame(size: host.fittingSize, visibleFrame: screen.visibleFrame),
                display: true
            )
        }
        panel.orderFrontRegardless()
        dismissal?.cancel()
        dismissal = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }
}

private struct DesktopSwitchNoticeView: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .omniGlassEffect(in: Capsule())
            .fixedSize()
    }
}
