#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent().path

func drawScrollBreakIcon(size: Int, squircleInsetRatio: CGFloat) -> NSBitmapImageRep {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let nsContext = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsContext
    let ctx = nsContext.cgContext

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * squircleInsetRatio
    let tileRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = squircleInsetRatio > 0 ? tileRect.width * 0.225 : 0

    let tilePath = CGPath(
        roundedRect: tileRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )

    // Subtle macOS icon drop shadow when inset > 0
    if squircleInsetRatio > 0 {
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.018),
            blur: s * 0.035,
            color: NSColor.black.withAlphaComponent(0.45).cgColor
        )
        ctx.addPath(tilePath)
        ctx.setFillColor(NSColor(calibratedRed: 0.055, green: 0.067, blue: 0.095, alpha: 1.0).cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    // Clip to rounded tile (or full square for iOS)
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Base dark obsidian gradient
    let cs = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.045, green: 0.055, blue: 0.082, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.085, green: 0.105, blue: 0.155, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.050, green: 0.060, blue: 0.090, alpha: 1.0).cgColor,
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: tileRect.minX, y: tileRect.minY),
            end: CGPoint(x: tileRect.maxX, y: tileRect.maxY),
            options: []
        )
    }

    // Ambient top radial glow (Liquid Glass light source)
    let glowColors = [
        NSColor(calibratedRed: 0.357, green: 0.486, blue: 0.980, alpha: 0.34).cgColor,
        NSColor(calibratedRed: 0.243, green: 0.812, blue: 0.557, alpha: 0.10).cgColor,
        NSColor.clear.cgColor,
    ] as CFArray
    if let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawRadialGradient(
            glowGrad,
            startCenter: CGPoint(x: tileRect.midX, y: tileRect.maxY - tileRect.height * 0.18),
            startRadius: 0,
            endCenter: CGPoint(x: tileRect.midX, y: tileRect.midY),
            endRadius: tileRect.width * 0.62,
            options: []
        )
    }

    // Inner glass specular rim
    if squircleInsetRatio > 0 {
        ctx.addPath(tilePath)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(max(1.0, tileRect.width * 0.012))
        ctx.strokePath()
    }

    let center = CGPoint(x: tileRect.midX, y: tileRect.midY)
    let ringRadius = tileRect.width * 0.295
    let ringWidth = tileRect.width * 0.068

    // Subtle track circle
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.11).cgColor)
    ctx.setLineWidth(ringWidth)
    ctx.setLineCap(.round)
    ctx.strokePath()

    // Active focus arc (270 degrees, indigo -> emerald)
    let arcPath = CGMutablePath()
    arcPath.addArc(
        center: center,
        radius: ringRadius,
        startAngle: .pi * 0.5,
        endAngle: -.pi * 0.92,
        clockwise: true
    )
    let strokedArc = arcPath.copy(
        strokingWithWidth: ringWidth,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 10
    )
    ctx.saveGState()
    ctx.addPath(strokedArc)
    ctx.clip()
    let arcColors = [
        NSColor(calibratedRed: 0.357, green: 0.486, blue: 0.980, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.243, green: 0.812, blue: 0.557, alpha: 1.0).cgColor,
    ] as CFArray
    if let arcGrad = CGGradient(colorsSpace: cs, colors: arcColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            arcGrad,
            start: CGPoint(x: center.x - ringRadius, y: center.y + ringRadius),
            end: CGPoint(x: center.x + ringRadius, y: center.y - ringRadius),
            options: []
        )
    }
    ctx.restoreGState()

    // Center "ScrollBreak" pause-shield glyph (two crisp vertical glass pills)
    let barWidth = tileRect.width * 0.062
    let barHeight = tileRect.width * 0.22
    let barGap = tileRect.width * 0.056
    let leftBar = CGRect(
        x: center.x - barGap / 2 - barWidth,
        y: center.y - barHeight / 2,
        width: barWidth,
        height: barHeight
    )
    let rightBar = CGRect(
        x: center.x + barGap / 2,
        y: center.y - barHeight / 2,
        width: barWidth,
        height: barHeight
    )
    for barRect in [leftBar, rightBar] {
        let barPath = CGPath(
            roundedRect: barRect,
            cornerWidth: barWidth / 2,
            cornerHeight: barWidth / 2,
            transform: nil
        )
        ctx.addPath(barPath)
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.94).cgColor)
        ctx.fillPath()
    }

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func savePNG(_ rep: NSBitmapImageRep, to path: String) throws {
    let url = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: url)
}

