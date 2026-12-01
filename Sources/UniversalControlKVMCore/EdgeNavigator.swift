import Foundation

public enum WindowsEdge: String, CaseIterable, Identifiable {
    case left
    case right
    case top
    case bottom

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .top: return "Top"
        case .bottom: return "Bottom"
        }
    }

    public var oppositeLabel: String {
        switch self {
        case .left: return "Right"
        case .right: return "Left"
        case .top: return "Bottom"
        case .bottom: return "Top"
        }
    }
}

public enum MouseTrackingMode: String, CaseIterable, Identifiable {
    case universalAbsolute
    case relative

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .universalAbsolute: return "Universal (2-Way Edge)"
        case .relative: return "Relative (Games / 3D)"
        }
    }
}

public struct WindowsMonitorRect: Codable, Equatable {
    public let x: Int
    public let y: Int
    public let width: Int
    public let height: Int
    public let isPrimary: Bool

    public var maxX: Int { x + width }
    public var maxY: Int { y + height }

    public init(x: Int, y: Int, width: Int, height: Int, isPrimary: Bool) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.isPrimary = isPrimary
    }
}

public struct WindowsDisplayTopology: Codable, Equatable {
    public let virtualWidth: Int
    public let virtualHeight: Int
    public let monitors: [WindowsMonitorRect]

    public init(virtualWidth: Int, virtualHeight: Int, monitors: [WindowsMonitorRect]) {
        self.virtualWidth = max(1, virtualWidth)
        self.virtualHeight = max(1, virtualHeight)
        self.monitors = monitors
    }

    public func encodeCompact() -> String {
        let monPart = monitors.map { mon in
            "\(mon.x),\(mon.y),\(mon.width),\(mon.height),\(mon.isPrimary ? 1 : 0)"
        }.joined(separator: ";")
        return "\(virtualWidth)x\(virtualHeight)|\(monPart)"
    }

    public static func parseCompact(_ raw: String) -> WindowsDisplayTopology? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }

        let dims = parts[0].split(separator: "x", maxSplits: 1)
        guard dims.count == 2,
              let vW = Int(dims[0]),
              let vH = Int(dims[1]),
              vW > 0,
              vH > 0 else {
            return nil
        }

        let monitorTokens = parts[1].split(separator: ";", omittingEmptySubsequences: true)
        var parsedMonitors: [WindowsMonitorRect] = []
        for token in monitorTokens {
            let fields = token.split(separator: ",")
            guard fields.count >= 4,
                  let x = Int(fields[0]),
                  let y = Int(fields[1]),
                  let w = Int(fields[2]),
                  let h = Int(fields[3]),
                  w > 0,
                  h > 0 else {
                return nil
            }
            let isPrimary = (fields.count >= 5 && fields[4] == "1")
            parsedMonitors.append(WindowsMonitorRect(x: x, y: y, width: w, height: h, isPrimary: isPrimary))
        }

        guard !parsedMonitors.isEmpty else { return nil }
        return WindowsDisplayTopology(virtualWidth: vW, virtualHeight: vH, monitors: parsedMonitors)
    }

    /// Ensures normalized `(winX, winY)` falls inside one of Windows's physical monitors
    /// rather than getting trapped in dead L-shaped virtual-screen corners on uneven setups.
    public func clampNormalizedPoint(winX: Double, winY: Double) -> (winX: Double, winY: Double) {
        let nx = EdgeNavigator.clamp(winX)
        let ny = EdgeNavigator.clamp(winY)
        guard virtualWidth > 0, virtualHeight > 0, !monitors.isEmpty else {
            return (nx, ny)
        }

        let px = nx * Double(virtualWidth)
        let py = ny * Double(virtualHeight)

        for mon in monitors {
            if px >= Double(mon.x) && px <= Double(mon.maxX) &&
               py >= Double(mon.y) && py <= Double(mon.maxY) {
                return (nx, ny)
            }
        }

        var bestX = px
        var bestY = py
        var bestDistSq = Double.infinity

        for mon in monitors {
            let cx = Swift.max(Double(mon.x), Swift.min(Double(mon.maxX), px))
            let cy = Swift.max(Double(mon.y), Swift.min(Double(mon.maxY), py))
            let dx = cx - px
            let dy = cy - py
            let distSq = dx * dx + dy * dy
            if distSq < bestDistSq {
                bestDistSq = distSq
                bestX = cx
                bestY = cy
            }
        }

        return (
            EdgeNavigator.clamp(bestX / Double(virtualWidth)),
            EdgeNavigator.clamp(bestY / Double(virtualHeight))
        )
    }
}

