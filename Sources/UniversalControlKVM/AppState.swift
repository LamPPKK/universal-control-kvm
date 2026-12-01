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
        didSet {
            UserDefaults.standard.set(selectedPort, forKey: Keys.selectedPort)
            persistActiveProfile()
        }
    }
    @Published public var baudrate: Int {
        didSet {
            UserDefaults.standard.set(baudrate, forKey: Keys.baudrate)
            persistActiveProfile()
        }
    }
    @Published public var swapCmdCtrl: Bool {
        didSet {
            UserDefaults.standard.set(swapCmdCtrl, forKey: Keys.swapCmdCtrl)
            interceptor.swapCmdCtrl = swapCmdCtrl
            persistActiveProfile()
        }
    }
    @Published public var mouseSpeed: Double {
        didSet {
            UserDefaults.standard.set(mouseSpeed, forKey: Keys.mouseSpeed)
            interceptor.mouseSpeed = mouseSpeed
            persistActiveProfile()
        }
    }
    @Published public var syncMacMouseSpeed: Bool {
        didSet {
            UserDefaults.standard.set(syncMacMouseSpeed, forKey: Keys.syncMacMouseSpeed)
            interceptor.syncMacMouseSpeed = syncMacMouseSpeed
            persistActiveProfile()
        }
    }
    @Published public var autoSwitchEnglishOnWindows: Bool {
        didSet {
            UserDefaults.standard.set(autoSwitchEnglishOnWindows, forKey: Keys.autoSwitchEnglishOnWindows)
            if !autoSwitchEnglishOnWindows {
                inputSourceManager.restorePreviousSource()
            }
            persistActiveProfile()
        }
    }
    @Published public var hideMacCursorOnWindows: Bool {
        didSet {
            UserDefaults.standard.set(hideMacCursorOnWindows, forKey: Keys.hideMacCursorOnWindows)
            if !hideMacCursorOnWindows {
                cursorHider.showCursor()
            }
            persistActiveProfile()
        }
    }
    @Published public var pointerAcceleration: Bool {
        didSet {
            UserDefaults.standard.set(pointerAcceleration, forKey: Keys.pointerAcceleration)
            interceptor.pointerAcceleration = pointerAcceleration
            persistActiveProfile()
        }
    }
    @Published public var trackpadScrollInvert: Bool {
        didSet {
            UserDefaults.standard.set(trackpadScrollInvert, forKey: Keys.trackpadScrollInvert)
            interceptor.trackpadScrollInvert = trackpadScrollInvert
            persistActiveProfile()
        }
    }
    @Published public var mouseScrollInvert: Bool {
        didSet {
            UserDefaults.standard.set(mouseScrollInvert, forKey: Keys.mouseScrollInvert)
            interceptor.mouseScrollInvert = mouseScrollInvert
            persistActiveProfile()
        }
    }
    @Published public var hotkeyPreset: HotkeyPreset {
        didSet {
            UserDefaults.standard.set(hotkeyPreset.rawValue, forKey: Keys.hotkeyPreset)
            interceptor.hotkeyPreset = hotkeyPreset
            persistActiveProfile()
        }
    }

    // Universal Control multi-display settings
    @Published public var universalControlEnabled: Bool {
        didSet {
            UserDefaults.standard.set(universalControlEnabled, forKey: Keys.universalControlEnabled)
            interceptor.universalControlEnabled = universalControlEnabled
            persistActiveProfile()
        }
    }
    @Published public var windowsResolution: WindowsResolutionPreset {
        didSet {
            UserDefaults.standard.set(windowsResolution.rawValue, forKey: Keys.windowsResolution)
            if !isApplyingProfile {
                windowsTopology = nil
                isWindowsTopologyAutoDetected = false
                let presetTopo = windowsResolution.defaultTopology
                interceptor.windowsTopology = presetTopo
                let snapped = EdgeNavigator.snapWindowsRect(
                    proposedX: windowsRect.minX,
                    proposedY: windowsRect.minY,
                    winWidth: Double(presetTopo.virtualWidth),
                    winHeight: Double(presetTopo.virtualHeight),
                    macDisplays: macDisplays
                )
                updateWindowsRect(snapped)
            }
        }
    }
    @Published public private(set) var macDisplays: [ScreenRect] = []
    @Published public var windowsRect: ScreenRect
    @Published public var windowsTopology: WindowsDisplayTopology?
    @Published public private(set) var isWindowsTopologyAutoDetected: Bool = false

    public var effectiveWindowsTopology: WindowsDisplayTopology {
        windowsTopology ?? windowsResolution.defaultTopology
    }
    @Published public var mouseMode: MouseTrackingMode {
        didSet {
            UserDefaults.standard.set(mouseMode.rawValue, forKey: Keys.mouseMode)
            interceptor.mouseMode = mouseMode
            persistActiveProfile()
        }
    }
    @Published public var edgePushThreshold: Double {
        didSet {
            UserDefaults.standard.set(edgePushThreshold, forKey: Keys.edgePushThreshold)
            interceptor.edgePushThreshold = edgePushThreshold
            persistActiveProfile()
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
        didSet {
            UserDefaults.standard.set(showModeHUD, forKey: Keys.showModeHUD)
            persistActiveProfile()
        }
    }
    @Published public var fullSideCrossing: Bool {
        didSet {
            UserDefaults.standard.set(fullSideCrossing, forKey: Keys.fullSideCrossing)
            interceptor.fullSideCrossing = fullSideCrossing
            persistActiveProfile()
        }
    }
    @Published public var smartClipboardPaste: Bool {
        didSet {
            UserDefaults.standard.set(smartClipboardPaste, forKey: Keys.smartClipboardPaste)
            interceptor.smartClipboardPasteEnabled = smartClipboardPaste
            persistActiveProfile()
        }
    }

    // Per-machine profiles
    @Published public private(set) var profiles: [MachineProfile] = []
    @Published public var activeProfileID: String = "" {
        didSet {
            if !isApplyingProfile {
                selectProfile(id: activeProfileID)
            }
        }
    }
    @Published public var isEditingProfileName: Bool = false
    @Published public var draftProfileName: String = ""
    private var isApplyingProfile: Bool = false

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
        static let trackpadScrollInvert = "UniversalControlKVM.trackpadScrollInvert"
        static let mouseScrollInvert = "UniversalControlKVM.mouseScrollInvert"
        static let machineProfiles = "UniversalControlKVM.machineProfiles"
        static let activeProfileID = "UniversalControlKVM.activeProfileID"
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
        let legacyScrollInvert = defaults.bool(forKey: Keys.scrollInvert)
        let savedTrackpadScroll = defaults.object(forKey: Keys.trackpadScrollInvert) as? Bool ?? legacyScrollInvert
        let savedMouseScroll = defaults.object(forKey: Keys.mouseScrollInvert) as? Bool ?? legacyScrollInvert
        let savedHotkey = HotkeyPreset(rawValue: defaults.string(forKey: Keys.hotkeyPreset) ?? "") ?? .ctrlOptW
        let savedUniversal = defaults.object(forKey: Keys.universalControlEnabled) as? Bool ?? true
        let savedRes = WindowsResolutionPreset(rawValue: defaults.string(forKey: Keys.windowsResolution) ?? "") ?? .hd1080
        let savedMouseMode = MouseTrackingMode(rawValue: defaults.string(forKey: Keys.mouseMode) ?? "") ?? .universalAbsolute
        let savedPushThreshold = defaults.object(forKey: Keys.edgePushThreshold) as? Double ?? 0.0
        let savedAutoConnect = defaults.object(forKey: Keys.autoConnect) as? Bool ?? true
        let savedShowHUD = defaults.object(forKey: Keys.showModeHUD) as? Bool ?? false
        let savedFullSide = defaults.object(forKey: Keys.fullSideCrossing) as? Bool ?? true
        let savedSmartClipboard = defaults.object(forKey: Keys.smartClipboardPaste) as? Bool ?? true
        let savedSwapCmdCtrl = defaults.bool(forKey: Keys.swapCmdCtrl)
        let savedOriginX = defaults.object(forKey: Keys.windowsOriginX) as? Double
        let savedOriginY = defaults.object(forKey: Keys.windowsOriginY) as? Double

        var loadedProfiles: [MachineProfile]
        if let rawData = defaults.data(forKey: Keys.machineProfiles),
           let decoded = MachineProfileCodec.decode(rawData),
           !decoded.isEmpty {
            loadedProfiles = decoded
        } else {
            loadedProfiles = [
                MachineProfile(
                    name: "Default Windows PC",
                    selectedPort: savedPort,
                    baudrate: savedBaud > 0 ? savedBaud : 9600,
                    swapCmdCtrl: savedSwapCmdCtrl,
                    mouseSpeed: savedSpeed,
                    syncMacMouseSpeed: savedSyncMacSpeed,
                    autoSwitchEnglishOnWindows: savedSwitchEnglish,
                    hideMacCursorOnWindows: savedHideCursor,
                    pointerAcceleration: savedAccel,
                    trackpadScrollInvert: savedTrackpadScroll,
                    mouseScrollInvert: savedMouseScroll,
                    hotkeyPresetRaw: savedHotkey.rawValue,
                    universalControlEnabled: savedUniversal,
                    windowsResolutionRaw: savedRes.rawValue,
                    windowsOriginX: savedOriginX,
                    windowsOriginY: savedOriginY,
                    mouseModeRaw: savedMouseMode.rawValue,
                    edgePushThreshold: savedPushThreshold,
                    showModeHUD: savedShowHUD,
                    fullSideCrossing: savedFullSide,
                    smartClipboardPaste: savedSmartClipboard
                )
            ]
        }

        let desiredProfileID = defaults.string(forKey: Keys.activeProfileID) ?? ""
        let activeProfile = loadedProfiles.first(where: { $0.id == desiredProfileID }) ?? loadedProfiles[0]
        let activeRes = WindowsResolutionPreset(rawValue: activeProfile.windowsResolutionRaw) ?? .hd1080
        let activeTopo = activeProfile.windowsTopology ?? activeRes.defaultTopology
        let activeHotkey = HotkeyPreset(rawValue: activeProfile.hotkeyPresetRaw) ?? .ctrlOptW
        let activeMouseMode = MouseTrackingMode(rawValue: activeProfile.mouseModeRaw) ?? .universalAbsolute

        let initialDisplays = Self.fetchMacDisplays()
        let initialWinRect: ScreenRect
        if let savedX = activeProfile.windowsOriginX,
           let savedY = activeProfile.windowsOriginY {
            initialWinRect = EdgeNavigator.snapWindowsRect(
                proposedX: savedX,
                proposedY: savedY,
                winWidth: Double(activeTopo.virtualWidth),
                winHeight: Double(activeTopo.virtualHeight),
                macDisplays: initialDisplays
            )
        } else {
            initialWinRect = EdgeNavigator.presetWindowsRect(
                edge: .right,
                winWidth: Double(activeTopo.virtualWidth),
                winHeight: Double(activeTopo.virtualHeight),
                macDisplays: initialDisplays
            )
        }

        self.selectedPort = activeProfile.selectedPort
        self.baudrate = activeProfile.baudrate > 0 ? activeProfile.baudrate : 9600
        self.swapCmdCtrl = activeProfile.swapCmdCtrl
        self.mouseSpeed = activeProfile.mouseSpeed
        self.syncMacMouseSpeed = activeProfile.syncMacMouseSpeed
        self.autoSwitchEnglishOnWindows = activeProfile.autoSwitchEnglishOnWindows
        self.hideMacCursorOnWindows = activeProfile.hideMacCursorOnWindows
        self.pointerAcceleration = activeProfile.pointerAcceleration
        self.trackpadScrollInvert = activeProfile.trackpadScrollInvert
        self.mouseScrollInvert = activeProfile.mouseScrollInvert
        self.hotkeyPreset = activeHotkey
        self.universalControlEnabled = activeProfile.universalControlEnabled
        self.windowsResolution = activeRes
        self.macDisplays = initialDisplays
        self.windowsRect = initialWinRect
        self.windowsTopology = activeProfile.windowsTopology
        self.isWindowsTopologyAutoDetected = (activeProfile.windowsTopology != nil)
        self.mouseMode = activeMouseMode
        self.edgePushThreshold = activeProfile.edgePushThreshold
        self.autoConnect = savedAutoConnect
        self.showModeHUD = activeProfile.showModeHUD
        self.fullSideCrossing = activeProfile.fullSideCrossing
        self.smartClipboardPaste = activeProfile.smartClipboardPaste
        self.profiles = loadedProfiles
        self.activeProfileID = activeProfile.id

        self.interceptor = InputInterceptor(controller: controller)
        self.interceptor.hotkeyPreset = activeHotkey
        self.interceptor.swapCmdCtrl = self.swapCmdCtrl
        self.interceptor.mouseSpeed = self.mouseSpeed
        self.interceptor.syncMacMouseSpeed = self.syncMacMouseSpeed
        self.interceptor.pointerAcceleration = self.pointerAcceleration
        self.interceptor.trackpadScrollInvert = self.trackpadScrollInvert
        self.interceptor.mouseScrollInvert = self.mouseScrollInvert
        self.interceptor.universalControlEnabled = self.universalControlEnabled
        self.interceptor.fullSideCrossing = self.fullSideCrossing
        self.interceptor.smartClipboardPasteEnabled = self.smartClipboardPaste
        self.interceptor.cachedMacDisplays = initialDisplays
        self.interceptor.windowsRect = initialWinRect
        self.interceptor.windowsTopology = activeTopo
        self.interceptor.mouseMode = activeMouseMode
        self.interceptor.edgePushThreshold = self.edgePushThreshold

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

        self.controller.onHIDDisplayTopologyReceived = { [weak self] topo in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.windowsTopology = topo
                self.isWindowsTopologyAutoDetected = true
                self.interceptor.windowsTopology = topo
                let snapped = EdgeNavigator.snapWindowsRect(
                    proposedX: self.windowsRect.minX,
                    proposedY: self.windowsRect.minY,
                    winWidth: Double(topo.virtualWidth),
                    winHeight: Double(topo.virtualHeight),
                    macDisplays: self.macDisplays
                )
                self.updateWindowsRect(snapped)
                self.statusMessage = "Detected \(topo.monitors.count) Windows display(s) (\(topo.virtualWidth)×\(topo.virtualHeight))."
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
                if case SerialPortError.writeFailed(let code) = error,
                   SerialPort.isFatalDisconnectErrno(code) {
                    self.handleUnexpectedDisconnect(reason: "USB cable disconnected (errno \(code))")
                    return
                }
                if self.isConnected {
                    self.errorMessage = error.localizedDescription
                }
            }
        }

        self.controller.onDisconnected = { [weak self] reason in
            Task { @MainActor [weak self] in
                self?.handleUnexpectedDisconnect(reason: reason)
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
        refreshClipboardPreview()
        persistProfilesStore()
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
        let topo = effectiveWindowsTopology
        let snapped = EdgeNavigator.snapWindowsRect(
            proposedX: windowsRect.minX,
            proposedY: windowsRect.minY,
            winWidth: Double(topo.virtualWidth),
            winHeight: Double(topo.virtualHeight),
            macDisplays: displays
        )
        updateWindowsRect(snapped)
    }

    public func updateWindowsRect(_ rect: ScreenRect) {
        windowsRect = rect
        interceptor.windowsRect = rect
        UserDefaults.standard.set(rect.minX, forKey: Keys.windowsOriginX)
        UserDefaults.standard.set(rect.minY, forKey: Keys.windowsOriginY)
        persistActiveProfile()
    }

    public var activeProfileName: String {
        profiles.first(where: { $0.id == activeProfileID })?.name ?? "Default Windows PC"
    }

    private func makeSnapshotProfile(id: String, name: String) -> MachineProfile {
        MachineProfile(
            id: id,
            name: name,
            selectedPort: selectedPort,
            baudrate: baudrate,
            swapCmdCtrl: swapCmdCtrl,
            mouseSpeed: mouseSpeed,
            syncMacMouseSpeed: syncMacMouseSpeed,
            autoSwitchEnglishOnWindows: autoSwitchEnglishOnWindows,
            hideMacCursorOnWindows: hideMacCursorOnWindows,
            pointerAcceleration: pointerAcceleration,
            trackpadScrollInvert: trackpadScrollInvert,
            mouseScrollInvert: mouseScrollInvert,
            hotkeyPresetRaw: hotkeyPreset.rawValue,
            universalControlEnabled: universalControlEnabled,
            windowsResolutionRaw: windowsResolution.rawValue,
            windowsOriginX: windowsRect.minX,
            windowsOriginY: windowsRect.minY,
            mouseModeRaw: mouseMode.rawValue,
            edgePushThreshold: edgePushThreshold,
            showModeHUD: showModeHUD,
            fullSideCrossing: fullSideCrossing,
            smartClipboardPaste: smartClipboardPaste,
            windowsTopology: windowsTopology
        )
    }

    private func persistActiveProfile() {
        guard !isApplyingProfile,
              let idx = profiles.firstIndex(where: { $0.id == activeProfileID }) else {
            return
        }
        profiles[idx] = makeSnapshotProfile(id: profiles[idx].id, name: profiles[idx].name)
        persistProfilesStore()
    }

    private func persistProfilesStore() {
        if let data = MachineProfileCodec.encode(profiles) {
            UserDefaults.standard.set(data, forKey: Keys.machineProfiles)
        }
        UserDefaults.standard.set(activeProfileID, forKey: Keys.activeProfileID)
    }

    public func selectProfile(id: String) {
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
        let profile = profiles[idx]

        isApplyingProfile = true
        defer { isApplyingProfile = false }

        isEditingProfileName = false
        activeProfileID = profile.id
        UserDefaults.standard.set(profile.id, forKey: Keys.activeProfileID)

        swapCmdCtrl = profile.swapCmdCtrl
        mouseSpeed = profile.mouseSpeed
        syncMacMouseSpeed = profile.syncMacMouseSpeed
        autoSwitchEnglishOnWindows = profile.autoSwitchEnglishOnWindows
        hideMacCursorOnWindows = profile.hideMacCursorOnWindows
        pointerAcceleration = profile.pointerAcceleration
        trackpadScrollInvert = profile.trackpadScrollInvert
        mouseScrollInvert = profile.mouseScrollInvert
        hotkeyPreset = HotkeyPreset(rawValue: profile.hotkeyPresetRaw) ?? .ctrlOptW
        universalControlEnabled = profile.universalControlEnabled
        let targetRes = WindowsResolutionPreset(rawValue: profile.windowsResolutionRaw) ?? .hd1080
        windowsResolution = targetRes
        windowsTopology = profile.windowsTopology
        isWindowsTopologyAutoDetected = (profile.windowsTopology != nil)
        let activeTopo = profile.windowsTopology ?? targetRes.defaultTopology
        interceptor.windowsTopology = activeTopo
        mouseMode = MouseTrackingMode(rawValue: profile.mouseModeRaw) ?? .universalAbsolute
        edgePushThreshold = profile.edgePushThreshold
        showModeHUD = profile.showModeHUD
        fullSideCrossing = profile.fullSideCrossing
        smartClipboardPaste = profile.smartClipboardPaste

        let snapped: ScreenRect
        if let ox = profile.windowsOriginX, let oy = profile.windowsOriginY {
            snapped = EdgeNavigator.snapWindowsRect(
                proposedX: ox,
                proposedY: oy,
                winWidth: Double(activeTopo.virtualWidth),
                winHeight: Double(activeTopo.virtualHeight),
                macDisplays: macDisplays
            )
        } else {
            snapped = EdgeNavigator.presetWindowsRect(
                edge: .right,
                winWidth: Double(activeTopo.virtualWidth),
                winHeight: Double(activeTopo.virtualHeight),
                macDisplays: macDisplays
            )
        }
        windowsRect = snapped
        interceptor.windowsRect = snapped
        UserDefaults.standard.set(snapped.minX, forKey: Keys.windowsOriginX)
        UserDefaults.standard.set(snapped.minY, forKey: Keys.windowsOriginY)

        if !isConnected {
            if !profile.selectedPort.isEmpty {
                selectedPort = profile.selectedPort
            }
            baudrate = profile.baudrate > 0 ? profile.baudrate : 9600
            statusMessage = "Switched to profile '\(profile.name)'."
        } else if (!profile.selectedPort.isEmpty && profile.selectedPort != selectedPort) || profile.baudrate != baudrate {
            statusMessage = "Switched to '\(profile.name)' (reconnect to switch port/baudrate)."
        } else {
            statusMessage = "Switched to profile '\(profile.name)'."
        }
    }

    public func addMachineProfile() {
        let newProfile = makeSnapshotProfile(
            id: UUID().uuidString,
            name: "Machine \(profiles.count + 1)"
        )
        profiles.append(newProfile)
        selectProfile(id: newProfile.id)
        persistProfilesStore()
        draftProfileName = newProfile.name
        isEditingProfileName = true
    }

    public func beginRenameActiveProfile() {
        draftProfileName = activeProfileName
        isEditingProfileName = true
    }

    public func commitRenameActiveProfile() {
        let trimmed = draftProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = profiles.firstIndex(where: { $0.id == activeProfileID }) else {
            isEditingProfileName = false
            return
        }
        profiles[idx].name = trimmed
        isEditingProfileName = false
        persistProfilesStore()
    }

    public func cancelRenameActiveProfile() {
        isEditingProfileName = false
    }

    public func deleteActiveProfile() {
        guard profiles.count > 1,
              let idx = profiles.firstIndex(where: { $0.id == activeProfileID }) else {
            return
        }
        profiles.remove(at: idx)
        let fallbackID = profiles[min(idx, profiles.count - 1)].id
        selectProfile(id: fallbackID)
        persistProfilesStore()
    }

    public func snapWindows(to edge: WindowsEdge) {
        let topo = effectiveWindowsTopology
        let snapped = EdgeNavigator.presetWindowsRect(
            edge: edge,
            winWidth: Double(topo.virtualWidth),
            winHeight: Double(topo.virtualHeight),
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
        autoConnectTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.monitorConnectionAndAutoConnect()
            }
        }
    }

    private func monitorConnectionAndAutoConnect() {
        if isConnected {
            if !controller.isPortNodePresent {
                handleUnexpectedDisconnect(reason: "USB cable unplugged")
            }
            return
        }
        attemptAutoConnectIfNeeded()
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

    private func handleUnexpectedDisconnect(reason: String) {
        guard isConnected else { return }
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
        isWindowsTopologyAutoDetected = false
        refreshPorts()
        errorMessage = nil
        statusMessage = autoConnect
            ? "USB cable unplugged — waiting to reconnect…"
            : "USB cable unplugged."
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
