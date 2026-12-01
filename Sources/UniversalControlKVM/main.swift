import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let appState = AppState()
    private var outsideClickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon(isConnected: appState.isConnected, isControllingWindows: appState.isControllingWindows)

        if let button = statusItem.button {
            button.action = #selector(togglePopover(_:))
            button.target = self
        }

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 416, height: 640)
        popover.contentViewController = NSHostingController(rootView: PopoverView(state: appState))
        self.popover = popover

        appState.onStatusUpdate = { [weak self] connected, controllingWindows in
            self?.updateStatusIcon(isConnected: connected, isControllingWindows: controllingWindows)
        }

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.popover.isShown else { return }
            self.popover.performClose(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        appState.shutdown()
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            appState.refreshPorts()
            appState.refreshDisplays()
            appState.recheckPermissions()
            appState.refreshClipboardPreview()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func updateStatusIcon(isConnected: Bool, isControllingWindows: Bool) {
        guard let button = statusItem.button else { return }
        let symbolName: String
        let title: String

        if isControllingWindows {
            symbolName = "desktopcomputer"
            title = " WIN"
        } else if isConnected {
            symbolName = "display.2"
            title = " MAC"
        } else {
            symbolName = "display.2"
            title = ""
        }

        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Universal Control KVM")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeft
        button.title = title
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