public enum WindowsResolutionPreset: String, CaseIterable, Identifiable {
    case hd1080
    case qhd1440
    case uhd4k
    case dual1080H
    case dual1080V
    case dual1440H
    case mixed1080And1440H
    case hd900
    case wxga

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .hd1080: return "1920×1080"
        case .qhd1440: return "2560×1440"
        case .uhd4k: return "3840×2160 (4K)"
        case .dual1080H: return "Dual 1080p (3840×1080)"
        case .dual1080V: return "Dual 1080p Stacked (1920×2160)"
        case .dual1440H: return "Dual 1440p (5120×1440)"
        case .mixed1080And1440H: return "1080p + 1440p (4480×1440)"
        case .hd900: return "1600×900"
        case .wxga: return "1440×900"
        }
    }

    public var defaultTopology: WindowsDisplayTopology {
        switch self {
        case .hd1080:
            return WindowsDisplayTopology(virtualWidth: 1920, virtualHeight: 1080, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 1920, height: 1080, isPrimary: true)
            ])
        case .qhd1440:
            return WindowsDisplayTopology(virtualWidth: 2560, virtualHeight: 1440, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 2560, height: 1440, isPrimary: true)
            ])
        case .uhd4k:
            return WindowsDisplayTopology(virtualWidth: 3840, virtualHeight: 2160, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 3840, height: 2160, isPrimary: true)
            ])
        case .dual1080H:
            return WindowsDisplayTopology(virtualWidth: 3840, virtualHeight: 1080, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 1920, height: 1080, isPrimary: true),
                WindowsMonitorRect(x: 1920, y: 0, width: 1920, height: 1080, isPrimary: false)
            ])
        case .dual1080V:
            return WindowsDisplayTopology(virtualWidth: 1920, virtualHeight: 2160, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 1920, height: 1080, isPrimary: true),
                WindowsMonitorRect(x: 0, y: 1080, width: 1920, height: 1080, isPrimary: false)
            ])
        case .dual1440H:
            return WindowsDisplayTopology(virtualWidth: 5120, virtualHeight: 1440, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 2560, height: 1440, isPrimary: true),
                WindowsMonitorRect(x: 2560, y: 0, width: 2560, height: 1440, isPrimary: false)
            ])
        case .mixed1080And1440H:
            return WindowsDisplayTopology(virtualWidth: 4480, virtualHeight: 1440, monitors: [
                WindowsMonitorRect(x: 0, y: 360, width: 1920, height: 1080, isPrimary: true),
                WindowsMonitorRect(x: 1920, y: 0, width: 2560, height: 1440, isPrimary: false)
            ])
        case .hd900:
            return WindowsDisplayTopology(virtualWidth: 1600, virtualHeight: 900, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 1600, height: 900, isPrimary: true)
            ])
        case .wxga:
            return WindowsDisplayTopology(virtualWidth: 1440, virtualHeight: 900, monitors: [
                WindowsMonitorRect(x: 0, y: 0, width: 1440, height: 900, isPrimary: true)
            ])
        }
    }

    public var width: Double { Double(defaultTopology.virtualWidth) }
    public var height: Double { Double(defaultTopology.virtualHeight) }
}

public struct ScreenRect: Equatable {
    public let minX: Double
    public let minY: Double
    public let width: Double
    public let height: Double
    public let name: String
    public let isMain: Bool

    public var maxX: Double { minX + width }
    public var maxY: Double { minY + height }
    public var centerX: Double { minX + width / 2.0 }
    public var centerY: Double { minY + height / 2.0 }

    public init(
        minX: Double,
        minY: Double,
        width: Double,
        height: Double,
        name: String = "",
        isMain: Bool = false
    ) {
        self.minX = minX
        self.minY = minY
        self.width = width
        self.height = height
        self.name = name
        self.isMain = isMain
    }

    public static func == (lhs: ScreenRect, rhs: ScreenRect) -> Bool {
        lhs.minX == rhs.minX &&
        lhs.minY == rhs.minY &&
        lhs.width == rhs.width &&
        lhs.height == rhs.height
    }

    public func contains(x: Double, y: Double) -> Bool {
        x >= minX && x <= maxX && y >= minY && y <= maxY
    }

    public func intersectsInterior(_ other: ScreenRect, epsilon: Double = 1.0) -> Bool {
        let overlapX = Swift.min(maxX, other.maxX) - Swift.max(minX, other.minX)
        let overlapY = Swift.min(maxY, other.maxY) - Swift.max(minY, other.minY)
        return overlapX > epsilon && overlapY > epsilon
    }
}

public struct WindowsMoveResult: Equatable {
    public let winX: Double
    public let winY: Double
    public let returnPushDelta: Double

    public init(winX: Double, winY: Double, returnPushDelta: Double) {
        self.winX = winX
        self.winY = winY
        self.returnPushDelta = returnPushDelta
    }
}

public struct EntryCrossing: Equatable {
    public let edge: WindowsEdge
    public let macDisplay: ScreenRect
    public let pushDelta: Double
    public let winX: Double
    public let winY: Double

    public init(
        edge: WindowsEdge,
        macDisplay: ScreenRect,
        pushDelta: Double,
        winX: Double,
        winY: Double
    ) {
        self.edge = edge
        self.macDisplay = macDisplay
        self.pushDelta = pushDelta
        self.winX = winX
        self.winY = winY
    }
}

public struct LayoutMoveResult: Equatable {
    public let winX: Double
    public let winY: Double
    public let returnPushDelta: Double
    public let returnMacX: Double?
    public let returnMacY: Double?
    public let returnEdge: WindowsEdge?

    public init(
        winX: Double,
        winY: Double,
        returnPushDelta: Double,
        returnMacX: Double? = nil,
        returnMacY: Double? = nil,
        returnEdge: WindowsEdge? = nil
    ) {
        self.winX = winX
        self.winY = winY
        self.returnPushDelta = returnPushDelta
        self.returnMacX = returnMacX
        self.returnMacY = returnMacY
        self.returnEdge = returnEdge
    }
}

public struct SharedSeam: Equatable {
    public let isVertical: Bool
    public let fixedCoord: Double
    public let start: Double
    public let end: Double

    public init(isVertical: Bool, fixedCoord: Double, start: Double, end: Double) {
        self.isVertical = isVertical
        self.fixedCoord = fixedCoord
        self.start = start
        self.end = end
    }
}

public enum EdgeNavigator {
    public static func clamp(_ value: Double, min minVal: Double = 0.0, max maxVal: Double = 1.0) -> Double {
        Swift.max(minVal, Swift.min(maxVal, value))
    }

