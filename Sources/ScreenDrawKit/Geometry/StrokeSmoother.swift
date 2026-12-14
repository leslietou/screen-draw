import CoreGraphics
import Foundation

/// Filters raw pointer samples as they arrive: removes hand jitter and drops near-duplicate points.
public struct LiveSmoother {
    public var factor: Double = 0.5
    public var minDistance: Double = 2
    private var last: StrokePoint?
    public private(set) var points: [StrokePoint] = []

    public init(factor: Double = 0.5, minDistance: Double = 2) {
        self.factor = factor
        self.minDistance = minDistance
    }

    /// Returns true when a point was added.
    @discardableResult
    public mutating func add(_ raw: StrokePoint) -> Bool {
        guard let prev = last else {
            last = raw
            points.append(raw)
            return true
        }
        // Small steps are hand jitter and get smoothed hard. Big steps are fast motion and are followed
        // closely, so a fast stroke keeps its shape and never ends with a kink.
        let step = hypot(raw.x - prev.x, raw.y - prev.y)
        let f = factor + (1 - factor) * min(1, step / 24)
        let s = StrokePoint(x: prev.x + (raw.x - prev.x) * f,
                            y: prev.y + (raw.y - prev.y) * f,
                            pressure: prev.pressure + (raw.pressure - prev.pressure) * 0.35)
        let dx = s.x - prev.x, dy = s.y - prev.y
        guard dx * dx + dy * dy >= minDistance * minDistance else { return false }
        last = s
        points.append(s)
        return true
    }

    /// The stroke ends at the real pointer position, not the lagging smoothed one.
    public mutating func finish(at raw: StrokePoint) {
        if let prev = last, abs(prev.x - raw.x) < 0.5, abs(prev.y - raw.y) < 0.5 { return }
        points.append(StrokePoint(x: raw.x, y: raw.y, pressure: last?.pressure ?? raw.pressure))
        last = raw
    }
}

public enum StrokeSmoother {
    /// Samples a centripetal Catmull-Rom spline through the points, about every `step` points.
    /// Centripetal parameterization never forms cusps or loops, so fast sparse input stays round.
    public static func densify(_ pts: [StrokePoint], step: Double = 1.5) -> [StrokePoint] {
        guard pts.count > 2 else { return pts }
        var out: [StrokePoint] = [pts[0]]
        out.reserveCapacity(pts.count * 4)
        for i in 0..<(pts.count - 1) {
            let p0 = i == 0 ? reflect(pts[1], about: pts[0]) : pts[i - 1]
            let p1 = pts[i]
            let p2 = pts[i + 1]
            let p3 = i + 2 < pts.count ? pts[i + 2] : reflect(pts[i], about: pts[i + 1])
            let len = hypot(p2.x - p1.x, p2.y - p1.y)
            let n = max(1, Int((len / step).rounded(.up)))
            for k in 1...n {
                let t = Double(k) / Double(n)
                let c = centripetal(p0.cg, p1.cg, p2.cg, p3.cg, t)
                let pr = p1.pressure + (p2.pressure - p1.pressure) * t
                out.append(StrokePoint(x: Double(c.x), y: Double(c.y), pressure: pr))
            }
        }
        return out
    }

    private static func reflect(_ p: StrokePoint, about c: StrokePoint) -> StrokePoint {
        StrokePoint(x: 2 * c.x - p.x, y: 2 * c.y - p.y, pressure: c.pressure)
    }

    private static func centripetal(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ t: Double) -> CGPoint {
        func knot(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> Double {
            let d = hypot(Double(b.x - a.x), Double(b.y - a.y))
            return t + max(pow(d, 0.5), 1e-4)
        }
        let t0 = 0.0
        let t1 = knot(p0, p1, t0)
        let t2 = knot(p1, p2, t1)
        let t3 = knot(p2, p3, t2)
        let tt = t1 + (t2 - t1) * t
        func lerp(_ a: CGPoint, _ b: CGPoint, _ ta: Double, _ tb: Double) -> CGPoint {
            let w = (tt - ta) / (tb - ta)
            return CGPoint(x: Double(a.x) + (Double(b.x) - Double(a.x)) * w, y: Double(a.y) + (Double(b.y) - Double(a.y)) * w)
        }
        let a1 = lerp(p0, p1, t0, t1)
        let a2 = lerp(p1, p2, t1, t2)
        let a3 = lerp(p2, p3, t2, t3)
        let b1 = lerp(a1, a2, t0, t2)
        let b2 = lerp(a2, a3, t1, t3)
        return lerp(b1, b2, t1, t2)
    }

    /// A polyline path through dense points.
    public static func polyline(_ pts: [StrokePoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = pts.first else { return path }
        path.move(to: first.cg)
        if pts.count == 1 {
            path.addLine(to: CGPoint(x: first.x + 0.01, y: first.y))
            return path
        }
        for p in pts.dropFirst() { path.addLine(to: p.cg) }
        return path
    }
}
