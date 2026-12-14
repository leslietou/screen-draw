import CoreGraphics
import Foundation

public enum ShapePaths {
    /// Shift held: snap the angle to the nearest 45 degrees.
    public static func constrainLine(from a: CGPoint, to b: CGPoint) -> CGPoint {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = hypot(dx, dy)
        guard len > 0 else { return b }
        let step = Double.pi / 4
        let angle = (atan2(Double(dy), Double(dx)) / step).rounded() * step
        return CGPoint(x: a.x + CGFloat(cos(angle)) * len, y: a.y + CGFloat(sin(angle)) * len)
    }

    /// Shift held: perfect square or circle, growing toward the pointer.
    public static func constrainSquare(from a: CGPoint, to b: CGPoint) -> CGPoint {
        let dx = b.x - a.x, dy = b.y - a.y
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: a.x + (dx < 0 ? -side : side), y: a.y + (dy < 0 ? -side : side))
    }

    public static func rect(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    public static func line(_ a: CGPoint, _ b: CGPoint) -> CGPath {
        let p = CGMutablePath()
        p.move(to: a)
        p.addLine(to: b)
        return p
    }

    public static func rectangle(_ a: CGPoint, _ b: CGPoint, width: Double) -> CGPath {
        let r = rect(a, b)
        let radius = min(CGFloat(width) * 0.8, min(r.width, r.height) / 2)
        return CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    public static func ellipse(_ a: CGPoint, _ b: CGPoint) -> CGPath {
        CGPath(ellipseIn: rect(a, b), transform: nil)
    }

    /// Shaft plus an open head. Head size grows with the line width.
    public static func arrow(_ a: CGPoint, _ b: CGPoint, width: Double) -> CGPath {
        let p = CGMutablePath()
        p.move(to: a)
        p.addLine(to: b)
        let len = hypot(Double(b.x - a.x), Double(b.y - a.y))
        guard len > 1 else { return p }
        let head = min(max(14, width * 4), len * 0.6)
        let angle = atan2(Double(b.y - a.y), Double(b.x - a.x))
        let spread = 0.5
        let l = CGPoint(x: Double(b.x) - head * cos(angle - spread), y: Double(b.y) - head * sin(angle - spread))
        let r = CGPoint(x: Double(b.x) - head * cos(angle + spread), y: Double(b.y) - head * sin(angle + spread))
        p.move(to: l)
        p.addLine(to: b)
        p.addLine(to: r)
        return p
    }
}