    public static func applyPointerAcceleration(
        dx: Double,
        dy: Double,
        speed: Double,
        accelerated: Bool,
        syncWithMacOS: Bool = false
    ) -> (dx: Double, dy: Double) {
        if syncWithMacOS {
            // kCGMouseEventDeltaX/Y already reflects macOS System Settings tracking speed & acceleration
            return (dx, dy)
        }
        let base = 1.6 * speed
        if !accelerated {
            return (dx * base, dy * base)
        }
        let mag = hypot(dx, dy)
        let accel = mag > 0 ? Swift.min(4.2, 1.0 + 0.45 * pow(mag, 0.55)) : 1.0
        let factor = base * accel
        return (dx * factor, dy * factor)
    }

    public static func displayContaining(x: Double, y: Double, in displays: [ScreenRect]) -> ScreenRect? {
        if let exact = displays.first(where: { $0.contains(x: x, y: y) }) {
            return exact
        }
        return displays.min { a, b in
            let distA = hypot(x - a.centerX, y - a.centerY)
            let distB = hypot(x - b.centerX, y - b.centerY)
            return distA < distB
        }
    }

    public static func boundingBox(of displays: [ScreenRect]) -> ScreenRect? {
        guard let first = displays.first else { return nil }
        var minX = first.minX
        var minY = first.minY
        var maxX = first.maxX
        var maxY = first.maxY
        for d in displays.dropFirst() {
            minX = Swift.min(minX, d.minX)
            minY = Swift.min(minY, d.minY)
            maxX = Swift.max(maxX, d.maxX)
            maxY = Swift.max(maxY, d.maxY)
        }
        return ScreenRect(minX: minX, minY: minY, width: maxX - minX, height: maxY - minY)
    }

    public static func snapWindowsRect(
        proposedX: Double,
        proposedY: Double,
        winWidth: Double,
        winHeight: Double,
        macDisplays: [ScreenRect]
    ) -> ScreenRect {
        guard !macDisplays.isEmpty else {
            return ScreenRect(minX: proposedX, minY: proposedY, width: winWidth, height: winHeight, name: "Windows")
        }

        var candidates: [ScreenRect] = []
        let magnetThreshold = 28.0

        func magneticSnap(_ val: Double, targets: [Double]) -> Double {
            for target in targets where abs(val - target) <= magnetThreshold {
                return target
            }
            return val
        }

        for m in macDisplays {
            let minOverlapY = Swift.min(winHeight, m.height) * 0.2
            let minYBound = m.minY - winHeight + minOverlapY
            let maxYBound = m.maxY - minOverlapY
            let clampedY = clamp(proposedY, min: minYBound, max: maxYBound)
            let snappedY = clamp(
                magneticSnap(clampedY, targets: [m.minY, m.maxY - winHeight, m.centerY - winHeight / 2.0]),
                min: minYBound,
                max: maxYBound
            )

            // Right & Left of m
            candidates.append(ScreenRect(minX: m.maxX, minY: snappedY, width: winWidth, height: winHeight, name: "Windows"))
            candidates.append(ScreenRect(minX: m.minX - winWidth, minY: snappedY, width: winWidth, height: winHeight, name: "Windows"))

            let minOverlapX = Swift.min(winWidth, m.width) * 0.2
            let minXBound = m.minX - winWidth + minOverlapX
            let maxXBound = m.maxX - minOverlapX
            let clampedX = clamp(proposedX, min: minXBound, max: maxXBound)
            let snappedX = clamp(
                magneticSnap(clampedX, targets: [m.minX, m.maxX - winWidth, m.centerX - winWidth / 2.0]),
                min: minXBound,
                max: maxXBound
            )

            // Top & Bottom of m
            candidates.append(ScreenRect(minX: snappedX, minY: m.minY - winHeight, width: winWidth, height: winHeight, name: "Windows"))
            candidates.append(ScreenRect(minX: snappedX, minY: m.maxY, width: winWidth, height: winHeight, name: "Windows"))
        }

        var valid = candidates.filter { cand in
            !macDisplays.contains { cand.intersectsInterior($0, epsilon: 2.0) }
        }

        if valid.isEmpty, let bbox = boundingBox(of: macDisplays) {
            let cy = clamp(proposedY, min: bbox.minY - winHeight + 60, max: bbox.maxY - 60)
            let cx = clamp(proposedX, min: bbox.minX - winWidth + 60, max: bbox.maxX - 60)
            let fallback = [
                ScreenRect(minX: bbox.maxX, minY: cy, width: winWidth, height: winHeight, name: "Windows"),
                ScreenRect(minX: bbox.minX - winWidth, minY: cy, width: winWidth, height: winHeight, name: "Windows"),
                ScreenRect(minX: cx, minY: bbox.minY - winHeight, width: winWidth, height: winHeight, name: "Windows"),
                ScreenRect(minX: cx, minY: bbox.maxY, width: winWidth, height: winHeight, name: "Windows")
            ]
            valid = fallback.filter { cand in
                !macDisplays.contains { cand.intersectsInterior($0, epsilon: 2.0) }
            }
            if valid.isEmpty {
                valid = fallback
            }
        }

        return valid.min { a, b in
            hypot(a.minX - proposedX, a.minY - proposedY) < hypot(b.minX - proposedX, b.minY - proposedY)
        } ?? ScreenRect(minX: proposedX, minY: proposedY, width: winWidth, height: winHeight, name: "Windows")
    }

