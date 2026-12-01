import AppKit
import Combine
import CoreGraphics
import Foundation
import UniversalControlKVMCore

@MainActor
public final class ArrangementDragModel: ObservableObject {
    @Published public var dragStartRect: ScreenRect?
    @Published public var livePreviewRect: ScreenRect?
    public init() {}
}

@MainActor
public final class AppState: ObservableObject {
    @Published public var availablePorts: [String] = []
    @Published public var selectedPort: String {
        didSet { UserDefaults.standard.set(selectedPort, forKey: Keys.selectedPort) }
    }
    @Published public var baudrate: Int {
        didSet { UserDefaults.standard.set(baudrate, forKey: Keys.baudrate) }
    }
    @Published public var swapCmdCtrl: Bool {
        didSet {
            UserDefaults.standard.set(swapCmdCtrl, forKey: Keys.swapCmdCtrl)
            interceptor.swapCmdCtrl = swapCmdCtrl
        }
    }
    @Published public var mouseSpeed: Double {
        didSet {
            UserDefaults.standard.set(mouseSpeed, forKey: Keys.mouseSpeed)
            interceptor.mouseSpeed = mouseSpeed
        }
    }
    @Published public var syncMacMouseSpeed: Bool {
        didSet {
            UserDefaults.standard.set(syncMacMouseSpeed, forKey: Keys.syncMacMouseSpeed)
            interceptor.syncMacMouseSpeed = syncMacMouseSpeed
        }
    }
    @Published public var autoSwitchEnglishOnWindows: Bool {
        didSet {
            UserDefaults.standard.set(autoSwitchEnglishOnWindows, forKey: Keys.autoSwitchEnglishOnWindows)
            if !autoSwitchEnglishOnWindows {
                inputSourceManager.restorePreviousSource()
            }
        }
    }
    @Published public var hideMacCursorOnWindows: Bool {
        didSet {
            UserDefaults.standard.set(hideMacCursorOnWindows, forKey: Keys.hideMacCursorOnWindows)
            if !hideMacCursorOnWindows {
                cursorHider.showCursor()
            }
        }
    }
    @Published public var pointerAcceleration: Bool {
        didSet {
            UserDefaults.standard.set(pointerAcceleration, forKey: Keys.pointerAcceleration)
            interceptor.pointerAcceleration = pointerAcceleration
        }
    }
    @Published public var scrollInvert: Bool {
        didSet {
            UserDefaults.standard.set(scrollInvert, forKey: Keys.scrollInvert)
            interceptor.scrollInvert = scrollInvert
        }
    }
    @Published public var hotkeyPreset: HotkeyPreset {
        didSet {
            UserDefaults.standard.set(hotkeyPreset.rawValue, forKey: Keys.hotkeyPreset)
            interceptor.hotkeyPreset = hotkeyPreset
        }
    }

