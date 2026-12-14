import AppKit
import Carbon.HIToolbox

/// Whiteboard-only editing: labels, attached arrows, quick next step, groups, align, grid.
@MainActor
final class WhiteboardEditor {
    private var app: AppController { AppController.shared }
    private var store: SettingsStore { SettingsStore.shared }
    private var onBoard: Bool { app.state.whiteboardOn }
    private var doc: Document? { app.activeDocument }
    private var canvas: CanvasView? { app.overlay.activeCanvas }

    // MARK: keys

    func key(_ e: NSEvent) -> Bool {
        guard onBoard, let doc else { return false }
        let f = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let code = Int(e.keyCode)
        guard f.contains(.command) else { return false }
        switch code {
        case kVK_LeftArrow: return quickStep(.left, doc)
        case kVK_RightArrow: return quickStep(.right, doc)
        case kVK_UpArrow: return quickStep(.up, doc)
        case kVK_DownArrow: return quickStep(.down, doc)
        case kVK_ANSI_G:
            f.contains(.shift) ? ungroup() : group()
            return true
        case kVK_ANSI_Quote:
            toggleGrid()
            return true
        case kVK_ANSI_D:
            duplicateSelection()
            return true
        default:
            return false
        }
    }

    private func quickStep(_ dir: QuickStep.Direction, _ doc: Document) -> Bool {
        let shapes = doc.selectedMarks.filter { $0.tool.isShape }
        guard shapes.count == 1, let source = shapes.first else {
            app.toast("Select one shape, then press ⌘ and an arrow key")
            return true
        }
        let (shape, arrow) = QuickStep.next(from: source, dir, among: doc.marks,
                                            route: store.settings.extras.elbowArrows ? .elbow : .straight)
        doc.add([shape, arrow])
        doc.select([shape.id])
        editLabel(of: shape)
        return true
    }

    // MARK: labels

    func doubleClick(at p: CGPoint, in view: CanvasView) -> Bool {
        guard onBoard else { return false }
        let doc = view.document
        if let shape = doc.marks.reversed().first(where: { $0.tool.isShape && MarkGeometry.path(for: $0).contains(p) }) {
            editLabel(of: shape)
            return true
        }
        if let arrow = doc.marks.reversed().first(where: { $0.tool.isConnector && HitTest.hits($0, point: p) }) {
            editLabel(of: arrow)
            return true
        }
        return false
    }

