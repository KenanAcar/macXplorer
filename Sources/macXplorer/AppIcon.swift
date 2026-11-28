import AppKit

/// The app icon is drawn in code so the project needs no binary assets.
enum AppIcon {
    static func draw(in r: NSRect) {
        let s = r.width
        let inset = s * 0.09
        let body = r.insetBy(dx: inset, dy: inset)
        let bg = NSBezierPath(roundedRect: body, xRadius: s * 0.19, yRadius: s * 0.19)
        NSGradient(starting: NSColor(calibratedRed: 0.08, green: 0.22, blue: 0.55, alpha: 1),
                   ending: NSColor(calibratedRed: 0.20, green: 0.52, blue: 0.95, alpha: 1))!
            .draw(in: bg, angle: 90)

        // Two panels
        let pad = s * 0.08, gap = s * 0.05
        let top = body.maxY - pad - s * 0.06
        let pw = (body.width - 2 * pad - gap) / 2
        let ph = top - (body.minY + pad)
        for i in 0..<2 {
            let x = body.minX + pad + CGFloat(i) * (pw + gap)
            let panel = NSBezierPath(roundedRect: NSRect(x: x, y: body.minY + pad, width: pw, height: ph),
                                     xRadius: s * 0.03, yRadius: s * 0.03)
            NSColor(white: 1, alpha: 0.92).setFill()
            panel.fill()
            // file rows
            NSColor(calibratedRed: 0.20, green: 0.45, blue: 0.85, alpha: 0.35).setFill()
            for row in 0..<5 {
                let ry = top - s * 0.07 - CGFloat(row) * s * 0.085
                NSBezierPath(roundedRect: NSRect(x: x + s * 0.035, y: ry, width: pw * (row % 2 == 0 ? 0.7 : 0.5),
                                                 height: s * 0.035), xRadius: s * 0.01, yRadius: s * 0.01).fill()
            }
        }
        // Arrow between panels
        let cx = r.midX, cy = body.minY + pad + ph * 0.28
        let a = NSBezierPath()
        let w = s * 0.16, h = s * 0.12
        a.move(to: NSPoint(x: cx - w, y: cy - h * 0.25))
        a.line(to: NSPoint(x: cx + w * 0.2, y: cy - h * 0.25))
        a.line(to: NSPoint(x: cx + w * 0.2, y: cy - h * 0.6))
        a.line(to: NSPoint(x: cx + w, y: cy))
        a.line(to: NSPoint(x: cx + w * 0.2, y: cy + h * 0.6))
        a.line(to: NSPoint(x: cx + w * 0.2, y: cy + h * 0.25))
        a.line(to: NSPoint(x: cx - w, y: cy + h * 0.25))
        a.close()
        NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.10, alpha: 1).setFill()
        a.fill()
        NSColor(white: 1, alpha: 0.9).setStroke()
        a.lineWidth = max(1, s * 0.012)
        a.stroke()
    }

    static func image(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            draw(in: rect); return true
        }
    }

    static func png(pixels: Int) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    /// Writes an .iconset folder (used by build.sh to make AppIcon.icns).
    static func exportIconset(to dir: String) throws {
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                try png(pixels: base * scale)?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
    }
}
