#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let fileManager = FileManager.default
let rootDir = URL(fileURLWithPath: fileManager.currentDirectoryPath)
let resourcesDir = rootDir.appendingPathComponent("Resources")
let iconsetDir = rootDir.appendingPathComponent("AppIcon.iconset")
let outputIcns = resourcesDir.appendingPathComponent("AppIcon.icns")

try fileManager.createDirectory(at: resourcesDir, withIntermediateDirectories: true)
if fileManager.fileExists(atPath: iconsetDir.path) {
    try fileManager.removeItem(at: iconsetDir)
}
try fileManager.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )
    guard let rep = rep, let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        return nil
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    let s = CGFloat(pixelSize) / 1024.0
    ctx.scaleBy(x: s, y: s)

    ctx.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))

    // Apple HIG squircle bounds (centered with 96px margin on 1024x1024 canvas)
    let iconRect = CGRect(x: 96, y: 96, width: 832, height: 832)
    let squircle = CGPath(roundedRect: iconRect, cornerWidth: 186, cornerHeight: 186, transform: nil)

    // Outer drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.34))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.06, green: 0.25, blue: 0.65, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Background rich Universal Control blue gradient
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.06, green: 0.22, blue: 0.66, alpha: 1.0), // Deep royal blue (bottom)
        CGColor(red: 0.04, green: 0.52, blue: 1.00, alpha: 1.0), // Apple vibrant blue (mid)
        CGColor(red: 0.20, green: 0.78, blue: 1.00, alpha: 1.0)  // Bright cyan accent (top)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: 512, y: 96),
            end: CGPoint(x: 512, y: 928),
            options: []
        )
    }

    // Subtle radial glow behind seam
    let glowColors = [
        CGColor(red: 0.48, green: 0.92, blue: 1.0, alpha: 0.42),
        CGColor(red: 0.48, green: 0.92, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glowGrad,
            startCenter: CGPoint(x: 512, y: 520),
            startRadius: 10,
            endCenter: CGPoint(x: 512, y: 520),
            endRadius: 340,
            options: []
        )
    }

    // Left display (Mac laptop/display)
    let leftRect = CGRect(x: 184, y: 360, width: 296, height: 248)
    let leftPath = CGPath(roundedRect: leftRect, cornerWidth: 26, cornerHeight: 26, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: CGColor(red: 0, green: 0.08, blue: 0.25, alpha: 0.28))
    ctx.addPath(leftPath)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.20))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(leftPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.88))
    ctx.setLineWidth(12)
    ctx.strokePath()

    // Tiny laptop base under left display
    let basePath = CGPath(roundedRect: CGRect(x: 158, y: 326, width: 348, height: 18), cornerWidth: 9, cornerHeight: 9, transform: nil)
    ctx.addPath(basePath)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.72))
    ctx.fillPath()

    // Right display (Windows monitor)
    let rightRect = CGRect(x: 524, y: 332, width: 318, height: 356)
    let rightPath = CGPath(roundedRect: rightRect, cornerWidth: 28, cornerHeight: 28, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: CGColor(red: 0, green: 0.08, blue: 0.25, alpha: 0.28))
    ctx.addPath(rightPath)
    ctx.setFillColor(CGColor(red: 0.86, green: 0.97, blue: 1.0, alpha: 0.22))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(rightPath)
    ctx.setStrokeColor(CGColor(red: 0.56, green: 0.95, blue: 1.0, alpha: 0.95))
    ctx.setLineWidth(12)
    ctx.strokePath()

    // Monitor stand under right display
    let neckPath = CGPath(roundedRect: CGRect(x: 660, y: 286, width: 46, height: 42), cornerWidth: 6, cornerHeight: 6, transform: nil)
    ctx.addPath(neckPath)
    ctx.setFillColor(CGColor(red: 0.85, green: 0.96, blue: 1.0, alpha: 0.75))
    ctx.fillPath()
    let footPath = CGPath(roundedRect: CGRect(x: 606, y: 274, width: 154, height: 16), cornerWidth: 8, cornerHeight: 8, transform: nil)
    ctx.addPath(footPath)
    ctx.setFillColor(CGColor(red: 0.85, green: 0.96, blue: 1.0, alpha: 0.85))
    ctx.fillPath()

    // Glowing cyan bridge along the crossing seam between displays
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 22, color: CGColor(red: 0.35, green: 0.96, blue: 1.0, alpha: 1.0))
    let seamBar = CGPath(roundedRect: CGRect(x: 496, y: 372, width: 12, height: 224), cornerWidth: 6, cornerHeight: 6, transform: nil)
    ctx.addPath(seamBar)
    ctx.setFillColor(CGColor(red: 0.65, green: 0.98, blue: 1.0, alpha: 0.98))
    ctx.fillPath()
    ctx.restoreGState()

    // Crisp macOS-style pointer arrow crossing the seam from Left to Right
    // Coordinates in CG space (Y-up: tip at top-left-ish of pointer, pointing toward Windows)
    let pointer = CGMutablePath()
    pointer.move(to: CGPoint(x: 428, y: 590))    // Tip
    pointer.addLine(to: CGPoint(x: 428, y: 356)) // Left vertical edge down
    pointer.addLine(to: CGPoint(x: 484, y: 412)) // Inner notch left
    pointer.addLine(to: CGPoint(x: 528, y: 320)) // Stem bottom-left
    pointer.addLine(to: CGPoint(x: 564, y: 336)) // Stem bottom-right
    pointer.addLine(to: CGPoint(x: 520, y: 428)) // Inner notch right
    pointer.addLine(to: CGPoint(x: 596, y: 434)) // Right wing
    pointer.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 20, color: CGColor(red: 0.02, green: 0.08, blue: 0.22, alpha: 0.55))
    ctx.addPath(pointer)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(pointer)
    ctx.setStrokeColor(CGColor(red: 0.08, green: 0.14, blue: 0.28, alpha: 0.92))
    ctx.setLineWidth(14)
    ctx.setLineJoin(.round)
    ctx.strokePath()

    ctx.addPath(pointer)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.fillPath()

    // Specular rim highlight inside squircle
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.28))
    ctx.setLineWidth(4)
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:])
}

let sizes: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for item in sizes {
    guard let pngData = renderIcon(pixelSize: item.px) else {
        fputs("Failed to render icon size \(item.px)\n", stderr)
        exit(1)
    }
    try pngData.write(to: iconsetDir.appendingPathComponent(item.name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", outputIcns.path]
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    fputs("iconutil failed with exit code \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}

try? fileManager.removeItem(at: iconsetDir)
print("Generated icon at: \(outputIcns.path)")
