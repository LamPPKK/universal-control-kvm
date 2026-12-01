import AppKit
import CoreGraphics

@MainActor
public final class MacCursorHider {
    private var shieldWindow: NSWindow?
    private var previousApp: NSRunningApplication?
    private var isHidden: Bool = false

    public init() {}

    public func hideCursor(nearCGPoint point: CGPoint) {
        guard !isHidden else { return }

        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = front
        }

        let primaryHeight = Double(CGDisplayBounds(CGMainDisplayID()).height)
        let size: CGFloat = 6.0
        let appKitX = Double(point.x) - Double(size) / 2.0
        let appKitY = primaryHeight - Double(point.y) - Double(size) / 2.0
        let frame = NSRect(x: appKitX, y: appKitY, width: Double(size), height: Double(size))

        let window: NSWindow
        if let existing = shieldWindow {
            window = existing
        } else {
            let w = NSWindow(
                contentRect: frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.level = .screenSaver
            w.ignoresMouseEvents = false
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            shieldWindow = w
            window = w
        }

        window.setFrame(frame, display: false)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        NSCursor.hide()
        isHidden = true
    }

    public func showCursor() {
        guard isHidden else { return }
        isHidden = false

        NSCursor.unhide()
        shieldWindow?.orderOut(nil)

        if let prev = previousApp {
            prev.activate(options: [])
            previousApp = nil
        }
    }
}