    // Universal Control multi-display settings
    @Published public var universalControlEnabled: Bool {
        didSet {
            UserDefaults.standard.set(universalControlEnabled, forKey: Keys.universalControlEnabled)
            interceptor.universalControlEnabled = universalControlEnabled
        }
    }
    @Published public var windowsResolution: WindowsResolutionPreset {
        didSet {
            UserDefaults.standard.set(windowsResolution.rawValue, forKey: Keys.windowsResolution)
            let snapped = EdgeNavigator.snapWindowsRect(
                proposedX: windowsRect.minX,
                proposedY: windowsRect.minY,
                winWidth: windowsResolution.width,
                winHeight: windowsResolution.height,
                macDisplays: macDisplays
            )
            updateWindowsRect(snapped)
        }
    }
    @Published public private(set) var macDisplays: [ScreenRect] = []
    @Published public var windowsRect: ScreenRect
    @Published public var mouseMode: MouseTrackingMode {
        didSet {
            UserDefaults.standard.set(mouseMode.rawValue, forKey: Keys.mouseMode)
            interceptor.mouseMode = mouseMode
        }
    }
    @Published public var edgePushThreshold: Double {
        didSet {
            UserDefaults.standard.set(edgePushThreshold, forKey: Keys.edgePushThreshold)
            interceptor.edgePushThreshold = edgePushThreshold
        }
    }
    @Published public var autoConnect: Bool {
        didSet {
            UserDefaults.standard.set(autoConnect, forKey: Keys.autoConnect)
            if autoConnect {
                userDisconnectedManually = false
                attemptAutoConnectIfNeeded()
            }
        }
    }
    @Published public var showModeHUD: Bool {
        didSet { UserDefaults.standard.set(showModeHUD, forKey: Keys.showModeHUD) }
    }
    @Published public var fullSideCrossing: Bool {
        didSet {
            UserDefaults.standard.set(fullSideCrossing, forKey: Keys.fullSideCrossing)
            interceptor.fullSideCrossing = fullSideCrossing
        }
    }
    @Published public var smartClipboardPaste: Bool {
        didSet {
            UserDefaults.standard.set(smartClipboardPaste, forKey: Keys.smartClipboardPaste)
            interceptor.smartClipboardPasteEnabled = smartClipboardPaste
        }
    }

    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var isControllingWindows: Bool = false
    @Published public private(set) var isProbing: Bool = false
    @Published public private(set) var chipInfo: CH9329ChipInfo?
    @Published public private(set) var chipConfig: CH9329ChipConfig?
    @Published public private(set) var isHIDHelperConnected: Bool = false
    @Published public private(set) var hidHelperInfo: String?
    @Published public private(set) var hasAccessibilityPermission: Bool = false
    @Published public private(set) var hasInputMonitoringPermission: Bool = false
    @Published public private(set) var isEventTapActive: Bool = false
    @Published public private(set) var debugCursorText: String = "—"
    @Published public private(set) var isTypingClipboard: Bool = false
    @Published public private(set) var clipboardPreview: String = ""
    @Published public private(set) var clipboardIsASCII: Bool = true
    @Published public var statusMessage: String?
    @Published public var errorMessage: String?

    public let controller = CH9329Controller()
    public let interceptor: InputInterceptor
    public let arrangementDragModel = ArrangementDragModel()
    private let hudOverlay = HUDOverlay()
    private let edgeIndicator = EdgeIndicatorOverlay()
    private let inputSourceManager = InputSourceManager()
    private let cursorHider = MacCursorHider()
    private let clipboardManager = ClipboardManager()

    public var onStatusUpdate: ((_ isConnected: Bool, _ isControllingWindows: Bool) -> Void)?

    private var permissionTimer: Timer?
    private var autoConnectTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var userDisconnectedManually: Bool = false
    private var lastHIDHelperSeenTime: Date?

    private enum Keys {
        static let selectedPort = "UniversalControlKVM.selectedPort"
        static let baudrate = "UniversalControlKVM.baudrate"
        static let swapCmdCtrl = "UniversalControlKVM.swapCmdCtrl"
        static let mouseSpeed = "UniversalControlKVM.mouseSpeed"
        static let syncMacMouseSpeed = "UniversalControlKVM.syncMacMouseSpeed"
        static let autoSwitchEnglishOnWindows = "UniversalControlKVM.autoSwitchEnglishOnWindows"
        static let hideMacCursorOnWindows = "UniversalControlKVM.hideMacCursorOnWindows"
        static let pointerAcceleration = "UniversalControlKVM.pointerAcceleration"
        static let scrollInvert = "UniversalControlKVM.scrollInvert"
        static let hotkeyPreset = "UniversalControlKVM.hotkeyPreset"
        static let universalControlEnabled = "UniversalControlKVM.universalControlEnabled"
        static let windowsResolution = "UniversalControlKVM.windowsResolution"
        static let windowsOriginX = "UniversalControlKVM.windowsOriginX"
        static let windowsOriginY = "UniversalControlKVM.windowsOriginY"
        static let mouseMode = "UniversalControlKVM.mouseMode"
        static let edgePushThreshold = "UniversalControlKVM.edgePushThreshold"
        static let autoConnect = "UniversalControlKVM.autoConnect"
        static let showModeHUD = "UniversalControlKVM.showModeHUD"
        static let fullSideCrossing = "UniversalControlKVM.fullSideCrossing"
        static let smartClipboardPaste = "UniversalControlKVM.smartClipboardPaste"
    }

