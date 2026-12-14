import CoreGraphics
import Foundation

/// Cmd+arrow: a new shape of the same kind and size, linked by an arrow.
public enum QuickStep {
    public static let spacing: CGFloat = 80

    public enum Direction { case left, right, up, down
        var vector: CGVector {
            switch self {
            case .left: return CGVector(dx: -1, dy: 0)
            case .right: return CGVector(dx: 1, dy: 0)
            case .up: return CGVector(dx: 0, dy: -1)
            case .down: return CGVector(dx: 0, dy: 1)
            }
        }
    }

    /// Returns the new shape and the arrow joining it to `source`.
    public static func next(from source: Mark, _ dir: Direction, among marks: [Mark], route: Route) -> (shape: Mark, arrow: Mark) {
        let r = Connector.shapeRect(source)
        let v = dir.vector
        let stepX = (r.width + spacing) * v.dx, stepY = (r.height + spacing) * v.dy
        var target = r.offsetBy(dx: stepX, dy: stepY)
        let others = marks.filter { $0.tool.isShape && $0.id != source.id }.map(Connector.shapeRect)
        var tries = 0
        while others.contains(where: { $0.insetBy(dx: -10, dy: -10).intersects(target) }) && tries < 20 {
            target = target.offsetBy(dx: stepX, dy: stepY)
            tries += 1
        }
        var shape = source
        shape.id = UUID()
        shape.label = ""
        shape.groupID = nil
        shape.seed = UInt64.random(in: 1...UInt64.max)
        shape.points = [StrokePoint(target.origin), StrokePoint(CGPoint(x: target.maxX, y: target.maxY))]
        shape.created = Date()
        var arrow = Mark(tool: .arrow, points: [StrokePoint(.zero), StrokePoint(.zero)],
                         style: MarkStyle(paint: source.style.paint, width: source.style.width,
                                          fontName: source.style.fontName, fontSize: source.style.fontSize))
        arrow.route = route
        arrow.startBinding = Attachment(source.id)
        arrow.endBinding = Attachment(shape.id)
        let lookup: [UUID: Mark] = [source.id: source, shape.id: shape]
        arrow = Connector.reroute(arrow, lookup: { lookup[$0] })
        return (shape, arrow)
    }
}