    func editLabel(of mark: Mark) {
        guard let canvas else { return }
        let doc = canvas.document
        let center: CGPoint = mark.tool.isShape ? Connector.center(mark) : Connector.labelPoint(mark)
        var style = mark.style
        style.fontSize = ShapeText.fontSize(mark)
        let id = mark.id
        canvas.renderer.setHidden([id], false)
        // Hide the old label while typing over it.
        if !mark.label.isEmpty {
            var hidden = mark
            hidden.label = ""
            doc.setMarks([hidden])
        }
        let size = TextMetrics.size(mark.label.isEmpty ? "Type" : mark.label, style: style)
        canvas.textEditor.customCommit = { [weak doc] text in
            guard let doc, var m = doc.mark(id) else { return }
            m.label = mark.label
            doc.setMarks([m])
            guard text != mark.label else { return }
            m.label = text
            doc.replace([m])
        }
        canvas.textEditor.begin(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2),
                                text: mark.label, styleOverride: style)
    }

    // MARK: arrows

    func snapArrowEnd(_ p: CGPoint, in doc: Document) -> CGPoint? {
        guard onBoard, let shape = Connector.shape(near: p, in: doc.marks) else { return nil }
        return Connector.edgePoint(shape, toward: p)
    }

    func bindArrow(_ m: inout Mark, in doc: Document) {
        guard onBoard, m.tool.isConnector, let a = m.points.first?.cg, let b = m.points.last?.cg else { return }
        if let s = Connector.shape(near: a, in: doc.marks) { m.startBinding = Attachment(s.id) }
        if let e = Connector.shape(near: b, in: doc.marks, excluding: Set([m.startBinding?.markID].compactMap { $0 })) {
            m.endBinding = Attachment(e.id)
        }
        let byID = Dictionary(uniqueKeysWithValues: doc.marks.map { ($0.id, $0) })
        m = Connector.reroute(m, lookup: { byID[$0] })
    }

    /// An arrow dragged on its own lets go of shapes that stayed put. Same undo step as the move.
    func finishMove(_ ids: Set<UUID>, total: CGVector, in doc: Document) {
        guard total.dx != 0 || total.dy != 0 else { return }
        var detached: [Mark] = []
        for m in doc.marks where ids.contains(m.id) && m.tool.isConnector {
            var c = m
            if let s = m.startBinding, !ids.contains(s.markID) { c.startBinding = nil }
            if let e = m.endBinding, !ids.contains(e.markID) { c.endBinding = nil }
            if c != m { detached.append(c) }
        }
        if !detached.isEmpty { doc.amendLast(detached) }
    }

    func prepare(_ m: inout Mark) {
        guard onBoard else { return }
        let ex = store.settings.extras
        if m.tool.isShape { m.fill = ex.boardFill }
        if m.tool.isConnector { m.route = ex.elbowArrows ? .elbow : .straight }
    }

    // MARK: arranging

    func group() {
        guard let doc, doc.selection.count > 1 else { app.toast("Select two or more marks to group"); return }
        doc.replace(Arrange.group(doc.selectedMarks))
        app.toast("Grouped")
    }

    func ungroup() {
        guard let doc, doc.selectedMarks.contains(where: { $0.groupID != nil }) else { return }
        doc.replace(Arrange.ungroup(doc.selectedMarks))
        app.toast("Ungrouped")
    }

    func align(_ a: Arrange.Alignment) {
        guard let doc else { return }
        let out = Arrange.align(doc.selectedMarks, a)
        if out.isEmpty { app.toast("Select two or more shapes to align"); return }
        doc.replace(out)
    }

    func distribute(horizontal: Bool) {
        guard let doc else { return }
        let out = Arrange.distribute(doc.selectedMarks, horizontal: horizontal)
        if out.isEmpty { app.toast("Select three or more shapes to distribute"); return }
        doc.replace(out)
    }

    func duplicateSelection() {
        guard let doc, !doc.selection.isEmpty else { return }
        let copies = Arrange.duplicate(doc.selectedMarks, offset: CGVector(dx: 20, dy: 20))
        doc.add(copies)
        doc.select(Set(copies.map(\.id)))
    }

    func toggleGrid() {
        store.settings.extras.grid.toggle()
        refreshBoard()
        app.toast(store.settings.extras.grid ? "Snap to grid on" : "Snap to grid off")
    }

    func refreshBoard() {
        guard onBoard, let canvas else { return }
        let ex = store.settings.extras
        canvas.setBoard(ex.whiteboardColor, sketch: ex.sketch, grid: ex.grid)
    }

    /// Applies the current fill or route to selected marks.
    func applyToSelection(fill: FillStyle? = nil, route: Route? = nil) {
        guard let doc, !doc.selection.isEmpty else { return }
        let out: [Mark] = doc.selectedMarks.compactMap { m in
            var c = m
            if let fill, m.tool.isShape { c.fill = fill }
            if let route, m.tool.isConnector { c.route = route }
            return c == m ? nil : c
        }
        if !out.isEmpty {
            let byID = Dictionary(uniqueKeysWithValues: doc.marks.map { ($0.id, $0) })
            doc.replace(out.map { $0.tool.isConnector ? Connector.reroute($0, lookup: { id in out.first { $0.id == id } ?? byID[id] }) : $0 })
        }
    }

    // MARK: grid

    func snapPoint(_ p: CGPoint) -> CGPoint {
        guard onBoard, store.settings.extras.grid else { return p }
        return Arrange.snap(p)
    }

    func snapMove(_ d: CGVector, total: CGVector, ids: Set<UUID>, in doc: Document) -> CGVector {
        guard onBoard, store.settings.extras.grid else { return d }
        let now = Arrange.union(doc.marks.filter { ids.contains($0.id) })
        guard !now.isNull else { return d }
        let origin = CGPoint(x: now.minX - total.dx, y: now.minY - total.dy)
        return Arrange.snapMove(origin: origin, total: total, step: d)
    }
}
