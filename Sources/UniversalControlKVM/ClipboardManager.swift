import AppKit
import Foundation

@MainActor
public final class ClipboardManager {
    private var lastSeenChangeCount: Int
    public private(set) var hasFreshMacClipboard: Bool = false

    public init() {
        self.lastSeenChangeCount = NSPasteboard.general.changeCount
    }

    /// Checks whether macOS pasteboard changed since last inspection.
    /// Call this right before switching from Mac -> Windows so any new Mac copy is queued for Smart Paste.
    public func pollMacClipboardChange() {
        let currentCount = NSPasteboard.general.changeCount
        guard currentCount != lastSeenChangeCount else { return }
        lastSeenChangeCount = currentCount
        if let text = currentText(), !text.isEmpty {
            hasFreshMacClipboard = true
        } else {
            hasFreshMacClipboard = false
        }
    }

    public func currentText() -> String? {
        guard let str = NSPasteboard.general.string(forType: .string), !str.isEmpty else {
            return nil
        }
        return str
    }

    public func consumeFreshClipboard() {
        hasFreshMacClipboard = false
        lastSeenChangeCount = NSPasteboard.general.changeCount
    }

    public func markWindowsClipboardOwned() {
        hasFreshMacClipboard = false
    }
}