    public static func presetWindowsRect(
        edge: WindowsEdge,
        winWidth: Double,
        winHeight: Double,
        macDisplays: [ScreenRect]
    ) -> ScreenRect {
        guard let bbox = boundingBox(of: macDisplays) else {
            return ScreenRect(minX: 1440, minY: 0, width: winWidth, height: winHeight, name: "Windows")
        }
        let anchor = macDisplays.first(where: { $0.isMain }) ?? macDisplays[0]

        let proposedX: Double
        let proposedY: Double
        switch edge {
        case .right:
            proposedX = bbox.maxX
            proposedY = anchor.centerY - winHeight / 2.0
        case .left:
            proposedX = bbox.minX - winWidth
            proposedY = anchor.centerY - winHeight / 2.0
        case .top:
            proposedX = anchor.centerX - winWidth / 2.0
            proposedY = bbox.minY - winHeight
        case .bottom:
            proposedX = anchor.centerX - winWidth / 2.0
            proposedY = bbox.maxY
        }

        return snapWindowsRect(
            proposedX: proposedX,
            proposedY: proposedY,
            winWidth: winWidth,
            winHeight: winHeight,
            macDisplays: macDisplays
        )
    }

    public static func primarySide(
        macDisplays: [ScreenRect],
        windowsRect: ScreenRect
    ) -> WindowsEdge {
        guard let bbox = boundingBox(of: macDisplays) else { return .right }
        if windowsRect.maxX <= bbox.minX + 4.0 { return .left }
        if windowsRect.minX >= bbox.maxX - 4.0 { return .right }
        if windowsRect.maxY <= bbox.minY + 4.0 { return .top }
        if windowsRect.minY >= bbox.maxY - 4.0 { return .bottom }

        // If tucked against a recessed stepped monitor, compare normalized displacement from bbox center
        let dxNorm = (windowsRect.centerX - bbox.centerX) / Swift.max(1.0, bbox.width)
        let dyNorm = (windowsRect.centerY - bbox.centerY) / Swift.max(1.0, bbox.height)
        if abs(dxNorm) >= abs(dyNorm) {
            return dxNorm < 0 ? .left : .right
        } else {
            return dyNorm < 0 ? .top : .bottom
        }
    }

    public static func sharedSeams(
        macDisplays: [ScreenRect],
        windowsRect: ScreenRect,
        tolerance: Double = 4.0,
        fullSide: Bool = false
    ) -> [SharedSeam] {
        var seams: [SharedSeam] = []

        if fullSide {
            let side = primarySide(macDisplays: macDisplays, windowsRect: windowsRect)
            for m in macDisplays {
                switch side {
                case .right:
                    if isOuterEdge(display: m, allDisplays: macDisplays, edge: .right, cursorX: m.maxX, cursorY: m.centerY) {
                        seams.append(SharedSeam(isVertical: true, fixedCoord: m.maxX, start: m.minY, end: m.maxY))
                    }
                case .left:
                    if isOuterEdge(display: m, allDisplays: macDisplays, edge: .left, cursorX: m.minX, cursorY: m.centerY) {
                        seams.append(SharedSeam(isVertical: true, fixedCoord: m.minX, start: m.minY, end: m.maxY))
                    }
                case .top:
                    if isOuterEdge(display: m, allDisplays: macDisplays, edge: .top, cursorX: m.centerX, cursorY: m.minY) {
                        seams.append(SharedSeam(isVertical: false, fixedCoord: m.minY, start: m.minX, end: m.maxX))
                    }
                case .bottom:
                    if isOuterEdge(display: m, allDisplays: macDisplays, edge: .bottom, cursorX: m.centerX, cursorY: m.maxY) {
                        seams.append(SharedSeam(isVertical: false, fixedCoord: m.maxY, start: m.minX, end: m.maxX))
                    }
                }
            }
            return seams
        }

        for m in macDisplays {
            // Windows is on the Right of m (flush or stepped outer edge)
            if windowsRect.minX >= m.maxX - tolerance {
                let start = Swift.max(m.minY, windowsRect.minY)
                let end = Swift.min(m.maxY, windowsRect.maxY)
                if end > start + 2 && isOuterEdge(display: m, allDisplays: macDisplays, edge: .right, cursorX: m.maxX, cursorY: (start + end) / 2.0) {
                    seams.append(SharedSeam(isVertical: true, fixedCoord: m.maxX, start: start, end: end))
                }
            }
            // Windows is on the Left of m (flush or stepped outer edge)
            if windowsRect.maxX <= m.minX + tolerance {
                let start = Swift.max(m.minY, windowsRect.minY)
                let end = Swift.min(m.maxY, windowsRect.maxY)
                if end > start + 2 && isOuterEdge(display: m, allDisplays: macDisplays, edge: .left, cursorX: m.minX, cursorY: (start + end) / 2.0) {
                    seams.append(SharedSeam(isVertical: true, fixedCoord: m.minX, start: start, end: end))
                }
            }
            // Windows is on the Top of m (flush or stepped outer edge)
            if windowsRect.maxY <= m.minY + tolerance {
                let start = Swift.max(m.minX, windowsRect.minX)
                let end = Swift.min(m.maxX, windowsRect.maxX)
                if end > start + 2 && isOuterEdge(display: m, allDisplays: macDisplays, edge: .top, cursorX: (start + end) / 2.0, cursorY: m.minY) {
                    seams.append(SharedSeam(isVertical: false, fixedCoord: m.minY, start: start, end: end))
                }
            }
            // Windows is on the Bottom of m (flush or stepped outer edge)
            if windowsRect.minY >= m.maxY - tolerance {
                let start = Swift.max(m.minX, windowsRect.minX)
                let end = Swift.min(m.maxX, windowsRect.maxX)
                if end > start + 2 && isOuterEdge(display: m, allDisplays: macDisplays, edge: .bottom, cursorX: (start + end) / 2.0, cursorY: m.maxY) {
                    seams.append(SharedSeam(isVertical: false, fixedCoord: m.maxY, start: start, end: end))
                }
            }
        }
        return seams
    }