// 1. macOS Assets.xcassets/AppIcon.appiconset
let macAppIconDir = "\(root)/ScrollBreak-Mac/Resources/Assets.xcassets/AppIcon.appiconset"
let macSizes: [(String, Int, String, String)] = [
    ("icon_16x16.png", 16, "16x16", "1x"),
    ("icon_16x16@2x.png", 32, "16x16", "2x"),
    ("icon_32x32.png", 32, "32x32", "1x"),
    ("icon_32x32@2x.png", 64, "32x32", "2x"),
    ("icon_128x128.png", 128, "128x128", "1x"),
    ("icon_128x128@2x.png", 256, "128x128", "2x"),
    ("icon_256x256.png", 256, "256x256", "1x"),
    ("icon_256x256@2x.png", 512, "256x256", "2x"),
    ("icon_512x512.png", 512, "512x512", "1x"),
    ("icon_512x512@2x.png", 1024, "512x512", "2x"),
]

var macImagesJSON: [[String: String]] = []
for (filename, px, pt, scale) in macSizes {
    let rep = drawScrollBreakIcon(size: px, squircleInsetRatio: 0.095)
    try savePNG(rep, to: "\(macAppIconDir)/\(filename)")
    macImagesJSON.append([
        "filename": filename,
        "idiom": "mac",
        "scale": scale,
        "size": pt,
    ])
}

let macContents: [String: Any] = [
    "images": macImagesJSON,
    "info": ["author": "xcode", "version": 1]
]
try JSONSerialization.data(withJSONObject: macContents, options: [.prettyPrinted, .sortedKeys])
    .write(to: URL(fileURLWithPath: "\(macAppIconDir)/Contents.json"))
try JSONSerialization.data(withJSONObject: ["info": ["author": "xcode", "version": 1]], options: [.prettyPrinted])
    .write(to: URL(fileURLWithPath: "\(root)/ScrollBreak-Mac/Resources/Assets.xcassets/Contents.json"))

// 2. iOS Assets.xcassets/AppIcon.appiconset (1024x1024 full-bleed)
let iosAppIconDir = "\(root)/ScrollBreak-iOS/Resources/Assets.xcassets/AppIcon.appiconset"
let iosRep = drawScrollBreakIcon(size: 1024, squircleInsetRatio: 0.0)
try savePNG(iosRep, to: "\(iosAppIconDir)/AppIcon-1024.png")
let iosContents: [String: Any] = [
    "images": [
        [
            "filename": "AppIcon-1024.png",
            "idiom": "universal",
            "platform": "ios",
            "size": "1024x1024"
        ]
    ],
    "info": ["author": "xcode", "version": 1]
]
try JSONSerialization.data(withJSONObject: iosContents, options: [.prettyPrinted, .sortedKeys])
    .write(to: URL(fileURLWithPath: "\(iosAppIconDir)/Contents.json"))
try JSONSerialization.data(withJSONObject: ["info": ["author": "xcode", "version": 1]], options: [.prettyPrinted])
    .write(to: URL(fileURLWithPath: "\(root)/ScrollBreak-iOS/Resources/Assets.xcassets/Contents.json"))

// 3. Browser Extensions matching icons
for folder in ["WebExtension", "ChromeExtension"] {
    for sz in [48, 96, 128, 256, 512] {
        let rep = drawScrollBreakIcon(size: sz, squircleInsetRatio: 0.06)
        try savePNG(rep, to: "\(root)/BrowserExtensions/\(folder)/images/icon-\(sz).png")
    }
}

print("GENERATED_ALL_ICONS_OK")
