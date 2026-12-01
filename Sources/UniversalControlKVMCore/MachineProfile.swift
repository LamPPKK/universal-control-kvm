import Foundation

public enum ScrollDirectionHelper {
    /// Applies independent scroll inversion for continuous touchpads (trackpad)
    /// vs discrete external mouse wheels.
    public static func apply(
        delta: Int,
        isTrackpad: Bool,
        trackpadInvert: Bool,
        mouseInvert: Bool
    ) -> Int {
        let shouldInvert = isTrackpad ? trackpadInvert : mouseInvert
        return shouldInvert ? -delta : delta
    }
}

public struct MachineProfile: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var selectedPort: String
    public var baudrate: Int
    public var swapCmdCtrl: Bool
    public var mouseSpeed: Double
    public var syncMacMouseSpeed: Bool
    public var autoSwitchEnglishOnWindows: Bool
    public var hideMacCursorOnWindows: Bool
    public var pointerAcceleration: Bool
    public var trackpadScrollInvert: Bool
    public var mouseScrollInvert: Bool
    public var hotkeyPresetRaw: String
    public var universalControlEnabled: Bool
    public var windowsResolutionRaw: String
    public var windowsOriginX: Double?
    public var windowsOriginY: Double?
    public var mouseModeRaw: String
    public var edgePushThreshold: Double
    public var showModeHUD: Bool
    public var fullSideCrossing: Bool
    public var smartClipboardPaste: Bool
    public var windowsTopology: WindowsDisplayTopology?

    public init(
        id: String = UUID().uuidString,
        name: String = "Default Windows PC",
        selectedPort: String = "",
        baudrate: Int = 9600,
        swapCmdCtrl: Bool = false,
        mouseSpeed: Double = 1.5,
        syncMacMouseSpeed: Bool = true,
        autoSwitchEnglishOnWindows: Bool = true,
        hideMacCursorOnWindows: Bool = true,
        pointerAcceleration: Bool = true,
        trackpadScrollInvert: Bool = false,
        mouseScrollInvert: Bool = false,
        hotkeyPresetRaw: String = "ctrlOptW",
        universalControlEnabled: Bool = true,
        windowsResolutionRaw: String = "1920x1080",
        windowsOriginX: Double? = nil,
        windowsOriginY: Double? = nil,
        mouseModeRaw: String = "universalAbsolute",
        edgePushThreshold: Double = 0.0,
        showModeHUD: Bool = false,
        fullSideCrossing: Bool = true,
        smartClipboardPaste: Bool = true,
        windowsTopology: WindowsDisplayTopology? = nil
    ) {
        self.id = id
        self.name = name
        self.selectedPort = selectedPort
        self.baudrate = baudrate
        self.swapCmdCtrl = swapCmdCtrl
        self.mouseSpeed = mouseSpeed
        self.syncMacMouseSpeed = syncMacMouseSpeed
        self.autoSwitchEnglishOnWindows = autoSwitchEnglishOnWindows
        self.hideMacCursorOnWindows = hideMacCursorOnWindows
        self.pointerAcceleration = pointerAcceleration
        self.trackpadScrollInvert = trackpadScrollInvert
        self.mouseScrollInvert = mouseScrollInvert
        self.hotkeyPresetRaw = hotkeyPresetRaw
        self.universalControlEnabled = universalControlEnabled
        self.windowsResolutionRaw = windowsResolutionRaw
        self.windowsOriginX = windowsOriginX
        self.windowsOriginY = windowsOriginY
        self.mouseModeRaw = mouseModeRaw
        self.edgePushThreshold = edgePushThreshold
        self.showModeHUD = showModeHUD
        self.fullSideCrossing = fullSideCrossing
        self.smartClipboardPaste = smartClipboardPaste
        self.windowsTopology = windowsTopology
    }
}

public enum MachineProfileCodec {
    public static func encode(_ profiles: [MachineProfile]) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(profiles)
    }

    public static func decode(_ data: Data) -> [MachineProfile]? {
        try? JSONDecoder().decode([MachineProfile].self, from: data)
    }
}
