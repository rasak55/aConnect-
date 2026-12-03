#!/usr/bin/env swift
import Foundation
import AppKit
import CoreGraphics

let size: CGFloat = 1024
let outputDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("assets")
try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
let pngURL = outputDir.appendingPathComponent("AppIcon-1024.png")

let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: Int(size),
    height: Int(size),
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Failed to create CGContext")
}

// Clear transparent canvas
ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))

// macOS Big Sur / Sequoia / Tahoe standard icon grid: ~824x824 centered in 1024x1024
let inset: CGFloat = 100
let iconRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let cornerRadius: CGFloat = 185

func squirclePath(in rect: CGRect, radius: CGFloat) -> CGPath {
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

let bgPath = squirclePath(in: iconRect, radius: cornerRadius)

// 1. Soft ambient drop shadow under the icon
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor.black.withAlphaComponent(0.32).cgColor)
ctx.addPath(bgPath)
ctx.setFillColor(NSColor(calibratedRed: 0.06, green: 0.14, blue: 0.28, alpha: 1.0).cgColor)
ctx.fillPath()
ctx.restoreGState()

// Clip to icon squircle for all interior layers
ctx.saveGState()
ctx.addPath(bgPath)
ctx.clip()

// 2. Rich diagonal base gradient (Deep Indigo -> Ocean Teal -> Vibrant Android Emerald)
let baseColors = [
    NSColor(calibratedRed: 0.05, green: 0.11, blue: 0.27, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.04, green: 0.34, blue: 0.46, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.08, green: 0.72, blue: 0.48, alpha: 1.0).cgColor
] as CFArray
if let baseGrad = CGGradient(colorsSpace: colorSpace, colors: baseColors, locations: [0.0, 0.52, 1.0]) {
    ctx.drawLinearGradient(
        baseGrad,
        start: CGPoint(x: iconRect.minX, y: iconRect.maxY),
        end: CGPoint(x: iconRect.maxX, y: iconRect.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
}

// 3. Soft radial glow accents (top-left cool cyan, bottom-right mint green)
ctx.saveGState()
let topGlowColors = [
    NSColor(calibratedRed: 0.25, green: 0.78, blue: 1.0, alpha: 0.38).cgColor,
    NSColor(calibratedRed: 0.25, green: 0.78, blue: 1.0, alpha: 0.0).cgColor
] as CFArray
if let topGlow = CGGradient(colorsSpace: colorSpace, colors: topGlowColors, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
        topGlow,
        startCenter: CGPoint(x: iconRect.minX + 180, y: iconRect.maxY - 140),
        startRadius: 0,
        endCenter: CGPoint(x: iconRect.minX + 180, y: iconRect.maxY - 140),
        endRadius: 480,
        options: [.drawsAfterEndLocation]
    )
}

let bottomGlowColors = [
    NSColor(calibratedRed: 0.30, green: 0.96, blue: 0.62, alpha: 0.42).cgColor,
    NSColor(calibratedRed: 0.30, green: 0.96, blue: 0.62, alpha: 0.0).cgColor
] as CFArray
if let bottomGlow = CGGradient(colorsSpace: colorSpace, colors: bottomGlowColors, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
        bottomGlow,
        startCenter: CGPoint(x: iconRect.maxX - 160, y: iconRect.minY + 150),
        startRadius: 0,
        endCenter: CGPoint(x: iconRect.maxX - 160, y: iconRect.minY + 150),
        endRadius: 440,
        options: [.drawsAfterEndLocation]
    )
}
ctx.restoreGState()

