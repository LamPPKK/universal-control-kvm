import ApplicationServices
import CoreGraphics
import Foundation
import QuartzCore
import UniversalControlKVMCore

public enum HotkeyPreset: String, CaseIterable, Identifiable {
    case ctrlOptW
    case ctrlOptSpace
    case ctrlOptTab

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .ctrlOptW: return "⌃⌥W"
        case .ctrlOptSpace: return "⌃⌥Space"
        case .ctrlOptTab: return "⌃⌥Tab"
        }
    }

    public var macKeycode: UInt16 {
        switch self {
        case .ctrlOptW: return 0x0D
        case .ctrlOptSpace: return 0x31
        case .ctrlOptTab: return 0x30
        }
    }
}

public final class InputInterceptor {
    private let controller: CH9329Controller
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var scrollAccumulator: Int = 0

    // Hotkey & pointer settings
    public var hotkeyPreset: HotkeyPreset = .ctrlOptW
    public var swapCmdCtrl: Bool = false
    public var syncMacMouseSpeed: Bool = true
    public var mouseSpeed: Double = 1.5
    public var pointerAcceleration: Bool = true
    public var trackpadScrollInvert: Bool = false
    public var mouseScrollInvert: Bool = false

    // Universal Control multi-display layout settings
    public var universalControlEnabled: Bool = true
    public var fullSideCrossing: Bool = true
    public var cachedMacDisplays: [ScreenRect] = []
    public var windowsRect: ScreenRect = ScreenRect(minX: 1440, minY: 0, width: 1920, height: 1080, name: "Windows")
    public var windowsTopology: WindowsDisplayTopology?
    public var mouseMode: MouseTrackingMode = .universalAbsolute {
        didSet { controller.mouseMode = mouseMode }
    }
    public var edgePushThreshold: Double = 0.0
    public var smartClipboardPasteEnabled: Bool = true

    public var canActivate: () -> Bool = { true }
    public var onModeChanged: ((Bool) -> Void)?
    public var onTapFailed: ((String) -> Void)?
    public var onEdgePushProgress: ((WindowsEdge, ScreenRect, Double, Double, Double) -> Void)?
    public var onEdgePushEnd: (() -> Void)?
    public var onCursorDebug: ((Int, Int) -> Void)?
    public var onRequestSmartPaste: (() -> Bool)?
    public var onRequestForcePaste: (() -> Void)?
    public var onWindowsCopyOrCut: (() -> Void)?

    public var isRunning: Bool { eventTap != nil }
    public private(set) var isControllingWindows: Bool = false
    public private(set) var lastParkedCGPoint: CGPoint?

    // Universal Control tracking state
    private var winX: Double = 0.5
    private var winY: Double = 0.5
    private var entryDisplay: ScreenRect?
    private var entryEdge: WindowsEdge = .right
    private var savedMacLocation: CGPoint?
    private var lastMacPoint: CGPoint?
    private var lastDebugTime: TimeInterval = 0
    private var edgePushAccum: Double = 0.0
    private var lastEdgePushTime: TimeInterval = 0
    private var returnPushAccum: Double = 0.0
    private var lastReturnPushTime: TimeInterval = 0
    private var lastTransitionTime: TimeInterval = 0
    private var activeButtonsMask: UInt8 = 0x00
    private var suppressedPasteKeyUp: Bool = false

    public init(controller: CH9329Controller) {
        self.controller = controller
        self.controller.mouseMode = mouseMode
    }

    deinit {
        stop()
    }

    public static func isAccessibilityGranted() -> Bool {
        AXIsProcessTrusted()
    }

    public static func isInputMonitoringGranted() -> Bool {
        CGPreflightListenEventAccess()
    }

    public static func isPostEventGranted() -> Bool {
        CGPreflightPostEventAccess()
    }

    public static func promptAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public static func requestAllPermissions() {
        promptAccessibility()
        _ = CGRequestListenEventAccess()
        _ = CGRequestPostEventAccess()
    }

