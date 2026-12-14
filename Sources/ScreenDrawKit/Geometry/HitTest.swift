import CoreGraphics
import Foundation

public enum HitTest {
    /// Extra reach around thin strokes so they are easy to grab.
    public static let tolerance: Double = 6
    /// On the whiteboard, shapes are grabbed anywhere inside, like sticky notes.
    nonisolated(unsafe) public static var shapesHitInside = false

    public static func hits(_ mark: Mark, point p: CGPoint, tolerance tol: Double = tolerance) -> Bool {
        if mark.tool == .text {
            return MarkGeometry.textRect(mark).insetBy(dx: -CGFloat(tol), dy: -CGFloat(tol)).contains(p)
        }
        let path = MarkGeometry.path(for: mark)
        if mark.style.fillOpacity > 0, path.contains(p) { return true }
        if mark.tool.isShape, shapesHitInside || mark.fill != .none || !mark.label.isEmpty, path.contains(p) { return true }
        if MarkGeometry.kind(of: mark) == .filledOutline, path.contains(p) { return true }
        let w = CGFloat(MarkGeometry.strokeWidth(of: mark) + tol * 2)
        let fat = path.copy(strokingWithWidth: w, lineCap: .round, lineJoin: .round, miterLimit: 10)
        return fat.contains(p)
    }

    /// Topmost mark under the point.
    public static func topMark(in marks: [Mark], at p: CGPoint) -> Mark? {
        marks.reversed().first { hits($0, point: p) }
    }

    /// Marks touched by a selection rectangle.
    public static func marks(in marks: [Mark], intersecting r: CGRect) -> [Mark] {
        marks.filter { MarkGeometry.bounds(of: $0).intersects(r) }
    }
}