// 4. Subtle glossy top glass reflection arc
ctx.saveGState()
let glossRect = CGRect(x: iconRect.minX - 120, y: iconRect.midY + 60, width: iconRect.width + 240, height: iconRect.height * 0.75)
ctx.addEllipse(in: glossRect)
let glossColors = [
    NSColor.white.withAlphaComponent(0.18).cgColor,
    NSColor.white.withAlphaComponent(0.02).cgColor
] as CFArray
ctx.clip()
if let glossGrad = CGGradient(colorsSpace: colorSpace, colors: glossColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        glossGrad,
        start: CGPoint(x: iconRect.midX, y: iconRect.maxY),
        end: CGPoint(x: iconRect.midX, y: iconRect.midY + 60),
        options: []
    )
}
ctx.restoreGState()

// 5. Frosted glass central medallion (subtle translucent rounded square)
let badgeSize: CGFloat = 540
let badgeRect = CGRect(
    x: (size - badgeSize) / 2,
    y: (size - badgeSize) / 2,
    width: badgeSize,
    height: badgeSize
)
let badgePath = squirclePath(in: badgeRect, radius: 132)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: NSColor.black.withAlphaComponent(0.24).cgColor)
ctx.addPath(badgePath)
ctx.setFillColor(NSColor.white.withAlphaComponent(0.14).cgColor)
ctx.fillPath()
ctx.restoreGState()

// Frosted badge subtle top-to-bottom sheen
ctx.saveGState()
ctx.addPath(badgePath)
ctx.clip()
let badgeSheen = [
    NSColor.white.withAlphaComponent(0.24).cgColor,
    NSColor.white.withAlphaComponent(0.06).cgColor
] as CFArray
if let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: badgeSheen, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        sheenGrad,
        start: CGPoint(x: badgeRect.midX, y: badgeRect.maxY),
        end: CGPoint(x: badgeRect.midX, y: badgeRect.minY),
        options: []
    )
}
ctx.restoreGState()

// Frosted badge border highlight
ctx.saveGState()
ctx.addPath(badgePath)
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.32).cgColor)
ctx.setLineWidth(3.0)
ctx.strokePath()
ctx.restoreGState()

// 6. Central Emblem: Stylized Bidirectional Transfer Arrows + Android Dome & USB Accent
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: NSColor.black.withAlphaComponent(0.26).cgColor)

// 6a. Stylized Android dome (top center)
let domeCenterX: CGFloat = size / 2
let domeBaseY: CGFloat = size / 2 + 78
let domeRadius: CGFloat = 104

let domePath = CGMutablePath()
domePath.addArc(center: CGPoint(x: domeCenterX, y: domeBaseY), radius: domeRadius, startAngle: 0, endAngle: .pi, clockwise: false)
domePath.closeSubpath()

ctx.addPath(domePath)
ctx.setFillColor(NSColor(calibratedRed: 0.42, green: 0.96, blue: 0.66, alpha: 1.0).cgColor)
ctx.fillPath()

// Antennas
ctx.setStrokeColor(NSColor(calibratedRed: 0.42, green: 0.96, blue: 0.66, alpha: 1.0).cgColor)
ctx.setLineWidth(14)
ctx.setLineCap(.round)

// Left antenna
ctx.move(to: CGPoint(x: domeCenterX - 46, y: domeBaseY + 86))
ctx.addLine(to: CGPoint(x: domeCenterX - 80, y: domeBaseY + 136))
// Right antenna
ctx.move(to: CGPoint(x: domeCenterX + 46, y: domeBaseY + 86))
ctx.addLine(to: CGPoint(x: domeCenterX + 80, y: domeBaseY + 136))
ctx.strokePath()

// Android eyes (cutout dark teal dots)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 0, color: nil)
let eyeRadius: CGFloat = 11.5
ctx.setFillColor(NSColor(calibratedRed: 0.05, green: 0.25, blue: 0.35, alpha: 1.0).cgColor)
ctx.fillEllipse(in: CGRect(x: domeCenterX - 44 - eyeRadius, y: domeBaseY + 34 - eyeRadius, width: eyeRadius * 2, height: eyeRadius * 2))
ctx.fillEllipse(in: CGRect(x: domeCenterX + 44 - eyeRadius, y: domeBaseY + 34 - eyeRadius, width: eyeRadius * 2, height: eyeRadius * 2))
ctx.restoreGState()

