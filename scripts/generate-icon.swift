#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

func drawIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS Big Sur+ icon canvas margin (~9.7% inset on each side)
    let inset = size * 0.097
    let tileRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = tileRect.width * 0.225
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle outer shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.035,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.32)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(red: 0.07, green: 0.11, blue: 0.24, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Background gradient fill inside squircle
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.16, green: 0.30, blue: 0.68, alpha: 1.0),
        CGColor(red: 0.09, green: 0.16, blue: 0.39, alpha: 1.0),
        CGColor(red: 0.05, green: 0.08, blue: 0.20, alpha: 1.0)
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: tileRect.minX, y: tileRect.maxY),
            end: CGPoint(x: tileRect.maxX, y: tileRect.minY),
            options: []
        )
    }

    // Subtle radial top-left glow
    let glowColors = [
        CGColor(red: 0.35, green: 0.65, blue: 1.0, alpha: 0.28),
        CGColor(red: 0.35, green: 0.65, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: tileRect.minX + tileRect.width * 0.28, y: tileRect.maxY - tileRect.height * 0.18),
            startRadius: 0,
            endCenter: CGPoint(x: tileRect.minX + tileRect.width * 0.28, y: tileRect.maxY - tileRect.height * 0.18),
            endRadius: tileRect.width * 0.72,
            options: []
        )
    }

    // Inner layout zones (Main + Stack FancyZones silhouette)
    let pad = tileRect.width * 0.135
    let gap = tileRect.width * 0.055
    let innerRect = tileRect.insetBy(dx: pad, dy: pad)
    let zoneRadius = tileRect.width * 0.07

    let leftW = (innerRect.width - gap) * 0.54
    let rightW = innerRect.width - gap - leftW
    let rightTopH = (innerRect.height - gap) * 0.52
    let rightBottomH = innerRect.height - gap - rightTopH

    // Coordinates in CGContext (bottom-left origin)
    let leftZone = CGRect(x: innerRect.minX, y: innerRect.minY, width: leftW, height: innerRect.height)
    let rightBottomZone = CGRect(x: innerRect.minX + leftW + gap, y: innerRect.minY, width: rightW, height: rightBottomH)
    let rightTopZone = CGRect(x: innerRect.minX + leftW + gap, y: innerRect.minY + rightBottomH + gap, width: rightW, height: rightTopH)

    func drawFrostedZone(_ rect: CGRect, highlight: Bool) {
        let path = CGPath(roundedRect: rect, cornerWidth: zoneRadius, cornerHeight: zoneRadius, transform: nil)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        if highlight {
            let activeColors = [
                CGColor(red: 0.34, green: 0.82, blue: 1.0, alpha: 1.0),
                CGColor(red: 0.12, green: 0.52, blue: 0.98, alpha: 1.0)
            ] as CFArray
            if let grad = CGGradient(colorsSpace: colorSpace, colors: activeColors, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: rect.minX, y: rect.maxY),
                    end: CGPoint(x: rect.maxX, y: rect.minY),
                    options: []
                )
            }
        } else {
            let glassColors = [
                CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.30),
                CGColor(red: 0.85, green: 0.92, blue: 1.0, alpha: 0.15)
            ] as CFArray
            if let grad = CGGradient(colorsSpace: colorSpace, colors: glassColors, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: rect.minX, y: rect.maxY),
                    end: CGPoint(x: rect.maxX, y: rect.minY),
                    options: []
                )
            }
        }

        ctx.restoreGState()

        // Crisp border stroke
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setLineWidth(max(1.0, size * 0.012))
        ctx.setStrokeColor(
            highlight
                ? CGColor(red: 0.82, green: 0.96, blue: 1.0, alpha: 0.95)
                : CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.42)
        )
        ctx.strokePath()
        ctx.restoreGState()
    }

    drawFrostedZone(leftZone, highlight: false)
    drawFrostedZone(rightBottomZone, highlight: false)
    drawFrostedZone(rightTopZone, highlight: true)

    // Subtle top bevel rim inside squircle
    ctx.addPath(tilePath)
    ctx.setLineWidth(max(1.0, size * 0.01))
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.24))
    ctx.strokePath()

    ctx.restoreGState()
    image.unlockFocus()
    return image
}

func pngData(_ image: NSImage, pixels: Int) throws -> Data {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    return data
}

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources")
let iconsetDir = outputDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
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

var pngBySize: [Int: Data] = [:]
for (filename, px) in specs {
    let data: Data
    if let cached = pngBySize[px] {
        data = cached
    } else {
        let img = drawIcon(size: CGFloat(px))
        data = try pngData(img, pixels: px)
        pngBySize[px] = data
    }
    try data.write(to: iconsetDir.appendingPathComponent(filename))
}

// Pack standard macOS ICNS container with all 1x and @2x PNG representations.
let icnsChunks: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
    ("ic11", 32),
    ("ic12", 64),
    ("ic13", 256),
    ("ic14", 512)
]

var body = Data()
for (fourCC, px) in icnsChunks {
    guard let payload = pngBySize[px], let typeBytes = fourCC.data(using: .ascii) else { continue }
    body.append(typeBytes)
    appendUInt32BE(UInt32(8 + payload.count), to: &body)
    body.append(payload)
}

var icnsData = Data("icns".utf8)
appendUInt32BE(UInt32(8 + body.count), to: &icnsData)
icnsData.append(body)

let icnsURL = outputDir.appendingPathComponent("AppIcon.icns")
try icnsData.write(to: icnsURL)
print("Generated AppIcon.icns (\(icnsData.count) bytes) at \(icnsURL.path)")
