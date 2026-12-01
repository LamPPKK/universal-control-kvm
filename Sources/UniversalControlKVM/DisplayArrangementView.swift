import AppKit
import SwiftUI
import UniversalControlKVMCore

public struct DisplayArrangementView: View {
    public let macDisplays: [ScreenRect]
    public let windowsRect: ScreenRect
    public let windowsTopology: WindowsDisplayTopology
    public let isAutoDetected: Bool
    public let fullSideCrossing: Bool
    @Binding public var windowsResolution: WindowsResolutionPreset
    @ObservedObject public var dragModel: ArrangementDragModel
    public let onCommitWindowsRect: (ScreenRect) -> Void
    public let onSnapEdge: (WindowsEdge) -> Void

    public init(
        macDisplays: [ScreenRect],
        windowsRect: ScreenRect,
        windowsTopology: WindowsDisplayTopology,
        isAutoDetected: Bool,
        fullSideCrossing: Bool,
        windowsResolution: Binding<WindowsResolutionPreset>,
        dragModel: ArrangementDragModel,
        onCommitWindowsRect: @escaping (ScreenRect) -> Void,
        onSnapEdge: @escaping (WindowsEdge) -> Void
    ) {
        self.macDisplays = macDisplays
        self.windowsRect = windowsRect
        self.windowsTopology = windowsTopology
        self.isAutoDetected = isAutoDetected
        self.fullSideCrossing = fullSideCrossing
        self._windowsResolution = windowsResolution
        self.dragModel = dragModel
        self.onCommitWindowsRect = onCommitWindowsRect
        self.onSnapEdge = onSnapEdge
    }

