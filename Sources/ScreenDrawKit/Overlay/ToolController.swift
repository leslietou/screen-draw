import AppKit

/// The tool state machine: draw, shape drag, select, move, erase, copy, paste.
@MainActor
public final class ToolController {
    unowned let view: CanvasView

    private enum Drag {
        case none
        case stroke(LiveSmoother, Mark)
        case shape(CGPoint, Mark)
        case erase(Set<UUID>)
        case move(Set<UUID>, last: CGPoint, total: CGVector)
        case band(CGPoint, base: Set<UUID>)
    }

    private var drag: Drag = .none
    private var controlHeld = false
    private var tabletSeen = false
    /// Internal clipboard for marks.
    static var clipboard: [Mark] = []
    private static var pasteCount = 0

    init(view: CanvasView) { self.view = view }

    private var doc: Document { view.document }
    private var app: AppController { AppController.shared }
    private var drawing: DrawingSettings { SettingsStore.shared.settings.drawing }

    public var isDrawing: Bool {
        if case .none = drag { return false }
        return true
    }

    private func style(fill: Bool = false) -> MarkStyle {
        let d = drawing
        return MarkStyle(paint: d.paint, width: d.width, fillOpacity: fill ? 0.25 : 0,
                         fontName: d.fontName, fontSize: d.fontSize)
    }

    private func pressure(_ e: NSEvent) -> (Double, Bool) {
        let isTablet = e.subtype == .tabletPoint || e.type == .tabletPoint
        if isTablet { tabletSeen = true; return (Double(e.pressure), true) }
        return (0.5, false)
    }

    // MARK: mouse

    func mouseDown(_ e: NSEvent) {
        let p = view.modelPoint(e)
        let f = e.modifierFlags
        controlHeld = f.contains(.control)
        tabletSeen = false

        if view.textEditor.isEditing {
            view.textEditor.commit()
            return
        }
        if e.clickCount == 2, app.whiteboardDoubleClick(at: p, in: view) { return }

        // Cmd, or the select tool: select and move.
        if f.contains(.command) || drawing.tool == .select {
            if let hit = HitTest.topMark(in: doc.marks, at: p) {
                var sel = app.expandGroup(Set([hit.id]), in: doc)
                if f.contains(.shift) { sel.formSymmetricDifference(doc.selection) }
                else if doc.selection.contains(hit.id) { sel = doc.selection }
                doc.select(sel)
                beginMove(at: p, duplicate: f.contains(.option))
            } else {
                drag = .band(p, base: f.contains(.shift) ? doc.selection : [])
                if !f.contains(.shift) { doc.select([]) }
            }
            return
        }
        // A press on an already selected mark moves it.
        if !doc.selection.isEmpty {
            if let hit = HitTest.topMark(in: doc.marks, at: p), doc.selection.contains(hit.id) {
                beginMove(at: p, duplicate: f.contains(.option))
                return
            }
            doc.select([])
        }

        app.pauseFade(true)
        let tool = drawing.tool
        switch tool {
        case .pen, .highlighter:
            var s = LiveSmoother()
            let (pr, tablet) = pressure(e)
            s.add(StrokePoint(p, pressure: pr))
            var m = Mark(tool: tool, points: s.points, style: style())
            m.usesPressure = tablet && tool == .pen
            drag = .stroke(s, m)
            view.renderer.setLive(m)
        case .line, .arrow, .rectangle, .ellipse, .diamond:
            let start = app.snapPoint(p, in: doc)
            var m = Mark(tool: tool, points: [StrokePoint(start), StrokePoint(start)], style: style(fill: f.contains(.option)))
            app.prepareNewMark(&m)
            drag = .shape(start, m)
        case .text:
            app.pauseFade(false)
            view.textEditor.begin(at: p)
        case .eraser:
            drag = .erase([])
            erase(at: p)
        case .select:
            app.pauseFade(false)
        }
    }