    public static func findEntryCrossing(
        macX: Double,
        macY: Double,
        dx: Double,
        dy: Double,
        macDisplays: [ScreenRect],
        windowsRect: ScreenRect,
        tolerance: Double = 3.5,
        instantTouch: Bool = false,
        fullSide: Bool = false
    ) -> EntryCrossing? {
        guard let display = displayContaining(x: macX, y: macY, in: macDisplays) else {
            return nil
        }

        let safeW = Swift.max(1.0, windowsRect.width)
        let safeH = Swift.max(1.0, windowsRect.height)

        if fullSide {
            let side = primarySide(macDisplays: macDisplays, windowsRect: windowsRect)
            let bbox = boundingBox(of: macDisplays) ?? display
            let bboxW = Swift.max(1.0, bbox.width)
            let bboxH = Swift.max(1.0, bbox.height)

            switch side {
            case .right:
                guard isOuterEdge(display: display, allDisplays: macDisplays, edge: .right, cursorX: macX, cursorY: macY) else { return nil }
                let moving = dx > 0 && (macX >= display.maxX - tolerance || (macX + dx) >= display.maxX - 0.5)
                let clamped = instantTouch && dx >= 0 && macX >= display.maxX - 1.5
                if moving || clamped {
                    let overshoot = Swift.max(0.0, (macX + dx) - display.maxX)
                    let entryWinX = clamp(Swift.max(0.004, overshoot / safeW), min: 0.002, max: 0.998)
                    let normY = clamp((macY - bbox.minY) / bboxH)
                    return EntryCrossing(edge: .right, macDisplay: display, pushDelta: Swift.max(1.0, dx), winX: entryWinX, winY: normY)
                }
            case .left:
                guard isOuterEdge(display: display, allDisplays: macDisplays, edge: .left, cursorX: macX, cursorY: macY) else { return nil }
                let moving = dx < 0 && (macX <= display.minX + tolerance || (macX + dx) <= display.minX + 0.5)
                let clamped = instantTouch && dx <= 0 && macX <= display.minX + 1.5
                if moving || clamped {
                    let overshoot = Swift.max(0.0, display.minX - (macX + dx))
                    let entryWinX = clamp(Swift.min(0.996, 1.0 - overshoot / safeW), min: 0.002, max: 0.998)
                    let normY = clamp((macY - bbox.minY) / bboxH)
                    return EntryCrossing(edge: .left, macDisplay: display, pushDelta: Swift.max(1.0, -dx), winX: entryWinX, winY: normY)
                }
            case .top:
                guard isOuterEdge(display: display, allDisplays: macDisplays, edge: .top, cursorX: macX, cursorY: macY) else { return nil }
                let moving = dy < 0 && (macY <= display.minY + tolerance || (macY + dy) <= display.minY + 0.5)
                let clamped = instantTouch && dy <= 0 && macY <= display.minY + 1.5
                if moving || clamped {
                    let overshoot = Swift.max(0.0, display.minY - (macY + dy))
                    let entryWinY = clamp(Swift.min(0.996, 1.0 - overshoot / safeH), min: 0.002, max: 0.998)
                    let normX = clamp((macX - bbox.minX) / bboxW)
                    return EntryCrossing(edge: .top, macDisplay: display, pushDelta: Swift.max(1.0, -dy), winX: normX, winY: entryWinY)
                }
            case .bottom:
                guard isOuterEdge(display: display, allDisplays: macDisplays, edge: .bottom, cursorX: macX, cursorY: macY) else { return nil }
                let moving = dy > 0 && (macY >= display.maxY - tolerance || (macY + dy) >= display.maxY - 0.5)
                let clamped = instantTouch && dy >= 0 && macY >= display.maxY - 1.5
                if moving || clamped {
                    let overshoot = Swift.max(0.0, (macY + dy) - display.maxY)
                    let entryWinY = clamp(Swift.max(0.004, overshoot / safeH), min: 0.002, max: 0.998)
                    let normX = clamp((macX - bbox.minX) / bboxW)
                    return EntryCrossing(edge: .bottom, macDisplay: display, pushDelta: Swift.max(1.0, dy), winX: normX, winY: entryWinY)
                }
            }
            return nil
        }

        // Windows is on the Right of display (flush or stepped outer edge)
        if windowsRect.minX >= display.maxX - 4.0,
           macY >= windowsRect.minY,
           macY <= windowsRect.maxY,
           isOuterEdge(display: display, allDisplays: macDisplays, edge: .right, cursorX: macX, cursorY: macY) {
            let movingRight = dx > 0 && (macX >= display.maxX - tolerance || (macX + dx) >= display.maxX - 0.5)
            let clampedTouch = instantTouch && dx >= 0 && macX >= display.maxX - 1.5
            if movingRight || clampedTouch {
                let overshoot = Swift.max(0.0, (macX + dx) - display.maxX)
                let entryWinX = clamp(Swift.max(0.004, overshoot / safeW), min: 0.002, max: 0.998)
                let normY = clamp((macY - windowsRect.minY) / safeH)
                return EntryCrossing(edge: .right, macDisplay: display, pushDelta: Swift.max(1.0, dx), winX: entryWinX, winY: normY)
            }
        }

        // Windows is on the Left of display (flush or stepped outer edge)
        if windowsRect.maxX <= display.minX + 4.0,
           macY >= windowsRect.minY,
           macY <= windowsRect.maxY,
           isOuterEdge(display: display, allDisplays: macDisplays, edge: .left, cursorX: macX, cursorY: macY) {
            let movingLeft = dx < 0 && (macX <= display.minX + tolerance || (macX + dx) <= display.minX + 0.5)
            let clampedTouch = instantTouch && dx <= 0 && macX <= display.minX + 1.5
            if movingLeft || clampedTouch {
                let overshoot = Swift.max(0.0, display.minX - (macX + dx))
                let entryWinX = clamp(Swift.min(0.996, 1.0 - overshoot / safeW), min: 0.002, max: 0.998)
                let normY = clamp((macY - windowsRect.minY) / safeH)
                return EntryCrossing(edge: .left, macDisplay: display, pushDelta: Swift.max(1.0, -dx), winX: entryWinX, winY: normY)
            }
        }

        // Windows is on the Top of display (flush or stepped outer edge)
        if windowsRect.maxY <= display.minY + 4.0,
           macX >= windowsRect.minX,
           macX <= windowsRect.maxX,
           isOuterEdge(display: display, allDisplays: macDisplays, edge: .top, cursorX: macX, cursorY: macY) {
            let movingUp = dy < 0 && (macY <= display.minY + tolerance || (macY + dy) <= display.minY + 0.5)
            let clampedTouch = instantTouch && dy <= 0 && macY <= display.minY + 1.5
            if movingUp || clampedTouch {
                let overshoot = Swift.max(0.0, display.minY - (macY + dy))
                let entryWinY = clamp(Swift.min(0.996, 1.0 - overshoot / safeH), min: 0.002, max: 0.998)
                let normX = clamp((macX - windowsRect.minX) / safeW)
                return EntryCrossing(edge: .top, macDisplay: display, pushDelta: Swift.max(1.0, -dy), winX: normX, winY: entryWinY)
            }
        }

        // Windows is on the Bottom of display (flush or stepped outer edge)
        if windowsRect.minY >= display.maxY - 4.0,
           macX >= windowsRect.minX,
           macX <= windowsRect.maxX,
           isOuterEdge(display: display, allDisplays: macDisplays, edge: .bottom, cursorX: macX, cursorY: macY) {
            let movingDown = dy > 0 && (macY >= display.maxY - tolerance || (macY + dy) >= display.maxY - 0.5)
            let clampedTouch = instantTouch && dy >= 0 && macY >= display.maxY - 1.5
            if movingDown || clampedTouch {
                let overshoot = Swift.max(0.0, (macY + dy) - display.maxY)
                let entryWinY = clamp(Swift.max(0.004, overshoot / safeH), min: 0.002, max: 0.998)
                let normX = clamp((macX - windowsRect.minX) / safeW)
                return EntryCrossing(edge: .bottom, macDisplay: display, pushDelta: Swift.max(1.0, dy), winX: normX, winY: entryWinY)
            }
        }

        return nil
    }

