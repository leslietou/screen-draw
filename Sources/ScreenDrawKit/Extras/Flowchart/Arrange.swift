import CoreGraphics
import Foundation

/// Group, align, distribute and grid snapping. Pure: returns new marks, the caller records the undo step.
public enum Arrange {
    public static let grid: CGFloat = 20

    public enum Alignment: String, CaseIterable {
        case left, centerX, right, top, centerY, bottom
        public var title: String {
            switch self {
            case .left: return "Align left"
            case .centerX: return "Align centers"
            case .right: return "Align right"
            case .top: return "Align top"
            case .centerY: return "Align middles"
            case .bottom: return "Align bottom"
            }
        }
    }

    public static func bounds(_ m: Mark) -> CGRect {
        m.tool.isShape ? Connector.shapeRect(m) : MarkGeometry.bounds(of: m)
    }

    public static func union(_ marks: [Mark]) -> CGRect {
        marks.map(bounds).reduce(CGRect.null) { $0.union($1) }
    }

    /// Attached arrows are left out: they follow their shapes.
    static func movable(_ marks: [Mark]) -> [Mark] {
        marks.filter { !($0.tool.isConnector && ($0.startBinding != nil || $0.endBinding != nil)) }
    }

    public static func align(_ marks: [Mark], _ a: Alignment) -> [Mark] {
        let items = movable(marks)
        guard items.count > 1 else { return [] }
        let all = union(items)
        return items.map { m in
            let b = bounds(m)
            var d = CGVector.zero
            switch a {
            case .left: d.dx = all.minX - b.minX
            case .centerX: d.dx = all.midX - b.midX
            case .right: d.dx = all.maxX - b.maxX
            case .top: d.dy = all.minY - b.minY
            case .centerY: d.dy = all.midY - b.midY
            case .bottom: d.dy = all.maxY - b.maxY
            }
            return m.moved(by: d)
        }
    }

    /// Equal gaps between neighbors, keeping the first and last in place.
    public static func distribute(_ marks: [Mark], horizontal: Bool) -> [Mark] {
        let items = movable(marks).sorted { horizontal ? bounds($0).midX < bounds($1).midX : bounds($0).midY < bounds($1).midY }
        guard items.count > 2 else { return [] }
        let sizes = items.map { horizontal ? bounds($0).width : bounds($0).height }
        let first = bounds(items[0]), last = bounds(items[items.count - 1])
        let span = horizontal ? last.maxX - first.minX : last.maxY - first.minY
        let gap = (span - sizes.reduce(0, +)) / CGFloat(items.count - 1)
        var cursor = horizontal ? first.minX : first.minY
        return items.enumerated().map { i, m in
            let b = bounds(m)
            let d = horizontal ? CGVector(dx: cursor - b.minX, dy: 0) : CGVector(dx: 0, dy: cursor - b.minY)
            cursor += sizes[i] + gap
            return m.moved(by: d)
        }
    }

    public static func group(_ marks: [Mark]) -> [Mark] {
        let g = UUID()
        return marks.map { var m = $0; m.groupID = g; return m }
    }

    public static func ungroup(_ marks: [Mark]) -> [Mark] {
        marks.map { var m = $0; m.groupID = nil; return m }
    }

    /// Every mark that shares a group with one of `ids`.
    public static func expandGroups(_ ids: Set<UUID>, in marks: [Mark]) -> Set<UUID> {
        let groups = Set(marks.filter { ids.contains($0.id) }.compactMap(\.groupID))
        guard !groups.isEmpty else { return ids }
        return ids.union(marks.filter { $0.groupID.map(groups.contains) ?? false }.map(\.id))
    }

    public static func snap(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x / grid).rounded() * grid, y: (p.y / grid).rounded() * grid)
    }

    /// Adjusts a drag step so the selection's top-left corner lands on the grid.
    public static func snapMove(origin: CGPoint, total: CGVector, step: CGVector) -> CGVector {
        let want = CGVector(dx: total.dx + step.dx, dy: total.dy + step.dy)
        let target = snap(CGPoint(x: origin.x + want.dx, y: origin.y + want.dy))
        let snapped = CGVector(dx: target.x - origin.x, dy: target.y - origin.y)
        return CGVector(dx: snapped.dx - total.dx, dy: snapped.dy - total.dy)
    }

    /// Copies marks with fresh ids. Attachments inside the copy point at the copies; others are dropped.
    public static func duplicate(_ marks: [Mark], offset: CGVector) -> [Mark] {
        var idMap: [UUID: UUID] = [:]
        var groupMap: [UUID: UUID] = [:]
        for m in marks { idMap[m.id] = UUID() }
        return marks.map { m in
            var c = m.moved(by: offset)
            c.id = idMap[m.id]!
            c.fadeAt = nil
            c.created = Date()
            if let g = m.groupID {
                if groupMap[g] == nil { groupMap[g] = UUID() }
                c.groupID = groupMap[g]
            }
            c.startBinding = m.startBinding.flatMap { idMap[$0.markID] }.map(Attachment.init)
            c.endBinding = m.endBinding.flatMap { idMap[$0.markID] }.map(Attachment.init)
            return c
        }
    }
}
