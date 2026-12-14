// Draws the app icon into an .iconset folder. Usage: swift make-icon.swift <out.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let r = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let bg = NSBezierPath(roundedRect: r, xRadius: r.width * 0.225, yRadius: r.width * 0.225)
    NSGradient(colors: [NSColor(red: 0.12, green: 0.13, blue: 0.18, alpha: 1), NSColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1)])!
        .draw(in: bg, angle: -90)
    // A hand-drawn loop.
    let p = NSBezierPath()
    p.lineWidth = s * 0.075
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    let c = CGPoint(x: r.midX, y: r.midY)
    let w = r.width
    p.move(to: CGPoint(x: c.x - w * 0.3, y: c.y - w * 0.18))
    p.curve(to: CGPoint(x: c.x + w * 0.05, y: c.y + w * 0.22),
            controlPoint1: CGPoint(x: c.x - w * 0.22, y: c.y + w * 0.1), controlPoint2: CGPoint(x: c.x - w * 0.12, y: c.y + w * 0.3))
    p.curve(to: CGPoint(x: c.x + w * 0.02, y: c.y - w * 0.12),
            controlPoint1: CGPoint(x: c.x + w * 0.22, y: c.y + w * 0.14), controlPoint2: CGPoint(x: c.x + w * 0.2, y: c.y - w * 0.12))
    p.curve(to: CGPoint(x: c.x + w * 0.3, y: c.y - w * 0.2),
            controlPoint1: CGPoint(x: c.x - w * 0.12, y: c.y - w * 0.12), controlPoint2: CGPoint(x: c.x + w * 0.15, y: c.y - w * 0.3))
    NSColor(red: 1, green: 0.8, blue: 0.0, alpha: 1).setStroke()
    p.stroke()
    let dot = NSBezierPath(ovalIn: CGRect(x: c.x + w * 0.27, y: c.y - w * 0.23, width: w * 0.08, height: w * 0.08))
    NSColor(red: 1, green: 0.23, blue: 0.19, alpha: 1).setFill()
    dot.fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: out.appendingPathComponent("icon_\(name).png"))
}