// 6b. Crisp White Bidirectional Transfer Arrows (Mac <-> Android)
func drawArrow(from startX: CGFloat, to endX: CGFloat, y: CGFloat, headSize: CGFloat, lineWidth: CGFloat, color: CGColor) {
    let dir: CGFloat = endX > startX ? 1 : -1
    ctx.saveGState()
    ctx.setStrokeColor(color)
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    // Shaft
    ctx.move(to: CGPoint(x: startX, y: y))
    ctx.addLine(to: CGPoint(x: endX - dir * 8, y: y))
    ctx.strokePath()

    // Arrowhead
    ctx.move(to: CGPoint(x: endX - dir * headSize, y: y + headSize * 0.72))
    ctx.addLine(to: CGPoint(x: endX, y: y))
    ctx.addLine(to: CGPoint(x: endX - dir * headSize, y: y - headSize * 0.72))
    ctx.strokePath()
    ctx.restoreGState()
}

// Top arrow (Left -> Right, pure white)
drawArrow(
    from: size / 2 - 148,
    to: size / 2 + 148,
    y: size / 2 - 10,
    headSize: 48,
    lineWidth: 28,
    color: NSColor.white.cgColor
)

// Bottom arrow (Right -> Left, luminous soft cyan-white)
drawArrow(
    from: size / 2 + 148,
    to: size / 2 - 148,
    y: size / 2 - 118,
    headSize: 48,
    lineWidth: 28,
    color: NSColor(calibratedRed: 0.78, green: 0.97, blue: 1.0, alpha: 0.96).cgColor
)

// 6c. Sleek '+' Accent Badge in top-right corner of the frosted medallion
let plusCenter = CGPoint(x: badgeRect.maxX - 46, y: badgeRect.maxY - 46)
let plusCircleRadius: CGFloat = 52

ctx.saveGState()
ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.85, blue: 0.56, alpha: 1.0).cgColor)
ctx.fillEllipse(in: CGRect(
    x: plusCenter.x - plusCircleRadius,
    y: plusCenter.y - plusCircleRadius,
    width: plusCircleRadius * 2,
    height: plusCircleRadius * 2
))
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
ctx.setLineWidth(4)
ctx.strokeEllipse(in: CGRect(
    x: plusCenter.x - plusCircleRadius,
    y: plusCenter.y - plusCircleRadius,
    width: plusCircleRadius * 2,
    height: plusCircleRadius * 2
))

// Crisp white '+'
ctx.setStrokeColor(NSColor.white.cgColor)
ctx.setLineWidth(12)
ctx.setLineCap(.round)
let arm: CGFloat = 22
ctx.move(to: CGPoint(x: plusCenter.x - arm, y: plusCenter.y))
ctx.addLine(to: CGPoint(x: plusCenter.x + arm, y: plusCenter.y))
ctx.move(to: CGPoint(x: plusCenter.x, y: plusCenter.y - arm))
ctx.addLine(to: CGPoint(x: plusCenter.x, y: plusCenter.y + arm))
ctx.strokePath()
ctx.restoreGState()

ctx.restoreGState() // end emblem shadow

// 7. Outer inner-rim highlight (macOS glass edge)
ctx.saveGState()
let rimRect = iconRect.insetBy(dx: 2.5, dy: 2.5)
let rimPath = squirclePath(in: rimRect, radius: cornerRadius - 2.5)
ctx.addPath(rimPath)
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
ctx.setLineWidth(5)
ctx.strokePath()
ctx.restoreGState()

ctx.restoreGState() // end squircle clip

guard let cgImage = ctx.makeImage() else {
    fatalError("Failed to make CGImage")
}

let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}
try pngData.write(to: pngURL)
print("Generated icon PNG at: \(pngURL.path)")
