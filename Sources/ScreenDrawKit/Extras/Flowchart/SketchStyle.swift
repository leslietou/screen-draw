import CoreGraphics
import Foundation

/// The hand-drawn look for the whiteboard: rough double-pass outlines and hatched fills.
public enum SketchStyle {
    /// Flattens any path into polylines, one per subpath.
    public static func polylines(_ path: CGPath, step: CGFloat = 4) -> [[CGPoint]] {
        var out: [[CGPoint]] = []
        var cur: [CGPoint] = []
        var last = CGPoint.zero
        var start = CGPoint.zero
        func addLine(to p: CGPoint) {
            let n = max(1, Int(hypot(p.x - last.x, p.y - last.y) / step))
            for i in 1...n {
                let t = CGFloat(i) / CGFloat(n)
                cur.append(CGPoint(x: last.x + (p.x - last.x) * t, y: last.y + (p.y - last.y) * t))
            }
            last = p
        }
        path.applyWithBlock { el in
            let e = el.pointee
            switch e.type {
            case .moveToPoint:
                if cur.count > 1 { out.append(cur) }
                last = e.points[0]; start = last; cur = [last]
            case .addLineToPoint:
                addLine(to: e.points[0])
            case .addQuadCurveToPoint:
                let c = e.points[0], p = e.points[1], p0 = last
                for i in 1...12 {
                    let t = CGFloat(i) / 12, u = 1 - t
                    let q = CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p.x, y: u * u * p0.y + 2 * u * t * c.y + t * t * p.y)
                    cur.append(q)
                }
                last = p
            case .addCurveToPoint:
                let c1 = e.points[0], c2 = e.points[1], p = e.points[2], p0 = last
                for i in 1...16 {
                    let t = CGFloat(i) / 16, u = 1 - t
                    let x = u * u * u * p0.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p.x
                    let y = u * u * u * p0.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p.y
                    cur.append(CGPoint(x: x, y: y))
                }
                last = p
            case .closeSubpath:
                addLine(to: start)
            @unknown default:
                break
            }
        }
        if cur.count > 1 { out.append(cur) }
        return out
    }

    /// Two slightly different seeded passes over the outline, like a marker drawn twice.
    public static func rough(_ path: CGPath, seed: UInt64, width: Double) -> CGPath {
        let out = CGMutablePath()
        let lines = polylines(path)
        for pass in 0..<2 {
            for (i, line) in lines.enumerated() {
                let pts = line.map { StrokePoint($0) }
                let s = seed &+ UInt64(pass * 7919 + i * 104729)
                let amp = 1.8 + 0.2 * width
                var w = Wobble.applyAmplitude(pts, seed: s, amplitude: amp, wavelength: 48)
                // The second pass sits a little off the first, so both lines show.
                if pass == 1 {
                    let ox = Double(Int(s % 7)) / 3 - 1, oy = Double(Int((s / 7) % 7)) / 3 - 1
                    for k in w.indices { w[k].x += ox * 1.5; w[k].y += oy * 1.5 }
                }
                // Small overshoot at the ends, as a quick hand would make.
                if pass == 1, w.count > 2 {
                    let a = w[0], b = w[1]
                    let dx = a.x - b.x, dy = a.y - b.y, len = max(0.001, hypot(dx, dy))
                    w[0].x += dx / len * 2; w[0].y += dy / len * 2
                }
                out.addPath(StrokeSmoother.polyline(w))
            }
        }
        return out
    }

    /// Parallel 45 degree lines covering `rect`. Clip them to the shape when drawing.
    public static func hatch(_ rect: CGRect, spacing: CGFloat = 9, cross: Bool) -> CGPath {
        let p = CGMutablePath()
        let r = rect.insetBy(dx: -2, dy: -2)
        let span = r.width + r.height
        var d: CGFloat = 0
        while d <= span {
            p.move(to: CGPoint(x: r.minX + d, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX + d - r.height, y: r.maxY))
            if cross {
                p.move(to: CGPoint(x: r.maxX - d, y: r.minY))
                p.addLine(to: CGPoint(x: r.maxX - d + r.height, y: r.maxY))
            }
            d += spacing
        }
        return p
    }
}
