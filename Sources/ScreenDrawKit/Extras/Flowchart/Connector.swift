import CoreGraphics
import Foundation

/// Sticky arrows: ends that attach to shapes, and straight or elbow routes between them.
public enum Connector {
    /// How close an arrow end must land to a shape to attach.
    public static let snapDistance: CGFloat = 14
    /// Space between an attached end and the shape's outline.
    public static let gap: CGFloat = 6

    public static func shapeRect(_ m: Mark) -> CGRect {
        guard m.points.count >= 2 else { return .zero }
        return ShapePaths.rect(m.points[0].cg, m.points[m.points.count - 1].cg)
    }

    public static func center(_ m: Mark) -> CGPoint {
        let r = shapeRect(m)
        return CGPoint(x: r.midX, y: r.midY)
    }

    /// Where a ray from the shape's center toward `p` leaves the outline, pushed out by `gap`.
    public static func edgePoint(_ shape: Mark, toward p: CGPoint, gap: CGFloat = gap) -> CGPoint {
        let r = shapeRect(shape)
        let c = CGPoint(x: r.midX, y: r.midY)
        var dx = Double(p.x - c.x), dy = Double(p.y - c.y)
        let len = hypot(dx, dy)
        if len < 0.001 { dx = 1; dy = 0 } else { dx /= len; dy /= len }
        let hw = max(1, Double(r.width / 2)), hh = max(1, Double(r.height / 2))
        let t: Double
        switch shape.tool {
        case .ellipse:
            t = 1 / sqrt(pow(dx / hw, 2) + pow(dy / hh, 2))
        case .diamond:
            t = 1 / (abs(dx) / hw + abs(dy) / hh)
        default:
            t = min(abs(dx) > 1e-9 ? hw / abs(dx) : .infinity, abs(dy) > 1e-9 ? hh / abs(dy) : .infinity)
        }
        let d = t + Double(gap)
        return CGPoint(x: Double(c.x) + dx * d, y: Double(c.y) + dy * d)
    }

    /// Middle of the edge facing `p`, for elbow routes, pushed out by `gap`.
    public static func facingEdgeMid(_ shape: Mark, toward p: CGPoint) -> CGPoint {
        let r = shapeRect(shape)
        let dx = p.x - r.midX, dy = p.y - r.midY
        if abs(dx) * r.height >= abs(dy) * r.width {
            return CGPoint(x: dx >= 0 ? r.maxX + gap : r.minX - gap, y: r.midY)
        }
        return CGPoint(x: r.midX, y: dy >= 0 ? r.maxY + gap : r.minY - gap)
    }

    /// The topmost shape an arrow end at `p` would attach to.
    public static func shape(near p: CGPoint, in marks: [Mark], excluding: Set<UUID> = []) -> Mark? {
        marks.reversed().first { m in
            m.tool.isShape && !excluding.contains(m.id)
                && shapeRect(m).insetBy(dx: -snapDistance, dy: -snapDistance).contains(p)
        }
    }

    /// Recomputes an arrow's ends from its attachments. Returns the arrow unchanged when nothing is attached.
    public static func reroute(_ arrow: Mark, lookup: (UUID) -> Mark?) -> Mark {
        guard arrow.tool.isConnector, arrow.points.count >= 2 else { return arrow }
        let s = arrow.startBinding.flatMap { lookup($0.markID) }
        let e = arrow.endBinding.flatMap { lookup($0.markID) }
        guard s != nil || e != nil else { return arrow }
        var a = arrow.points[0].cg, b = arrow.points[arrow.points.count - 1].cg
        let aimA = e.map(center) ?? b
        let aimB = s.map(center) ?? a
        if arrow.route == .elbow {
            if let s { a = facingEdgeMid(s, toward: aimA) }
            if let e { b = facingEdgeMid(e, toward: aimB) }
        } else {
            if let s { a = edgePoint(s, toward: aimA) }
            if let e { b = edgePoint(e, toward: aimB) }
        }
        var out = arrow
        out.points = [StrokePoint(a), StrokePoint(b)]
        return out
    }

    /// Right-angle path points from a to b.
    public static func elbowPoints(_ a: CGPoint, _ b: CGPoint) -> [CGPoint] {
        let dx = b.x - a.x, dy = b.y - a.y
        if abs(dx) < 1 || abs(dy) < 1 { return [a, b] }
        if abs(dx) >= abs(dy) {
            let mx = a.x + dx / 2
            return [a, CGPoint(x: mx, y: a.y), CGPoint(x: mx, y: b.y), b]
        }
        let my = a.y + dy / 2
        return [a, CGPoint(x: a.x, y: my), CGPoint(x: b.x, y: my), b]
    }

    /// Where an arrow's label sits: the middle of its route.
    public static func labelPoint(_ arrow: Mark) -> CGPoint {
        guard let a = arrow.points.first?.cg, let b = arrow.points.last?.cg else { return .zero }
        if arrow.route == .elbow {
            let pts = elbowPoints(a, b)
            if pts.count == 4 { return CGPoint(x: (pts[1].x + pts[2].x) / 2, y: (pts[1].y + pts[2].y) / 2) }
        }
        return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }

    /// Arrows attached to any of the given marks.
    public static func attached(to ids: Set<UUID>, in marks: [Mark]) -> [Mark] {
        marks.filter { m in
            m.tool.isConnector && ((m.startBinding.map { ids.contains($0.markID) } ?? false)
                || (m.endBinding.map { ids.contains($0.markID) } ?? false))
        }
    }

    /// Re-routes every arrow attached to the given marks.
    public static func rerouteAttached(to ids: Set<UUID>, in marks: [Mark]) -> [Mark] {
        let byID = Dictionary(uniqueKeysWithValues: marks.map { ($0.id, $0) })
        return attached(to: ids, in: marks).map { reroute($0, lookup: { byID[$0] }) }
    }
}