    @discardableResult
    public func start() -> Bool {
        if eventTap != nil {
            return true
        }

        let eventTypes: [CGEventType] = [
            .keyDown,
            .keyUp,
            .flagsChanged,
            .mouseMoved,
            .leftMouseDown,
            .leftMouseUp,
            .leftMouseDragged,
            .rightMouseDown,
            .rightMouseUp,
            .rightMouseDragged,
            .otherMouseDown,
            .otherMouseUp,
            .otherMouseDragged,
            .scrollWheel
        ]

        var mask: CGEventMask = 0
        for type in eventTypes {
            mask |= (CGEventMask(1) << type.rawValue)
        }

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { proxy, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else {
                    return Unmanaged.passUnretained(event)
                }
                let interceptor = Unmanaged<InputInterceptor>.fromOpaque(refcon).takeUnretainedValue()
                return interceptor.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: userInfo
        ) else {
            onTapFailed?("Failed to create CGEventTap. Grant Accessibility & Input Monitoring permission to Universal Control KVM.")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        return true
    }

    public func stop() {
        setControllingWindows(false)
        onEdgePushEnd?()
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        runLoopSource = nil
        eventTap = nil
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    public func setControllingWindows(_ active: Bool) {
        if active {
            enterWindowsMode(at: nil, from: nil, viaEdge: entryEdge)
        } else {
            exitWindowsMode(warpMacTo: nil)
        }
    }

    private func enterWindowsMode(at coords: (Double, Double)?, from display: ScreenRect?, viaEdge: WindowsEdge) {
        guard canActivate(), !isControllingWindows else { return }

        let currentLoc = CGEvent(source: nil)?.location
        savedMacLocation = currentLoc
        entryEdge = viaEdge

        let displays = activeDisplayRects()
        if let display = display {
            entryDisplay = display
        } else if let currentLoc = currentLoc {
            entryDisplay = EdgeNavigator.displayContaining(
                x: Double(currentLoc.x),
                y: Double(currentLoc.y),
                in: displays
            )
        } else {
            entryDisplay = displays.first
        }

        isControllingWindows = true
        scrollAccumulator = 0
        edgePushAccum = 0
        returnPushAccum = 0
        activeButtonsMask = 0
        lastTransitionTime = CACurrentMediaTime()

        controller.mouseMode = mouseMode
        if mouseMode == .universalAbsolute {
            if let coords = coords {
                winX = coords.0
                winY = coords.1
            }
            if let topo = windowsTopology {
                let clamped = topo.clampNormalizedPoint(winX: winX, winY: winY)
                winX = clamped.winX
                winY = clamped.winY
            }
            controller.mouseMoveAbsolute(normX: winX, normY: winY)
        }

        CGAssociateMouseAndMouseCursorPosition(0)

        if let parkDisplay = entryDisplay {
            let normPos = (viaEdge == .left || viaEdge == .right) ? winY : winX
            let parked = EdgeNavigator.parkedMacCoords(display: parkDisplay, edge: viaEdge, normPos: normPos)
            let pt = CGPoint(x: parked.x, y: parked.y)
            lastParkedCGPoint = pt
            CGWarpMouseCursorPosition(pt)
        } else {
            lastParkedCGPoint = currentLoc
        }

        onEdgePushEnd?()
        onModeChanged?(true)
    }

    private func exitWindowsMode(warpMacTo targetPoint: CGPoint?) {
        guard isControllingWindows else { return }
        isControllingWindows = false
        scrollAccumulator = 0
        edgePushAccum = 0
        returnPushAccum = 0
        activeButtonsMask = 0
        lastTransitionTime = CACurrentMediaTime()

        controller.releaseAll()
        if let target = targetPoint ?? savedMacLocation {
            lastMacPoint = target
            CGWarpMouseCursorPosition(target)
        } else {
            lastMacPoint = nil
        }
        CGAssociateMouseAndMouseCursorPosition(1)
        onEdgePushEnd?()
        onModeChanged?(false)
    }

    private func activeDisplayRects() -> [ScreenRect] {
        if !cachedMacDisplays.isEmpty {
            return cachedMacDisplays
        }
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return []
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else {
            return []
        }
        let mainID = CGMainDisplayID()
        return ids.prefix(Int(count)).map { id in
            let b = CGDisplayBounds(id)
            return ScreenRect(
                minX: Double(b.origin.x),
                minY: Double(b.origin.y),
                width: Double(b.width),
                height: Double(b.height),
                isMain: id == mainID
            )
        }
    }

    private func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let flags = event.flags

        if type == .keyDown {
            let keycode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let hasCtrlOpt = flags.contains(.maskControl) && flags.contains(.maskAlternate)

            if hasCtrlOpt && keycode == hotkeyPreset.macKeycode {
                setControllingWindows(!isControllingWindows)
                return nil
            }

            if isControllingWindows && hasCtrlOpt && keycode == 0x35 { // Esc emergency return
                controller.cancelTyping()
                exitWindowsMode(warpMacTo: nil)
                return nil
            }

            if isControllingWindows && hasCtrlOpt && keycode == 0x09 { // Ctrl+Opt+V direct paste
                suppressedPasteKeyUp = true
                onRequestForcePaste?()
                return nil
            }
        }

        // --- MAC MODE: watch for Universal Control crossing into placed Windows display ---
        if !isControllingWindows {
            if type == .mouseMoved {
                let loc = event.location
                let rawDx = Double(event.getIntegerValueField(.mouseEventDeltaX))
                let rawDy = Double(event.getIntegerValueField(.mouseEventDeltaY))
                let effectiveDx = (rawDx != 0) ? rawDx : (lastMacPoint.map { Double(loc.x - $0.x) } ?? 0.0)
                let effectiveDy = (rawDy != 0) ? rawDy : (lastMacPoint.map { Double(loc.y - $0.y) } ?? 0.0)
                lastMacPoint = loc

                let nowDebug = CACurrentMediaTime()
                if (nowDebug - lastDebugTime) > 0.12 {
                    lastDebugTime = nowDebug
                    onCursorDebug?(Int(loc.x.rounded()), Int(loc.y.rounded()))
                }

                if universalControlEnabled,
                   canActivate(),
                   (CACurrentMediaTime() - lastTransitionTime) > 0.22 {
                    let displays = activeDisplayRects()
                    if let crossing = EdgeNavigator.findEntryCrossing(
                        macX: Double(loc.x),
                        macY: Double(loc.y),
                        dx: effectiveDx,
                        dy: effectiveDy,
                        macDisplays: displays,
                        windowsRect: windowsRect,
                        instantTouch: edgePushThreshold <= 1.0,
                        fullSide: fullSideCrossing
                    ) {
                        let now = CACurrentMediaTime()
                        if (now - lastEdgePushTime) > 0.35 {
                            edgePushAccum = 0
                        }
                        lastEdgePushTime = now
                        edgePushAccum += crossing.pushDelta

                        if edgePushThreshold <= 1.0 || edgePushAccum >= edgePushThreshold {
                            enterWindowsMode(
                                at: (crossing.winX, crossing.winY),
                                from: crossing.macDisplay,
                                viaEdge: crossing.edge
                            )
                            return nil
                        } else {
                            let progress = min(1.0, edgePushAccum / edgePushThreshold)
                            onEdgePushProgress?(crossing.edge, crossing.macDisplay, Double(loc.x), Double(loc.y), progress)
                        }
                    } else if edgePushAccum > 0 {
                        edgePushAccum = 0
                        onEdgePushEnd?()
                    }
                }
            } else if edgePushAccum > 0 {
                edgePushAccum = 0
                onEdgePushEnd?()
            }

            return Unmanaged.passUnretained(event)
        }

        // --- WINDOWS MODE: forward keyboard & mouse, watch for return crossing ---
        switch type {
        case .flagsChanged:
            let keycode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if keycode == 0x39 { // Caps Lock
                controller.tapKey(0x39, modifier: 0x00, holdMs: 20)
            } else {
                controller.setModifiers(hidModifiers(from: flags))
            }

        case .keyDown, .keyUp:
            let keycode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let mods = hidModifiers(from: flags)

            if keycode == 0x09 { // V key
                if type == .keyDown && mods == 0x01 && smartClipboardPasteEnabled {
                    if onRequestSmartPaste?() == true {
                        suppressedPasteKeyUp = true
                        return nil
                    }
                } else if type == .keyUp && suppressedPasteKeyUp {
                    suppressedPasteKeyUp = false
                    return nil
                }
            }

            if type == .keyDown && mods == 0x01 && (keycode == 0x08 || keycode == 0x07) { // Ctrl+C or Ctrl+X
                onWindowsCopyOrCut?()
            }

            if let hid = KeyMap.hidCode(for: keycode) {
                if type == .keyDown {
                    controller.keyDown(hid, modifiers: mods)
                } else {
                    controller.keyUp(hid, modifiers: mods)
                }
            }

        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            let dx = Double(event.getIntegerValueField(.mouseEventDeltaX))
            let dy = Double(event.getIntegerValueField(.mouseEventDeltaY))
            if dx != 0 || dy != 0 {
                let (adjDx, adjDy) = EdgeNavigator.applyPointerAcceleration(
                    dx: dx,
                    dy: dy,
                    speed: mouseSpeed,
                    accelerated: pointerAcceleration,
                    syncWithMacOS: syncMacMouseSpeed
                )

                if mouseMode == .universalAbsolute {
                    let displays = activeDisplayRects()
                    let result = EdgeNavigator.advanceWindowsCursorInLayout(
                        winX: winX,
                        winY: winY,
                        adjDx: adjDx,
                        adjDy: adjDy,
                        windowsRect: windowsRect,
                        macDisplays: displays,
                        fullSide: fullSideCrossing
                    )
                    winX = result.winX
                    winY = result.winY
                    if result.returnPushDelta == 0, let topo = windowsTopology {
                        let clamped = topo.clampNormalizedPoint(winX: winX, winY: winY)
                        winX = clamped.winX
                        winY = clamped.winY
                    }
                    controller.mouseMoveAbsolute(normX: winX, normY: winY)

                    if universalControlEnabled,
                       activeButtonsMask == 0,
                       type == .mouseMoved,
                       (CACurrentMediaTime() - lastTransitionTime) > 0.22 {
                        if result.returnPushDelta > 0,
                           let retX = result.returnMacX,
                           let retY = result.returnMacY {
                            let now = CACurrentMediaTime()
                            if (now - lastReturnPushTime) > 0.35 {
                                returnPushAccum = 0
                            }
                            lastReturnPushTime = now
                            returnPushAccum += result.returnPushDelta

                            let returnThreshold = edgePushThreshold <= 1.0 ? 0.0 : max(14.0, edgePushThreshold * 0.45)
                            if returnPushAccum >= returnThreshold {
                                exitWindowsMode(warpMacTo: CGPoint(x: retX, y: retY))
                                return nil
                            }
                        } else {
                            returnPushAccum = 0
                        }
                    }
                } else {
                    controller.mouseMove(dx: adjDx, dy: adjDy)
                }
            }

        case .leftMouseDown:
            activeButtonsMask |= 0x01
            controller.mouseButton(mask: 0x01, pressed: true)
        case .leftMouseUp:
            activeButtonsMask &= ~0x01
            controller.mouseButton(mask: 0x01, pressed: false)
        case .rightMouseDown:
            activeButtonsMask |= 0x02
            controller.mouseButton(mask: 0x02, pressed: true)
        case .rightMouseUp:
            activeButtonsMask &= ~0x02
            controller.mouseButton(mask: 0x02, pressed: false)
        case .otherMouseDown, .otherMouseUp:
            let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)
            if buttonNumber == 2 {
                let pressed = (type == .otherMouseDown)
                if pressed {
                    activeButtonsMask |= 0x04
                } else {
                    activeButtonsMask &= ~0x04
                }
                controller.mouseButton(mask: 0x04, pressed: pressed)
            }

        case .scrollWheel:
            let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
            if isContinuous {
                let pointDelta = Int(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1))
                scrollAccumulator += pointDelta
                let threshold = 18
                var notches = 0
                while scrollAccumulator >= threshold {
                    notches += 1
                    scrollAccumulator -= threshold
                }
                while scrollAccumulator <= -threshold {
                    notches -= 1
                    scrollAccumulator += threshold
                }
                if notches != 0 {
                    let mapped = ScrollDirectionHelper.apply(
                        delta: notches,
                        isTrackpad: true,
                        trackpadInvert: trackpadScrollInvert,
                        mouseInvert: mouseScrollInvert
                    )
                    controller.mouseScroll(delta: mapped)
                }
            } else {
                let delta = Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
                if delta != 0 {
                    let mapped = ScrollDirectionHelper.apply(
                        delta: delta,
                        isTrackpad: false,
                        trackpadInvert: trackpadScrollInvert,
                        mouseInvert: mouseScrollInvert
                    )
                    controller.mouseScroll(delta: mapped)
                }
            }

        default:
            break
        }

        return nil
    }

    private func hidModifiers(from flags: CGEventFlags) -> UInt8 {
        var mod: UInt8 = 0
        var ctrlOn = flags.contains(.maskControl)
        var cmdOn = flags.contains(.maskCommand)
        if swapCmdCtrl {
            swap(&ctrlOn, &cmdOn)
        }
        if ctrlOn { mod |= 0x01 }
        if flags.contains(.maskShift) { mod |= 0x02 }
        if flags.contains(.maskAlternate) { mod |= 0x04 }
        if cmdOn { mod |= 0x08 }
        return mod
    }
}
