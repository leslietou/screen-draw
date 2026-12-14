import CoreGraphics
import Foundation

/// A filled outline whose width follows pen pressure. Round caps at both ends.
public enum StrokeOutline {
    public static func path(_ pts: [StrokePoint], width: Double) -> CGPath {
        let path = CGMutablePath()
        guard let first = pts.first else { return path }
        func half(_ p: StrokePoint) -> Double { max(0.5, width * (0.4 + 0.9 * p.pressure) / 2) }
        if pts.count < 2 {
            let r = half(first)
            path.addEllipse(in: CGRect(x: first.x - r, y: first.y - r, width: r * 2, height: r * 2))
            return path
        }
        var left: [CGPoint] = [], right: [CGPoint] = []
        left.reserveCapacity(pts.count); right.reserveCapacity(pts.count)
        var normals: [(Double, Double)] = []
        for i in pts.indices {
            let a = pts[max(0, i - 1)], b = pts[min(pts.count - 1, i + 1)]
            var nx = -(b.y - a.y), ny = b.x - a.x
            let len = hypot(nx, ny)
            if len > 0 { nx /= len; ny /= len } else { nx = 0; ny = 1 }
            normals.append((nx, ny))
            let h = half(pts[i])
            left.append(CGPoint(x: pts[i].x + nx * h, y: pts[i].y + ny * h))
            right.append(CGPoint(x: pts[i].x - nx * h, y: pts[i].y - ny * h))
        }
        path.move(to: left[0])
        for p in left.dropFirst() { path.addLine(to: p) }
        // End cap: half circle from left to right around the last point.
        let last = pts[pts.count - 1], ln = normals[normals.count - 1]
        let endAngle = atan2(ln.1, ln.0)
        path.addArc(center: last.cg, radius: half(last), startAngle: endAngle, endAngle: endAngle - .pi, clockwise: true)
        for p in right.reversed().dropFirst() { path.addLine(to: p) }
        let fn = normals[0]
        let startAngle = atan2(-fn.1, -fn.0)
        path.addArc(center: first.cg, radius: half(first), startAngle: startAngle, endAngle: startAngle - .pi, clockwise: true)
        path.closeSubpath()
        return path
    }
}