    public init() {
        let defaults = UserDefaults.standard
        let savedPort = defaults.string(forKey: Keys.selectedPort) ?? ""
        let savedBaud = defaults.integer(forKey: Keys.baudrate)
        let savedSpeed = defaults.object(forKey: Keys.mouseSpeed) as? Double ?? 1.5
        let savedSyncMacSpeed = defaults.object(forKey: Keys.syncMacMouseSpeed) as? Bool ?? true
        let savedSwitchEnglish = defaults.object(forKey: Keys.autoSwitchEnglishOnWindows) as? Bool ?? true
        let savedHideCursor = defaults.object(forKey: Keys.hideMacCursorOnWindows) as? Bool ?? true
        let savedAccel = defaults.object(forKey: Keys.pointerAcceleration) as? Bool ?? true
        let savedHotkey = HotkeyPreset(rawValue: defaults.string(forKey: Keys.hotkeyPreset) ?? "") ?? .ctrlOptW
        let savedUniversal = defaults.object(forKey: Keys.universalControlEnabled) as? Bool ?? true
        let savedRes = WindowsResolutionPreset(rawValue: defaults.string(forKey: Keys.windowsResolution) ?? "") ?? .hd1080
        let savedMouseMode = MouseTrackingMode(rawValue: defaults.string(forKey: Keys.mouseMode) ?? "") ?? .universalAbsolute
        let savedPushThreshold = defaults.object(forKey: Keys.edgePushThreshold) as? Double ?? 0.0
        let savedAutoConnect = defaults.object(forKey: Keys.autoConnect) as? Bool ?? true
        let savedShowHUD = defaults.object(forKey: Keys.showModeHUD) as? Bool ?? false
        let savedFullSide = defaults.object(forKey: Keys.fullSideCrossing) as? Bool ?? true
        let savedSmartClipboard = defaults.object(forKey: Keys.smartClipboardPaste) as? Bool ?? true

        let initialDisplays = Self.fetchMacDisplays()
        let initialWinRect: ScreenRect
        if let savedX = defaults.object(forKey: Keys.windowsOriginX) as? Double,
           let savedY = defaults.object(forKey: Keys.windowsOriginY) as? Double {
            initialWinRect = EdgeNavigator.snapWindowsRect(
                proposedX: savedX,
                proposedY: savedY,
                winWidth: savedRes.width,
                winHeight: savedRes.height,
                macDisplays: initialDisplays
            )
        } else {
            initialWinRect = EdgeNavigator.presetWindowsRect(
                edge: .right,
                winWidth: savedRes.width,
                winHeight: savedRes.height,
                macDisplays: initialDisplays
            )
        }

        self.selectedPort = savedPort
        self.baudrate = savedBaud > 0 ? savedBaud : 9600
        self.swapCmdCtrl = defaults.bool(forKey: Keys.swapCmdCtrl)
        self.mouseSpeed = savedSpeed
        self.syncMacMouseSpeed = savedSyncMacSpeed
        self.autoSwitchEnglishOnWindows = savedSwitchEnglish
        self.hideMacCursorOnWindows = savedHideCursor
        self.pointerAcceleration = savedAccel
        self.scrollInvert = defaults.bool(forKey: Keys.scrollInvert)
        self.hotkeyPreset = savedHotkey
        self.universalControlEnabled = savedUniversal
        self.windowsResolution = savedRes
        self.macDisplays = initialDisplays
        self.windowsRect = initialWinRect
        self.mouseMode = savedMouseMode
        self.edgePushThreshold = savedPushThreshold
        self.autoConnect = savedAutoConnect
        self.showModeHUD = savedShowHUD
        self.fullSideCrossing = savedFullSide
        self.smartClipboardPaste = savedSmartClipboard

        self.interceptor = InputInterceptor(controller: controller)
        self.interceptor.hotkeyPreset = savedHotkey
        self.interceptor.swapCmdCtrl = self.swapCmdCtrl
        self.interceptor.mouseSpeed = savedSpeed
        self.interceptor.syncMacMouseSpeed = savedSyncMacSpeed
        self.interceptor.pointerAcceleration = savedAccel
        self.interceptor.scrollInvert = self.scrollInvert
        self.interceptor.universalControlEnabled = savedUniversal
        self.interceptor.fullSideCrossing = savedFullSide
        self.interceptor.smartClipboardPasteEnabled = savedSmartClipboard
        self.interceptor.cachedMacDisplays = initialDisplays
        self.interceptor.windowsRect = initialWinRect
        self.interceptor.mouseMode = savedMouseMode
        self.interceptor.edgePushThreshold = savedPushThreshold

        self.interceptor.canActivate = { [weak self] in
            self?.isConnected ?? false
        }

        self.controller.onTypingStateChanged = { [weak self] typing in
            Task { @MainActor [weak self] in
                self?.isTypingClipboard = typing
            }
        }

        self.controller.onHIDHelperDetected = { [weak self] info in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.isHIDHelperConnected = true
                self.hidHelperInfo = info.isEmpty ? nil : info
                self.lastHIDHelperSeenTime = Date()
            }
        }

