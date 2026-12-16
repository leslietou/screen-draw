import CoreGraphics
import Foundation

/// The single place that turns a mark into a path. Renderer and hit testing both use it.
public enum MarkGeometry {
    public enum Kind { case stroked, filledOutline, text }

    public static func kind(of mark: Mark) -> Kind {
        switch mark.tool {
        case .text: return .text
        case .pen: return mark.usesPressure ? .filledOutline : .stroked
        default: return .stroked
        }
    }

    public static func highlighterWidth(_ w: Double) -> Double { max(12, w * 4) }

    public static func strokeWidth(of mark: Mark) -> Double {
        mark.tool == .highlighter ? highlighterWidth(mark.style.width) : mark.style.width
    }

    public static func path(for mark: Mark) -> CGPath {
        let pts = mark.points
        switch mark.tool {
        case .pen:
            let dense = Wobble.apply(StrokeSmoother.densify(pts), seed: mark.seed, width: mark.style.width)
            return mark.usesPressure ? StrokeOutline.path(dense, width: mark.style.width) : StrokeSmoother.polyline(dense)
        case .highlighter:
            return StrokeSmoother.polyline(StrokeSmoother.densify(pts))
        case .line, .arrow:
            let route = mark.route == .elbow ? Connector.elbowPoints(start(pts), end(pts)) : [start(pts), end(pts)]
            return ShapePaths.arrow(through: route, width: mark.style.width, head: mark.tool == .arrow)
        case .rectangle:
            return ShapePaths.rectangle(start(pts), end(pts), width: mark.style.width)
        case .ellipse:
            return ShapePaths.ellipse(start(pts), end(pts))
        case .diamond:
            return ShapePaths.diamond(start(pts), end(pts))
        case .text:
            return CGPath(rect: textRect(mark), transform: nil)
        case .eraser, .select:
            return CGMutablePath()
        }
    }

    public static func textRect(_ mark: Mark) -> CGRect {
        let o = start(mark.points)
        return CGRect(origin: o, size: mark.textSize)
    }

    public static func bounds(of mark: Mark) -> CGRect {
        if mark.tool == .text { return textRect(mark) }
        let w = CGFloat(strokeWidth(of: mark))
        return path(for: mark).boundingBoxOfPath.insetBy(dx: -w / 2, dy: -w / 2)
    }

    static func start(_ pts: [StrokePoint]) -> CGPoint { pts.first?.cg ?? .zero }
    static func end(_ pts: [StrokePoint]) -> CGPoint { pts.last?.cg ?? .zero }
}
