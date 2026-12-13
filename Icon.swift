#!/usr/bin/env swift
// Generates Elplayer.iconset/icon_NNNx@Mx.png files.
// Usage: swift Icon.swift <output-iconset-dir>
import AppKit

let dest = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/Elplayer.iconset"
try! FileManager.default.createDirectory(atPath: dest, withIntermediateDirectories: true)

func render(size: Int, scale: Int) {
    let pt = CGFloat(size)
    let px = CGFloat(size * scale)
    let img = NSImage(size: NSSize(width: px, height: px), flipped: false) { _ in
        // Background — dark gradient circle
        let r = NSRect(x: 0, y: 0, width: px, height: px)
        let path = NSBezierPath(roundedRect: r, xRadius: px * 0.22, yRadius: px * 0.22)

        // Deep indigo gradient background
        let grad = NSGradient(colors: [
            NSColor(red: 0.08, green: 0.08, blue: 0.16, alpha: 1),
            NSColor(red: 0.04, green: 0.04, blue: 0.10, alpha: 1),
        ], atLocations: [0, 1], colorSpace: .sRGB)!
        path.addClip()
        grad.draw(in: r, angle: -90)

        // Play triangle — white, slightly rounded
        let cx = px / 2, cy = px / 2
        let tw = px * 0.38, th = px * 0.46
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: cx - tw * 0.35, y: cy - th / 2))
        tri.line(to: NSPoint(x: cx + tw * 0.65, y: cy))
        tri.line(to: NSPoint(x: cx - tw * 0.35, y: cy + th / 2))
        tri.close()

        // Accent glow behind triangle
        let glowColor = NSColor(red: 0.45, green: 0.55, blue: 1.0, alpha: 0.25)
        glowColor.setFill()
        let glowPath = NSBezierPath(ovalIn: NSRect(x: cx - px*0.28, y: cy - px*0.28, width: px*0.56, height: px*0.56))
        glowPath.fill()

        NSColor.white.setFill()
        tri.fill()
        return true
    }

    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .calibratedRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    bitmap.size = NSSize(width: pt, height: pt)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    img.draw(in: NSRect(x: 0, y: 0, width: pt, height: pt))
    NSGraphicsContext.restoreGraphicsState()

    let name = scale > 1 ? "icon_\(size)x\(size)@\(scale)x.png" : "icon_\(size)x\(size).png"
    let data = bitmap.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: "\(dest)/\(name)"))
}

for s in [16, 32, 64, 128, 256, 512] {
    render(size: s, scale: 1)
    render(size: s, scale: 2)
}
print("Icon generated in \(dest)")