        self.controller.onHIDClipboardReceived = { [weak self] text in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.clipboardManager.applyFromWindows(text)
                self.refreshClipboardPreview()
                self.statusMessage = "Received \(text.count) chars from Windows via CH9329 HID."
            }
        }

        self.interceptor.onRequestSmartPaste = { [weak self] in
            self?.handleSmartPaste() ?? false
        }

        self.interceptor.onRequestForcePaste = { [weak self] in
            self?.pasteClipboardToWindows()
        }

        self.interceptor.onWindowsCopyOrCut = { [weak self] in
            self?.clipboardManager.markWindowsClipboardOwned()
        }

        self.interceptor.onModeChanged = { [weak self] active in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.isControllingWindows = active
                self.edgeIndicator.hide()

                if active {
                    self.clipboardManager.pollMacClipboardChange()
                    self.refreshClipboardPreview()
                    if self.isHIDHelperConnected {
                        if self.smartClipboardPaste,
                           self.clipboardManager.hasFreshMacClipboard,
                           let text = self.clipboardManager.currentText() {
                            self.clipboardManager.consumeFreshClipboard()
                            self.sendClipboardViaHID(text)
                        }
                    } else {
                        self.controller.sendHIDHello()
                    }
                    if self.autoSwitchEnglishOnWindows {
                        self.inputSourceManager.switchToEnglish()
                    }
                    if self.hideMacCursorOnWindows {
                        self.cursorHider.hideCursor(
                            nearCGPoint: self.interceptor.lastParkedCGPoint ?? CGPoint(x: 10, y: 10)
                        )
                    }
                } else {
                    self.controller.cancelTyping()
                    self.cursorHider.showCursor()
                    self.inputSourceManager.restorePreviousSource()
                }

                let subtitle: String
                if active {
                    if self.universalControlEnabled && self.mouseMode == .universalAbsolute {
                        subtitle = "Move back across the edge or press \(self.hotkeyPreset.label) to return"
                    } else {
                        subtitle = "Press \(self.hotkeyPreset.label) or ⌃⌥Esc to return to macOS"
                    }
                } else {
                    if self.universalControlEnabled {
                        subtitle = "Move cursor across the glowing edge to control Windows"
                    } else {
                        subtitle = "Press \(self.hotkeyPreset.label) to control Windows"
                    }
                }
                if self.showModeHUD {
                    self.hudOverlay.show(isWindowsMode: active, subtitle: subtitle)
                }
                self.onStatusUpdate?(self.isConnected, active)
            }
        }

        self.interceptor.onEdgePushProgress = { [weak self] edge, display, cursorX, cursorY, progress in
            Task { @MainActor [weak self] in
                self?.edgeIndicator.show(
                    edge: edge,
                    display: display,
                    cursorX: cursorX,
                    cursorY: cursorY,
                    progress: progress
                )
            }
        }

        self.interceptor.onEdgePushEnd = { [weak self] in
            Task { @MainActor [weak self] in
                self?.edgeIndicator.hide()
            }
        }

        self.interceptor.onTapFailed = { [weak self] msg in
            Task { @MainActor [weak self] in
                self?.errorMessage = msg
            }
        }

        self.interceptor.onCursorDebug = { [weak self] x, y in
            Task { @MainActor [weak self] in
                self?.debugCursorText = "(\(x), \(y))"
            }
        }

        self.controller.onWriteError = { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if self.isConnected {
                    self.errorMessage = error.localizedDescription
                }
            }
        }

        self.screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshDisplays()
            }
        }

        refreshPorts()
        recheckPermissions()
        startPermissionPolling()
        startAutoConnectLoop()
        attemptAutoConnectIfNeeded()
    }

    private static func fetchMacDisplays() -> [ScreenRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return []
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else {
            return []
        }

        var nameByID: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                nameByID[CGDirectDisplayID(num.uint32Value)] = screen.localizedName
            }
        }

        let mainID = CGMainDisplayID()
        return ids.prefix(Int(count)).enumerated().map { idx, id in
            let b = CGDisplayBounds(id)
            let fallbackName = id == mainID ? "Main Display" : "Display \(idx + 1)"
            return ScreenRect(
                minX: Double(b.origin.x),
                minY: Double(b.origin.y),
                width: Double(b.width),
                height: Double(b.height),
                name: nameByID[id] ?? fallbackName,
                isMain: id == mainID
            )
        }
    }

    public func refreshDisplays() {
        let displays = Self.fetchMacDisplays()
        macDisplays = displays
        interceptor.cachedMacDisplays = displays
        let snapped = EdgeNavigator.snapWindowsRect(
            proposedX: windowsRect.minX,
            proposedY: windowsRect.minY,
            winWidth: windowsResolution.width,
            winHeight: windowsResolution.height,
            macDisplays: displays
        )
        updateWindowsRect(snapped)
    }

    public func updateWindowsRect(_ rect: ScreenRect) {
        windowsRect = rect
        interceptor.windowsRect = rect
        UserDefaults.standard.set(rect.minX, forKey: Keys.windowsOriginX)
        UserDefaults.standard.set(rect.minY, forKey: Keys.windowsOriginY)
    }

    public func snapWindows(to edge: WindowsEdge) {
        let snapped = EdgeNavigator.presetWindowsRect(
            edge: edge,
            winWidth: windowsResolution.width,
            winHeight: windowsResolution.height,
            macDisplays: macDisplays
        )
        updateWindowsRect(snapped)
    }

    public func refreshPorts() {
        let ports = SerialPort.listPorts()
        availablePorts = ports
        if selectedPort.isEmpty || !ports.contains(selectedPort) {
            selectedPort = ports.first ?? ""
        }
    }

    public func recheckPermissions() {
        let axGranted = InputInterceptor.isAccessibilityGranted()
        let inputGranted = InputInterceptor.isInputMonitoringGranted()
        hasAccessibilityPermission = axGranted
        hasInputMonitoringPermission = inputGranted

        // Always attempt to start CGEventTap even if AXIsProcessTrusted() lags behind macOS 27 Device Control toggle
        _ = interceptor.start()
        isEventTapActive = interceptor.isRunning

        if isEventTapActive {
            if errorMessage?.contains("CGEventTap") == true {
                errorMessage = nil
            }
            if axGranted && inputGranted {
                permissionTimer?.invalidate()
                permissionTimer = nil
            }
        } else {
            startPermissionPolling()
        }
    }

    public func relaunchApp() {
        let bundlePath = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.4; open \"\(bundlePath)\""]
        try? task.run()
        NSApp.terminate(nil)
    }

    private func startPermissionPolling() {
        guard !(hasAccessibilityPermission && hasInputMonitoringPermission && isEventTapActive) else { return }
        if permissionTimer?.isValid == true { return }
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.recheckPermissions()
            }
        }
    }

    private func startAutoConnectLoop() {
        autoConnectTimer?.invalidate()
        autoConnectTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.attemptAutoConnectIfNeeded()
            }
        }
    }

    private func attemptAutoConnectIfNeeded() {
        guard autoConnect, !userDisconnectedManually, !isConnected, !isProbing else { return }
        refreshPorts()
        let usbPorts = availablePorts.filter {
            let lower = $0.lowercased()
            return lower.contains("usbserial") || lower.contains("wchusbserial") || lower.contains("usbmodem")
        }
        guard !usbPorts.isEmpty else { return }
        if !usbPorts.contains(selectedPort), let firstUSB = usbPorts.first {
            selectedPort = firstUSB
        }
        connect()
    }

    public func connect() {
        userDisconnectedManually = false
        errorMessage = nil
        statusMessage = nil

        guard !selectedPort.isEmpty else {
            errorMessage = "No USB serial port found."
            return
        }

        recheckPermissions()

        do {
            let info = try controller.connect(port: selectedPort, baudrate: baudrate)
            chipInfo = info
            chipConfig = controller.chipConfig
            isConnected = true
            if let info = info {
                let usbState = info.usbConnected ? "USB connected to Windows" : "Windows USB not detected"
                let modeText = chipConfig.map { " • \($0.modeLabel)" } ?? ""
                statusMessage = "CH9329 \(info.versionString) • \(usbState)\(modeText)"
            } else {
                statusMessage = "Opened \(selectedPort) (\(baudrate) bps) — GetInfo not supported (HID still active)"
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self = self, self.isConnected else { return }
                self.controller.sendHIDHello()
            }
            onStatusUpdate?(isConnected, isControllingWindows)
        } catch {
            isConnected = false
            chipInfo = nil
            chipConfig = nil
            isHIDHelperConnected = false
            hidHelperInfo = nil
            errorMessage = error.localizedDescription
            onStatusUpdate?(false, false)
        }
    }

    public func disconnect() {
        userDisconnectedManually = true
        interceptor.setControllingWindows(false)
        cursorHider.showCursor()
        inputSourceManager.restorePreviousSource()
        controller.disconnect()
        isConnected = false
        isControllingWindows = false
        chipInfo = nil
        chipConfig = nil
        isHIDHelperConnected = false
        hidHelperInfo = nil
        lastHIDHelperSeenTime = nil
        statusMessage = "Disconnected"
        onStatusUpdate?(false, false)
    }

    public func autoDetect() {
        guard !isProbing else { return }
        userDisconnectedManually = false
        errorMessage = nil
        statusMessage = "Probing CH9329 ports..."
        isProbing = true

        if isConnected {
            disconnect()
        }

        refreshPorts()
        let ports = availablePorts
        if ports.isEmpty {
            isProbing = false
            errorMessage = "No /dev/cu.* serial ports available."
            statusMessage = nil
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var found: (port: String, baudrate: Int, info: CH9329ChipInfo)?
            for port in ports {
                if let result = CH9329Controller.probe(port: port, baudrates: [9600, 115200]) {
                    found = (port, result.baudrate, result.info)
                    break
                }
            }

            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.isProbing = false
                if let found = found {
                    self.selectedPort = found.port
                    self.baudrate = found.baudrate
                    self.connect()
                } else {
                    self.statusMessage = nil
                    self.errorMessage = "No CH9329 response found. Verify the CH340 end is plugged into your Mac or select a port manually."
                }
            }
        }
    }

    public func toggleWindowsMode() {
        guard isConnected else {
            errorMessage = "Connect a serial port before switching to Windows."
            return
        }
        recheckPermissions()
        guard isEventTapActive || hasAccessibilityPermission else {
            InputInterceptor.promptAccessibility()
            errorMessage = "Accessibility permission is required to intercept keyboard and mouse input."
            return
        }
        interceptor.setControllingWindows(!isControllingWindows)
    }

    public func openAccessibilitySettings() {
        InputInterceptor.requestAllPermissions()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func openInputMonitoringSettings() {
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    public func sendWinR() {
        guard isConnected else { return }
        controller.sendWinR()
    }

    public func sendWinL() {
        guard isConnected else { return }
        controller.sendWinL()
    }

    public func sendCtrlAltDel() {
        guard isConnected else { return }
        controller.sendCtrlAltDel()
    }

    public func releaseAllKeys() {
        guard isConnected else { return }
        controller.releaseAll()
    }

    public func refreshClipboardPreview() {
        guard let raw = clipboardManager.currentText() else {
            clipboardPreview = ""
            clipboardIsASCII = true
            return
        }
        clipboardIsASCII = KeyMap.isPureASCII(raw)
        let singleLine = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if singleLine.count > 44 {
            clipboardPreview = String(singleLine.prefix(44)) + "…"
        } else {
            clipboardPreview = singleLine
        }
    }

    private func handleSmartPaste() -> Bool {
        if isHIDHelperConnected {
            return false
        }
        clipboardManager.pollMacClipboardChange()
        refreshClipboardPreview()
        guard clipboardManager.hasFreshMacClipboard,
              let text = clipboardManager.currentText() else {
            return false
        }
        guard KeyMap.isPureASCII(text) else {
            statusMessage = "Unicode clipboard detected — use 'Sync Unicode' in the menu bar."
            return false
        }
        clipboardManager.consumeFreshClipboard()
        typeTextToWindows(text)
        return true
    }

    public func pasteClipboardToWindows() {
        guard isConnected else {
            errorMessage = "Connect a serial port before pasting to Windows."
            return
        }
        clipboardManager.pollMacClipboardChange()
        refreshClipboardPreview()
        guard let text = clipboardManager.currentText() else {
            statusMessage = "Mac clipboard has no text to type."
            return
        }
        guard KeyMap.isPureASCII(text) else {
            statusMessage = "Clipboard contains Unicode text — use 'Sync Unicode' in the menu bar."
            return
        }
        clipboardManager.consumeFreshClipboard()
        typeTextToWindows(text)
    }

    private func typeTextToWindows(_ text: String) {
        errorMessage = nil
        statusMessage = "Typing \(text.count) chars to Windows…"
        controller.typeText(text) { [weak self] completed, typed, total in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if completed {
                    self.statusMessage = "Typed \(typed) chars to Windows."
                } else {
                    self.statusMessage = "Typing stopped (\(typed)/\(total) chars)."
                }
            }
        }
    }

    public func syncUnicodeClipboardToWindows() {
        guard isConnected else {
            errorMessage = "Connect a serial port before syncing clipboard."
            return
        }
        clipboardManager.pollMacClipboardChange()
        refreshClipboardPreview()
        guard let text = clipboardManager.currentText() else {
            statusMessage = "Mac clipboard has no text to sync."
            return
        }
        clipboardManager.consumeFreshClipboard()
        errorMessage = nil
        statusMessage = "Syncing UTF-8 clipboard to Windows via PowerShell…"
        controller.syncUnicodeClipboardToWindows(text) { [weak self] completed in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.statusMessage = completed
                    ? "Windows clipboard updated (press Ctrl+V on Windows)."
                    : "Unicode clipboard sync cancelled."
            }
        }
    }

    public func stopClipboardTyping() {
        controller.cancelTyping()
    }

    public func sendClipboardViaHID(_ overrideText: String? = nil) {
        guard isConnected else {
            errorMessage = "Connect a serial port before sending clipboard via HID."
            return
        }
        let text: String
        if let overrideText = overrideText, !overrideText.isEmpty {
            text = overrideText
        } else {
            clipboardManager.pollMacClipboardChange()
            refreshClipboardPreview()
            guard let current = clipboardManager.currentText() else {
                statusMessage = "Mac clipboard has no text to send."
                return
            }
            clipboardManager.consumeFreshClipboard()
            text = current
        }

        errorMessage = nil
        statusMessage = "Sending \(text.utf8.count) bytes to Windows via CH9329 Custom HID…"
        controller.sendHIDClipboardText(text) { [weak self] completed, byteCount in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.statusMessage = completed
                    ? "Synced \(byteCount) bytes to Windows clipboard via HID."
                    : "HID clipboard transfer cancelled."
            }
        }
    }

    public func pingHIDHelper() {
        guard isConnected else {
            errorMessage = "Connect a serial port before pinging Windows HID Helper."
            return
        }
        errorMessage = nil
        statusMessage = "Pinging Windows HID Helper over CH9329…"
        controller.sendHIDHello()
    }

    public func revealWindowsHelperInFinder() {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("WindowsHelper/UniversalControlKVM-HIDHelper.ps1"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("WindowsHelper/UniversalControlKVM-HIDHelper.ps1"),
            Bundle.main.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("WindowsHelper/UniversalControlKVM-HIDHelper.ps1")
        ]
        for case let url? in candidates {
            if FileManager.default.fileExists(atPath: url.path) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
                return
            }
        }
        errorMessage = "Could not locate WindowsHelper/UniversalControlKVM-HIDHelper.ps1."
    }

    public func shutdown() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        autoConnectTimer?.invalidate()
        autoConnectTimer = nil
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        edgeIndicator.hide()
        cursorHider.showCursor()
        inputSourceManager.restorePreviousSource()
        interceptor.stop()
        isEventTapActive = false
        controller.disconnect()
    }
}
