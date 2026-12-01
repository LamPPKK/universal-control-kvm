import AppKit
import CoreGraphics
import SwiftUI
import UniversalControlKVMCore

private struct EdgeGlowView: View {
    let isVertical: Bool
    let progress: Double

    var body: some View {
        let clamped = max(0.08, min(1.0, progress))
        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        Color.accentColor.opacity(0.65),
                        Color.cyan.opacity(0.95),
                        Color.accentColor.opacity(0.65)
                    ],
                    startPoint: isVertical ? .top : .leading,
                    endPoint: isVertical ? .bottom : .trailing
                )
            )
            .frame(
                width: isVertical ? 6 : max(28, 120 * clamped),
                height: isVertical ? max(28, 120 * clamped) : 6
            )
            .shadow(color: Color.accentColor.opacity(0.75), radius: 8, x: 0, y: 0)
            .padding(6)
    }
}

@MainActor
public final class EdgeIndicatorOverlay {
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    public init() {}

    public func show(
        edge: WindowsEdge,
        display: ScreenRect,
        cursorX: Double,
        cursorY: Double,
        progress: Double
    ) {
        hideWorkItem?.cancel()

        let isVertical = (edge == .left || edge == .right)
        let hosting = NSHostingView(rootView: EdgeGlowView(isVertical: isVertical, progress: progress))

        let panelW: CGFloat = isVertical ? 18 : 136
        let panelH: CGFloat = isVertical ? 136 : 18

        let primaryHeight = Double(CGDisplayBounds(CGMainDisplayID()).height)
        let cgX: Double
        let cgY: Double

        switch edge {
        case .right:
            cgX = display.maxX - Double(panelW)
            cgY = EdgeNavigator.clamp(cursorY - Double(panelH) / 2, min: display.minY + 4, max: display.maxY - Double(panelH) - 4)
        case .left:
            cgX = display.minX
            cgY = EdgeNavigator.clamp(cursorY - Double(panelH) / 2, min: display.minY + 4, max: display.maxY - Double(panelH) - 4)
        case .top:
            cgX = EdgeNavigator.clamp(cursorX - Double(panelW) / 2, min: display.minX + 4, max: display.maxX - Double(panelW) - 4)
            cgY = display.minY
        case .bottom:
            cgX = EdgeNavigator.clamp(cursorX - Double(panelW) / 2, min: display.minX + 4, max: display.maxX - Double(panelW) - 4)
            cgY = display.maxY - Double(panelH)
        }

        let appKitY = primaryHeight - cgY - Double(panelH)
        let frame = NSRect(x: cgX, y: appKitY, width: Double(panelW), height: Double(panelH))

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
            p.level = .screenSaver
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
            self?.hide()
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: workItem)
    }

    public func hide() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        panel?.orderOut(nil)
    }
}