    public static func advanceWindowsCursorInLayout(
        winX: Double,
        winY: Double,
        adjDx: Double,
        adjDy: Double,
        windowsRect: ScreenRect,
        macDisplays: [ScreenRect],
        inset: Double = 16.0,
        fullSide: Bool = false
    ) -> LayoutMoveResult {
        let safeW = Swift.max(1.0, windowsRect.width)
        let safeH = Swift.max(1.0, windowsRect.height)
        let globalX = windowsRect.minX + clamp(winX) * safeW + adjDx
        let globalY = windowsRect.minY + clamp(winY) * safeH + adjDy

        let nextWinX = clamp((globalX - windowsRect.minX) / safeW)
        let nextWinY = clamp((globalY - windowsRect.minY) / safeH)
        let minInset = Swift.max(16.0, inset)

        if fullSide, let bbox = boundingBox(of: macDisplays) {
            let side = primarySide(macDisplays: macDisplays, windowsRect: windowsRect)

            switch side {
            case .right:
                if globalX <= windowsRect.minX && adjDx < 0 {
                    let targetY = clamp(bbox.minY + nextWinY * bbox.height, min: bbox.minY + 4, max: bbox.maxY - 4)
                    if let target = macDisplays.first(where: { targetY >= $0.minY && targetY <= $0.maxY }) ?? macDisplays.min(by: { abs($0.centerY - targetY) < abs($1.centerY - targetY) }) {
                        let overshoot = windowsRect.minX - globalX
                        let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.width * 0.25))
                        return LayoutMoveResult(
                            winX: nextWinX,
                            winY: nextWinY,
                            returnPushDelta: -adjDx,
                            returnMacX: clamp(target.maxX - dynamicInset, min: target.minX + 4, max: target.maxX - 4),
                            returnMacY: clamp(targetY, min: target.minY + 4, max: target.maxY - 4),
                            returnEdge: .right
                        )
                    }
                }
            case .left:
                if globalX >= windowsRect.maxX && adjDx > 0 {
                    let targetY = clamp(bbox.minY + nextWinY * bbox.height, min: bbox.minY + 4, max: bbox.maxY - 4)
                    if let target = macDisplays.first(where: { targetY >= $0.minY && targetY <= $0.maxY }) ?? macDisplays.min(by: { abs($0.centerY - targetY) < abs($1.centerY - targetY) }) {
                        let overshoot = globalX - windowsRect.maxX
                        let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.width * 0.25))
                        return LayoutMoveResult(
                            winX: nextWinX,
                            winY: nextWinY,
                            returnPushDelta: adjDx,
                            returnMacX: clamp(target.minX + dynamicInset, min: target.minX + 4, max: target.maxX - 4),
                            returnMacY: clamp(targetY, min: target.minY + 4, max: target.maxY - 4),
                            returnEdge: .left
                        )
                    }
                }
            case .top:
                if globalY >= windowsRect.maxY && adjDy > 0 {
                    let targetX = clamp(bbox.minX + nextWinX * bbox.width, min: bbox.minX + 4, max: bbox.maxX - 4)
                    if let target = macDisplays.first(where: { targetX >= $0.minX && targetX <= $0.maxX }) ?? macDisplays.min(by: { abs($0.centerX - targetX) < abs($1.centerX - targetX) }) {
                        let overshoot = globalY - windowsRect.maxY
                        let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.height * 0.25))
                        return LayoutMoveResult(
                            winX: nextWinX,
                            winY: nextWinY,
                            returnPushDelta: adjDy,
                            returnMacX: clamp(targetX, min: target.minX + 4, max: target.maxX - 4),
                            returnMacY: clamp(target.minY + dynamicInset, min: target.minY + 4, max: target.maxY - 4),
                            returnEdge: .top
                        )
                    }
                }
            case .bottom:
                if globalY <= windowsRect.minY && adjDy < 0 {
                    let targetX = clamp(bbox.minX + nextWinX * bbox.width, min: bbox.minX + 4, max: bbox.maxX - 4)
                    if let target = macDisplays.first(where: { targetX >= $0.minX && targetX <= $0.maxX }) ?? macDisplays.min(by: { abs($0.centerX - targetX) < abs($1.centerX - targetX) }) {
                        let overshoot = windowsRect.minY - globalY
                        let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.height * 0.25))
                        return LayoutMoveResult(
                            winX: nextWinX,
                            winY: nextWinY,
                            returnPushDelta: -adjDy,
                            returnMacX: clamp(targetX, min: target.minX + 4, max: target.maxX - 4),
                            returnMacY: clamp(target.maxY - dynamicInset, min: target.minY + 4, max: target.maxY - 4),
                            returnEdge: .bottom
                        )
                    }
                }
            }
            return LayoutMoveResult(winX: nextWinX, winY: nextWinY, returnPushDelta: 0)
        }

        // Crossing Windows Left border into nearest Mac display to the left
        if globalX <= windowsRect.minX && adjDx < 0,
           let target = macDisplays
            .filter({ $0.maxX <= windowsRect.minX + 4.0 && globalY >= $0.minY && globalY <= $0.maxY })
            .max(by: { $0.maxX < $1.maxX }) {
            let overshoot = windowsRect.minX - globalX
            let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.width * 0.25))
            let retY = clamp(globalY, min: target.minY + 4, max: target.maxY - 4)
            return LayoutMoveResult(
                winX: nextWinX,
                winY: nextWinY,
                returnPushDelta: -adjDx,
                returnMacX: clamp(target.maxX - dynamicInset, min: target.minX + 4, max: target.maxX - 4),
                returnMacY: retY,
                returnEdge: .right
            )
        }

        // Crossing Windows Right border into nearest Mac display to the right
        if globalX >= windowsRect.maxX && adjDx > 0,
           let target = macDisplays
            .filter({ $0.minX >= windowsRect.maxX - 4.0 && globalY >= $0.minY && globalY <= $0.maxY })
            .min(by: { $0.minX < $1.minX }) {
            let overshoot = globalX - windowsRect.maxX
            let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.width * 0.25))
            let retY = clamp(globalY, min: target.minY + 4, max: target.maxY - 4)
            return LayoutMoveResult(
                winX: nextWinX,
                winY: nextWinY,
                returnPushDelta: adjDx,
                returnMacX: clamp(target.minX + dynamicInset, min: target.minX + 4, max: target.maxX - 4),
                returnMacY: retY,
                returnEdge: .left
            )
        }

        // Crossing Windows Top border into nearest Mac display above
        if globalY <= windowsRect.minY && adjDy < 0,
           let target = macDisplays
            .filter({ $0.maxY <= windowsRect.minY + 4.0 && globalX >= $0.minX && globalX <= $0.maxX })
            .max(by: { $0.maxY < $1.maxY }) {
            let overshoot = windowsRect.minY - globalY
            let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.height * 0.25))
            let retX = clamp(globalX, min: target.minX + 4, max: target.maxX - 4)
            return LayoutMoveResult(
                winX: nextWinX,
                winY: nextWinY,
                returnPushDelta: -adjDy,
                returnMacX: retX,
                returnMacY: clamp(target.maxY - dynamicInset, min: target.minY + 4, max: target.maxY - 4),
                returnEdge: .bottom
            )
        }

        // Crossing Windows Bottom border into nearest Mac display below
        if globalY >= windowsRect.maxY && adjDy > 0,
           let target = macDisplays
            .filter({ $0.minY >= windowsRect.maxY - 4.0 && globalX >= $0.minX && globalX <= $0.maxX })
            .min(by: { $0.minY < $1.minY }) {
            let overshoot = globalY - windowsRect.maxY
            let dynamicInset = clamp(Swift.max(minInset, overshoot), min: 16.0, max: Swift.min(44.0, target.height * 0.25))
            let retX = clamp(globalX, min: target.minX + 4, max: target.maxX - 4)
            return LayoutMoveResult(
                winX: nextWinX,
                winY: nextWinY,
                returnPushDelta: adjDy,
                returnMacX: retX,
                returnMacY: clamp(target.minY + dynamicInset, min: target.minY + 4, max: target.maxY - 4),
                returnEdge: .top
            )
        }

        return LayoutMoveResult(winX: nextWinX, winY: nextWinY, returnPushDelta: 0)
    }

    public static func parkedMacCoords(
        display: ScreenRect,
        edge: WindowsEdge,
        normPos: Double
    ) -> (x: Double, y: Double) {
        let p = clamp(normPos)
        let minSafeY = display.height > 96 ? display.minY + 48 : display.minY + 4
        let maxSafeY = display.height > 96 ? display.maxY - 48 : display.maxY - 4
        let minSafeX = display.width > 96 ? display.minX + 48 : display.minX + 4
        let maxSafeX = display.width > 96 ? display.maxX - 48 : display.maxX - 4

        switch edge {
        case .right, .left:
            return (display.maxX - 1, clamp(display.minY + p * display.height, min: minSafeY, max: maxSafeY))
        case .top, .bottom:
            return (clamp(display.minX + p * display.width, min: minSafeX, max: maxSafeX), display.maxY - 1)
        }
    }

    // Legacy single-screen helpers preserved for compatibility
    public static func isOuterEdge(
        display: ScreenRect,
        allDisplays: [ScreenRect],
        edge: WindowsEdge,
        cursorX: Double,
        cursorY: Double,
        adjacencyTolerance: Double = 4.0
    ) -> Bool {
        for other in allDisplays where other != display {
            switch edge {
            case .right:
                if abs(other.minX - display.maxX) <= adjacencyTolerance && cursorY >= other.minY && cursorY <= other.maxY { return false }
            case .left:
                if abs(other.maxX - display.minX) <= adjacencyTolerance && cursorY >= other.minY && cursorY <= other.maxY { return false }
            case .top:
                if abs(other.maxY - display.minY) <= adjacencyTolerance && cursorX >= other.minX && cursorX <= other.maxX { return false }
            case .bottom:
                if abs(other.minY - display.maxY) <= adjacencyTolerance && cursorX >= other.minX && cursorX <= other.maxX { return false }
            }
        }
        return true
    }

    public static func isAtEdge(
        x: Double,
        y: Double,
        display: ScreenRect,
        edge: WindowsEdge,
        tolerance: Double = 2.5
    ) -> Bool {
        switch edge {
        case .right: return x >= display.maxX - tolerance
        case .left: return x <= display.minX + tolerance
        case .top: return y <= display.minY + tolerance
        case .bottom: return y >= display.maxY - tolerance
        }
    }

    public static func pushDeltaForEntry(dx: Double, dy: Double, edge: WindowsEdge) -> Double {
        switch edge {
        case .right: return dx > 0 ? dx : 0
        case .left: return dx < 0 ? -dx : 0
        case .top: return dy < 0 ? -dy : 0
        case .bottom: return dy > 0 ? dy : 0
        }
    }

    public static func entryWindowsCoords(
        macX: Double,
        macY: Double,
        display: ScreenRect,
        edge: WindowsEdge
    ) -> (winX: Double, winY: Double) {
        let safeW = Swift.max(1.0, display.width)
        let safeH = Swift.max(1.0, display.height)
        let normX = clamp((macX - display.minX) / safeW)
        let normY = clamp((macY - display.minY) / safeH)

        switch edge {
        case .right: return (0.005, normY)
        case .left: return (0.995, normY)
        case .top: return (normX, 0.995)
        case .bottom: return (normX, 0.005)
        }
    }

    public static func returnMacCoords(
        winX: Double,
        winY: Double,
        display: ScreenRect,
        edge: WindowsEdge,
        inset: Double = 12.0
    ) -> (x: Double, y: Double) {
        let cx = clamp(winX)
        let cy = clamp(winY)
        let safeInsetX = Swift.min(inset, display.width * 0.25)
        let safeInsetY = Swift.min(inset, display.height * 0.25)

        switch edge {
        case .right:
            return (display.maxX - safeInsetX, clamp(display.minY + cy * display.height, min: display.minY + 4, max: display.maxY - 4))
        case .left:
            return (display.minX + safeInsetX, clamp(display.minY + cy * display.height, min: display.minY + 4, max: display.maxY - 4))
        case .top:
            return (clamp(display.minX + cx * display.width, min: display.minX + 4, max: display.maxX - 4), display.minY + safeInsetY)
        case .bottom:
            return (clamp(display.minX + cx * display.width, min: display.minX + 4, max: display.maxX - 4), display.maxY - safeInsetY)
        }
    }

    public static func advanceWindowsCursor(
        winX: Double,
        winY: Double,
        dx: Double,
        dy: Double,
        speed: Double,
        virtualW: Double,
        virtualH: Double,
        edge: WindowsEdge
    ) -> WindowsMoveResult {
        let safeW = Swift.max(100.0, virtualW)
        let safeH = Swift.max(100.0, virtualH)
        let rawX = winX + (dx * speed) / safeW
        let rawY = winY + (dy * speed) / safeH

        let returnPush: Double
        switch edge {
        case .right: returnPush = (rawX <= 0.0 && dx < 0) ? -dx : 0.0
        case .left: returnPush = (rawX >= 1.0 && dx > 0) ? dx : 0.0
        case .top: returnPush = (rawY >= 1.0 && dy > 0) ? dy : 0.0
        case .bottom: returnPush = (rawY <= 0.0 && dy < 0) ? -dy : 0.0
        }

        return WindowsMoveResult(winX: clamp(rawX), winY: clamp(rawY), returnPushDelta: returnPush)
    }
}
