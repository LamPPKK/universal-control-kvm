import AppKit
import SwiftUI

private struct HUDContentView: View {
    let isWindowsMode: Bool
    let subtitle: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isWindowsMode ? "desktopcomputer" : "laptopcomputer")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isWindowsMode ? Color.white : Color.primary)

            VStack(alignment: .leading, spacing: 1) {
                Text(isWindowsMode ? "Controlling Windows" : "Back on macOS")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isWindowsMode ? Color.white : Color.primary)

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(isWindowsMode ? Color.white.opacity(0.85) : Color.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(isWindowsMode ? Color.accentColor.opacity(0.92) : Color(nsColor: .windowBackgroundColor).opacity(0.92))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(isWindowsMode ? 0.28 : 0.14), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 10, x: 0, y: 4)
        .padding(8)
    }
}

@MainActor
public final class HUDOverlay {
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    public init() {}

    public func show(isWindowsMode: Bool, subtitle: String) {
        hideWorkItem?.cancel()

        let hosting = NSHostingView(
            rootView: HUDContentView(isWindowsMode: isWindowsMode, subtitle: subtitle)
        )
        let fittingSize = hosting.fittingSize

        let screenFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = screenFrame.midX - fittingSize.width / 2
        let originY = screenFrame.maxY - fittingSize.height - 28
        let frame = NSRect(origin: NSPoint(x: originX, y: originY), size: fittingSize)

        let targetPanel: NSPanel
        if let existing = panel {
            targetPanel = existing
        } else {
            let p = NSPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            self.panel = p
            targetPanel = p
        }

        targetPanel.contentView = hosting
        targetPanel.setFrame(frame, display: true)
        targetPanel.alphaValue = 1.0
        targetPanel.orderFrontRegardless()

        let workItem = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                self?.panel?.animator().alphaValue = 0.0
            }, completionHandler: {
                Task { @MainActor [weak self] in
                    if self?.panel?.alphaValue == 0.0 {
                        self?.panel?.orderOut(nil)
                    }
                }
            })
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }
}