    public var body: some View {
        let activeWinRect = dragModel.livePreviewRect ?? windowsRect
        let seams = EdgeNavigator.sharedSeams(
            macDisplays: macDisplays,
            windowsRect: activeWinRect,
            fullSide: fullSideCrossing
        )

        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let layout = computeLayout(in: geo.size, winRect: activeWinRect)

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .underPageBackgroundColor))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                        )

                    // Real Mac Displays
                    ForEach(Array(macDisplays.enumerated()), id: \.offset) { idx, display in
                        let rect = layout.mapRect(display)
                        macDisplayCard(display: display, index: idx, size: rect.size)
                            .position(x: rect.midX, y: rect.midY)
                    }

                    // Draggable Windows Display Cluster
                    let winFrame = layout.mapRect(activeWinRect)
                    windowsDisplayCluster(rect: activeWinRect, size: winFrame.size, isDragging: dragModel.livePreviewRect != nil)
                        .position(x: winFrame.midX, y: winFrame.midY)
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    let base = dragModel.dragStartRect ?? windowsRect
                                    if dragModel.dragStartRect == nil {
                                        dragModel.dragStartRect = base
                                    }
                                    let dx = Double(value.translation.width) / layout.scale
                                    let dy = Double(value.translation.height) / layout.scale
                                    dragModel.livePreviewRect = EdgeNavigator.snapWindowsRect(
                                        proposedX: base.minX + dx,
                                        proposedY: base.minY + dy,
                                        winWidth: base.width,
                                        winHeight: base.height,
                                        macDisplays: macDisplays
                                    )
                                }
                                .onEnded { _ in
                                    if let preview = dragModel.livePreviewRect {
                                        onCommitWindowsRect(preview)
                                    }
                                    dragModel.dragStartRect = nil
                                    dragModel.livePreviewRect = nil
                                }
                        )

                    // Glowing shared crossing seams
                    ForEach(Array(seams.enumerated()), id: \.offset) { _, seam in
                        seamHighlight(seam: seam, layout: layout)
                    }
                }
            }
            .frame(height: 176)

            HStack(spacing: 6) {
                Text("Snap:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(WindowsEdge.allCases) { edge in
                    Button(edge.label) {
                        onSnapEdge(edge)
                    }
                    .controlSize(.mini)
                }

                Spacer()

                Picker("", selection: $windowsResolution) {
                    ForEach(WindowsResolutionPreset.allCases) { preset in
                        Text(preset.label).tag(preset)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 168)
                .help("Relative display size / multi-monitor layout for Windows")
            }

            if isAutoDetected {
                Text("Auto-detected \(windowsTopology.monitors.count) Windows screen(s) (\(windowsTopology.virtualWidth)×\(windowsTopology.virtualHeight))")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }
        }
    }

    private func macDisplayCard(display: ScreenRect, index: Int, size: CGSize) -> some View {
        let title = display.name.isEmpty ? "Mac \(index + 1)" : display.name
        let resText = "\(Int(display.width))×\(Int(display.height))"

        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 5)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.24, green: 0.30, blue: 0.39),
                            Color(red: 0.17, green: 0.21, blue: 0.28)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                )

            if display.isMain && size.height >= 24 {
                Rectangle()
                    .fill(Color.white.opacity(0.85))
                    .frame(height: 3.5)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .padding(.horizontal, 3)
                    .padding(.top, 2)
            }

            VStack(spacing: 1) {
                Spacer(minLength: 0)
                Text(title)
                    .font(.system(size: size.height < 42 ? 9 : 10, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if size.height >= 44 && size.width >= 56 {
                    Text(resText)
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
        }
        .frame(width: max(18, size.width), height: max(16, size.height))
    }

    private func windowsDisplayCluster(rect: ScreenRect, size: CGSize, isDragging: Bool) -> some View {
        let clusterW = max(22.0, size.width)
        let clusterH = max(18.0, size.height)
        let mons = windowsTopology.monitors

        if mons.count <= 1 {
            return AnyView(
                windowsSingleCard(
                    title: "Windows",
                    resText: "\(Int(rect.width))×\(Int(rect.height))",
                    isPrimary: true,
                    showDragHint: true,
                    size: CGSize(width: clusterW, height: clusterH),
                    isDragging: isDragging
                )
            )
        }

        let scaleX = clusterW / Double(max(1, windowsTopology.virtualWidth))
        let scaleY = clusterH / Double(max(1, windowsTopology.virtualHeight))

        return AnyView(
            ZStack(alignment: .topLeading) {
                ForEach(Array(mons.enumerated()), id: \.offset) { idx, mon in
                    let mw = max(16.0, Double(mon.width) * scaleX)
                    let mh = max(14.0, Double(mon.height) * scaleY)
                    let mx = Double(mon.x) * scaleX
                    let my = Double(mon.y) * scaleY
                    windowsSingleCard(
                        title: "Win \(idx + 1)",
                        resText: "\(mon.width)×\(mon.height)",
                        isPrimary: mon.isPrimary,
                        showDragHint: false,
                        size: CGSize(width: mw, height: mh),
                        isDragging: isDragging
                    )
                    .position(x: mx + mw / 2.0, y: my + mh / 2.0)
                }
            }
            .frame(width: clusterW, height: clusterH)
        )
    }

    private func windowsSingleCard(
        title: String,
        resText: String,
        isPrimary: Bool,
        showDragHint: Bool,
        size: CGSize,
        isDragging: Bool
    ) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 5)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.accentColor.opacity(isDragging ? 0.65 : 0.45),
                            Color.blue.opacity(isDragging ? 0.55 : 0.35)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(Color.cyan.opacity(isDragging ? 1.0 : 0.85), lineWidth: isDragging ? 2 : 1.5)
                )

            if isPrimary && size.height >= 24 {
                Rectangle()
                    .fill(Color.cyan.opacity(0.85))
                    .frame(height: 3)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
            }

            VStack(spacing: 1) {
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: size.height < 42 ? 8 : 9.5, weight: .semibold))
                    Text(title)
                        .font(.system(size: size.height < 42 ? 8.5 : 10, weight: .bold))
                }
                if size.height >= 38 && size.width >= 52 {
                    Text(resText)
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
                if showDragHint && size.height >= 56 && size.width >= 76 {
                    Text("Drag to position")
                        .font(.system(size: 8))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
        }
        .frame(width: size.width, height: size.height)
        .shadow(color: Color.accentColor.opacity(isDragging ? 0.5 : 0.25), radius: isDragging ? 8 : 4)
    }

    private func seamHighlight(seam: SharedSeam, layout: CanvasLayout) -> some View {
        if seam.isVertical {
            let p1 = layout.mapPoint(x: seam.fixedCoord, y: seam.start)
            let p2 = layout.mapPoint(x: seam.fixedCoord, y: seam.end)
            let length = max(4, p2.y - p1.y)
            return AnyView(
                Capsule()
                    .fill(Color.cyan)
                    .frame(width: 3.5, height: length)
                    .shadow(color: Color.cyan, radius: 5)
                    .position(x: p1.x, y: (p1.y + p2.y) / 2)
                    .allowsHitTesting(false)
            )
        } else {
            let p1 = layout.mapPoint(x: seam.start, y: seam.fixedCoord)
            let p2 = layout.mapPoint(x: seam.end, y: seam.fixedCoord)
            let length = max(4, p2.x - p1.x)
            return AnyView(
                Capsule()
                    .fill(Color.cyan)
                    .frame(width: length, height: 3.5)
                    .shadow(color: Color.cyan, radius: 5)
                    .position(x: (p1.x + p2.x) / 2, y: p1.y)
                    .allowsHitTesting(false)
            )
        }
    }

    private struct CanvasLayout {
        let scale: Double
        let offsetX: Double
        let offsetY: Double
        let bboxMinX: Double
        let bboxMinY: Double

        func mapPoint(x: Double, y: Double) -> CGPoint {
            CGPoint(
                x: offsetX + (x - bboxMinX) * scale,
                y: offsetY + (y - bboxMinY) * scale
            )
        }

        func mapRect(_ r: ScreenRect) -> CGRect {
            let tl = mapPoint(x: r.minX, y: r.minY)
            return CGRect(
                x: tl.x,
                y: tl.y,
                width: r.width * scale,
                height: r.height * scale
            )
        }
    }

    private func computeLayout(in size: CGSize, winRect: ScreenRect) -> CanvasLayout {
        let all = macDisplays + [winRect]
        let bbox = EdgeNavigator.boundingBox(of: all)
            ?? ScreenRect(minX: 0, minY: 0, width: 3360, height: 1080)

        let pad: Double = 14.0
        let availW = max(20.0, Double(size.width) - pad * 2)
        let availH = max(20.0, Double(size.height) - pad * 2)

        let scale = min(availW / max(1.0, bbox.width), availH / max(1.0, bbox.height))
        let usedW = bbox.width * scale
        let usedH = bbox.height * scale

        let offsetX = (Double(size.width) - usedW) / 2.0
        let offsetY = (Double(size.height) - usedH) / 2.0

        return CanvasLayout(
            scale: scale,
            offsetX: offsetX,
            offsetY: offsetY,
            bboxMinX: bbox.minX,
            bboxMinY: bbox.minY
        )
    }
}