    func mouseDragged(_ e: NSEvent) {
        let p = view.modelPoint(e)
        let f = e.modifierFlags
        if f.contains(.control) { controlHeld = true }
        switch drag {
        case .none:
            break
        case .stroke(var s, var m):
            let (pr, tablet) = pressure(e)
            if tablet, m.tool == .pen { m.usesPressure = true }
            if m.tool == .highlighter, f.contains(.shift), let first = s.points.first {
                // Straight highlighter.
                let end = ShapePaths.constrainLine(from: first.cg, to: p)
                m.points = [first, StrokePoint(end)]
            } else {
                guard s.add(StrokePoint(p, pressure: pr)) else { drag = .stroke(s, m); return }
                m.points = s.points
            }
            drag = .stroke(s, m)
            view.renderer.setLive(m)
        case .shape(let start, var m):
            var end = p
            if f.contains(.shift) {
                end = (m.tool == .line || m.tool == .arrow)
                    ? ShapePaths.constrainLine(from: start, to: p)
                    : ShapePaths.constrainSquare(from: start, to: p)
            }
            if m.tool.isConnector {
                end = app.snapArrowEnd(end, in: doc) ?? end
            } else {
                end = app.snapPoint(end, in: doc)
            }
            m.points = [StrokePoint(start), StrokePoint(end)]
            if m.tool.isShape {
                m.style.fillOpacity = f.contains(.option) ? 0.25 : 0
            }
            drag = .shape(start, m)
            view.renderer.setLive(m)
        case .erase:
            erase(at: p)
        case .move(let ids, let last, let total):
            var d = CGVector(dx: p.x - last.x, dy: p.y - last.y)
            d = app.snapMove(d, total: total, ids: ids, in: doc)
            doc.translate(ids, by: d)
            drag = .move(ids, last: CGPoint(x: last.x + d.dx, y: last.y + d.dy),
                         total: CGVector(dx: total.dx + d.dx, dy: total.dy + d.dy))
        case .band(let start, let base):
            let r = ShapePaths.rect(start, p)
            view.renderer.showBand(r)
            let hits = Set(HitTest.marks(in: doc.marks, intersecting: r).map(\.id))
            doc.select(base.union(app.expandGroup(hits, in: doc)))
        }
    }

    func mouseUp(_ e: NSEvent) {
        let p = view.modelPoint(e)
        if e.modifierFlags.contains(.control) { controlHeld = true }
        defer {
            drag = .none
            view.renderer.setLive(nil)
            view.renderer.showBand(nil)
            app.pauseFade(false)
        }
        switch drag {
        case .none:
            break
        case .stroke(var s, var m):
            let straight = m.tool == .highlighter && e.modifierFlags.contains(.shift) && m.points.count == 2
            if !straight {
                s.finish(at: StrokePoint(p, pressure: m.points.last?.pressure ?? 0.5))
                m.points = s.points
            }
            m.pinned = controlHeld
            m.created = Date()
            doc.add([m])
        case .shape(_, var m):
            guard let a = m.points.first, let b = m.points.last, hypot(a.x - b.x, a.y - b.y) > 3 else { return }
            m.pinned = controlHeld
            m.created = Date()
            app.bindArrow(&m, in: doc)
            doc.add([m])
        case .erase(let ids):
            view.renderer.setHidden(ids, false)
            doc.delete(ids)
        case .move(let ids, _, let total):
            // Option-drag: the copy and its move undo together.
            doc.commitMove(ids, total: total, joinLast: movingCopies)
            movingCopies = false
            app.finishMove(ids, total: total, in: doc)
        case .band:
            break
        }
    }

    private var movingCopies = false

    private func beginMove(at p: CGPoint, duplicate: Bool) {
        movingCopies = false
        if duplicate, !doc.selection.isEmpty {
            movingCopies = true
            let copies = app.duplicate(doc.selectedMarks, offset: .zero)
            doc.add(copies)
            doc.select(Set(copies.map(\.id)))
        }
        drag = .move(doc.selection, last: p, total: .zero)
    }

    private func erase(at p: CGPoint) {
        guard case .erase(var ids) = drag else { return }
        let hits = doc.marks.filter { !ids.contains($0.id) && HitTest.hits($0, point: p, tolerance: max(6, drawing.width)) }
        guard !hits.isEmpty else { return }
        ids.formUnion(hits.map(\.id))
        view.renderer.setHidden(ids, true)
        drag = .erase(ids)
    }

    // MARK: clipboard

    func copySelection() {
        let sel = doc.selectedMarks
        guard !sel.isEmpty else { return }
        ToolController.clipboard = sel
        ToolController.pasteCount = 0
        app.toast("Copied \(sel.count == 1 ? "1 mark" : "\(sel.count) marks")")
    }

    func paste() {
        guard !ToolController.clipboard.isEmpty else { return }
        ToolController.pasteCount += 1
        let off = CGFloat(20 * ToolController.pasteCount)
        let copies = app.duplicate(ToolController.clipboard, offset: CGVector(dx: off, dy: off))
        doc.add(copies)
        doc.select(Set(copies.map(\.id)))
    }
}
