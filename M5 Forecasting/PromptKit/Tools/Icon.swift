import AppKit

// The app icon uses the same cursor and red square as the workspace.
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let n = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(n)/1024, y: CGFloat(n)/1024)
        NSColor.black.setFill()
        let shape = NSBezierPath(roundedRect: NSRect(x: 96, y: 96, width: 832, height: 832), xRadius: 185, yRadius: 185)
        shape.fill()
        NSColor(white: 0.28, alpha: 1).setStroke()
        shape.lineWidth = 9
        shape.stroke()
        let glyph = NSBezierPath()
        glyph.move(to: NSPoint(x: 288, y: 697))
        glyph.line(to: NSPoint(x: 477, y: 512))
        glyph.line(to: NSPoint(x: 288, y: 327))
        glyph.lineWidth = 66
        NSColor.white.setStroke()
        glyph.stroke()
        NSColor(srgbRed: 1, green: 0.333, blue: 0.3, alpha: 1).setFill()
        NSRect(x: 556, y: 308, width: 201, height: 65).fill()
        NSGraphicsContext.restoreGraphicsState()
        let path = ".build/AppIcon.iconset/icon_\(size)x\(size)" + (scale == 1 ? "" : "@2x") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
