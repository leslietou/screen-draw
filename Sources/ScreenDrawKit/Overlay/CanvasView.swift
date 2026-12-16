import AppKit
import Carbon.HIToolbox

/// Receives mouse, tablet, scroll and key events for one display. Hosts the mark layers.
public final class CanvasView: NSView {
    public let renderer = MarkRenderer()
    public private(set) var document: Document
    public lazy var tools = ToolController(view: self)
    public lazy var textEditor = TextEditorController(view: self)
    /// Opaque background for the whiteboard.
    let boardLayer = CALayer()
    private let gridLayer = CAShapeLayer()

    public init(frame: CGRect, document: Document) {
        self.document = document
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = .clear
        boardLayer.isHidden = true
        gridLayer.fillColor = nil
        gridLayer.lineWidth = 1
        boardLayer.addSublayer(gridLayer)
        layer?.addSublayer(boardLayer)
        layer?.addSublayer(renderer.root)
        bind()
    }

    required init?(coder: NSCoder) { fatalError() }

    public func setDocument(_ doc: Document) {
        document.onChange = nil
        document = doc
        bind()
    }

    private func bind() {
        refreshTransform()
        renderer.reset(document.marks)
        renderer.showSelection([])
        document.onChange = { [weak self] change in
            MainActor.assumeIsolated { self?.apply(change) }
        }
    }

    private func apply(_ change: DocumentChange) {
        switch change {
        case .added(let m):
            renderer.add(m)
            AppController.shared.marksAdded(m, in: document)
        case .removed(let ids): renderer.remove(ids)
        case .updated(let m): renderer.update(m)
        case .reset: renderer.reset(document.marks)
        case .selection: break
        }
        renderer.showSelection(document.selectedMarks)
        AppController.shared.documentChanged()
    }

    public func setBoard(_ color: RGBA?, sketch: Bool = true, grid: Bool = false) {
        onBoard = color != nil
        Motion.instant {
            boardLayer.isHidden = color == nil
            if let color {
                boardLayer.backgroundColor = color.cgColor
                let lum = 0.299 * color.r + 0.587 * color.g + 0.114 * color.b
                gridLayer.strokeColor = (lum > 0.5 ? RGBA(0, 0, 0, 0.07) : RGBA(1, 1, 1, 0.08)).cgColor
            }
            gridLayer.isHidden = !grid
        }
        refreshTransform()
        renderer.board = color.map { MarkRenderer.BoardLook(sketch: sketch, background: $0) }
        renderer.redrawIfNeeded(document.marks)
    }

    /// Grid lines over the part of the board on screen, in unzoomed view points (y-up).
    private func gridPath() -> CGPath {
        let p = CGMutablePath()
        let g = Arrange.grid
        let a = unzoomed(.zero), b = unzoomed(CGPoint(x: bounds.width, y: bounds.height))
        let h = bounds.height
        var x = (a.x / g).rounded(.down) * g
        while x <= b.x { p.move(to: CGPoint(x: x, y: h - a.y)); p.addLine(to: CGPoint(x: x, y: h - b.y)); x += g }
        // Rows from the top, so the grid lines up with snapped marks (top-left model origin).
        var y = (a.y / g).rounded(.down) * g
        while y <= b.y { p.move(to: CGPoint(x: a.x, y: h - y)); p.addLine(to: CGPoint(x: b.x, y: h - y)); y += g }
        return p
    }

    public override func layout() {
        super.layout()
        Motion.instant {
            boardLayer.frame = bounds
            gridLayer.frame = bounds
        }
        renderer.layout(bounds)
        refreshTransform()
    }

    public override var acceptsFirstResponder: Bool { true }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    public override var isOpaque: Bool { false }

    public override func resetCursorRects() {
        addCursorRect(bounds, cursor: SettingsStore.shared.settings.drawing.tool == .select ? .arrow : .crosshair)
    }

    /// Whole-screen zoom: the part of the model on screen (top-left origin) and its magnification.
    /// Marks are drawn magnified and the pointer maps back, so the pen lands under the cursor.
    /// The two combine: the board's own view, then whole-screen zoom on top of it.
    public private(set) var zoom: (origin: CGPoint, level: CGFloat)?
    private var screenZoom: (origin: CGPoint, level: CGFloat)?
    private var onBoard = false

    public func setZoom(origin: CGPoint, level: CGFloat) {
        screenZoom = level > 1.001 ? (origin, level) : nil
        refreshTransform()
    }

    private func refreshTransform() {
        let cam = onBoard ? document.camera : BoardCamera()
        var z: (origin: CGPoint, level: CGFloat) = (cam.origin, cam.level)
        if let s = screenZoom {
            z = (CGPoint(x: z.origin.x + s.origin.x / z.level, y: z.origin.y + s.origin.y / z.level), z.level * s.level)
        }
        zoom = (abs(z.level - 1) < 0.001 && z.origin == .zero) ? nil : z
        let t = zoomLayerTransform()
        Motion.instant {
            renderer.root.setAffineTransform(t)
            gridLayer.setAffineTransform(t)
            if !gridLayer.isHidden { gridLayer.path = gridPath() }
        }
        textEditor.viewChanged()
        if onBoard, AppState.shared.boardZoom != cam.level { AppState.shared.boardZoom = cam.level }
    }

    // MARK: whiteboard view

    /// Moves or zooms the board's view. The spot under the pointer stays put while zooming.
    func moveBoard(_ change: (inout BoardCamera) -> Void) {
        guard onBoard else { return }
        change(&document.camera)
        refreshTransform()
    }

    private func boardPointer(_ e: NSEvent) -> CGPoint {
        let p = convert(e.locationInWindow, from: nil)
        return CGPoint(x: p.x, y: bounds.height - p.y)
    }

    func boardZoom(to level: CGFloat?, step up: Bool = true) {
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        moveBoard { cam in
            let steps: [CGFloat] = [0.25, 0.33, 0.5, 0.67, 0.75, 1, 1.25, 1.5, 2, 3, 4]
            let target = level ?? (up ? steps.first { $0 > cam.level + 0.01 } ?? 4 : steps.last { $0 < cam.level - 0.01 } ?? 0.25)
            cam.zoom(by: target / cam.level, at: c)
        }
    }

    public func clearZoom() { setZoom(origin: .zero, level: 1) }

    /// Model → screen in top-left points: (p - origin) × level.
    func zoomed(_ p: CGPoint) -> CGPoint {
        guard let z = zoom else { return p }
        return CGPoint(x: (p.x - z.origin.x) * z.level, y: (p.y - z.origin.y) * z.level)
    }

    func unzoomed(_ p: CGPoint) -> CGPoint {
        guard let z = zoom else { return p }
        return CGPoint(x: z.origin.x + p.x / z.level, y: z.origin.y + p.y / z.level)
    }

    /// Layers transform about their center, so fold that into the scale-and-shift.
    private func zoomLayerTransform() -> CGAffineTransform {
        guard let z = zoom else { return .identity }
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        // The view's layer runs y-up, so the vertical shift flips sign.
        return CGAffineTransform(translationX: z.level * c.x - z.level * z.origin.x - c.x,
                                 y: -(z.level * c.y - z.level * z.origin.y - c.y))
            .scaledBy(x: z.level, y: z.level)
    }

    /// Event location in model coordinates (top-left origin).
    func modelPoint(_ event: NSEvent) -> CGPoint {
        let p = convert(event.locationInWindow, from: nil)
        return unzoomed(CGPoint(x: p.x, y: bounds.height - p.y))
    }

    func modelPoint(screen p: NSPoint) -> CGPoint {
        guard let w = window else { return .zero }
        let local = p.x - w.frame.minX
        return unzoomed(CGPoint(x: local, y: w.frame.maxY - p.y))
    }

    /// AppKit view coordinates from a model point.
    func viewPoint(_ p: CGPoint) -> CGPoint {
        let z = zoomed(p)
        return CGPoint(x: z.x, y: bounds.height - z.y)
    }

    // MARK: mouse

    public override func mouseDown(with event: NSEvent) {
        if window?.isKeyWindow == false { window?.makeKey(); window?.makeFirstResponder(self) }
        tools.mouseDown(event)
    }
    public override func mouseDragged(with event: NSEvent) { tools.mouseDragged(event) }
    public override func mouseUp(with event: NSEvent) { tools.mouseUp(event) }
    public override func rightMouseDown(with event: NSEvent) {}

    public override func tabletPoint(with event: NSEvent) { tools.mouseDragged(event) }

    public override func scrollWheel(with event: NSEvent) {
        if textEditor.isEditing { textEditor.scroll(event) }
        else if screenZoom != nil { Self.zoomScroll?(event) }
        else if event.modifierFlags.contains(.command), Self.lensScroll?(event) == true {}
        else if onBoard {
            if event.modifierFlags.contains(.command) {
                let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 6
                let p = boardPointer(event)
                moveBoard { $0.zoom(by: exp(dy * 0.012), at: p) }
            } else {
                let k: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
                moveBoard { $0.pan(by: CGVector(dx: event.scrollingDeltaX * k, dy: event.scrollingDeltaY * k)) }
            }
        }
    }

    public override func magnify(with event: NSEvent) {
        if screenZoom != nil { Self.zoomMagnify?(event) }
        else if onBoard {
            let p = boardPointer(event)
            moveBoard { $0.zoom(by: 1 + event.magnification, at: p) }
        }
    }

    /// While the whole screen is zoomed, scroll and pinch on the canvas move or zoom the view.
    static var zoomScroll: ((NSEvent) -> Void)?
    static var zoomMagnify: ((NSEvent) -> Void)?
    /// ⌘-scroll while the magnifier is on. Returns false when it isn't on.
    static var lensScroll: ((NSEvent) -> Bool)?

    public override func flagsChanged(with event: NSEvent) {
        AppController.shared.modifiers.update(event.modifierFlags)
    }

    // MARK: keys

    public override func keyDown(with event: NSEvent) {
        if !handleKey(event) { super.keyDown(with: event) }
    }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.isKeyWindow == true, !textEditor.isEditing, handleKey(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    @discardableResult
    func handleKey(_ event: NSEvent) -> Bool {
        let code = Int(event.keyCode)
        let f = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = f.contains(.command), shift = f.contains(.shift)
        let app = AppController.shared
        if code == kVK_Escape {
            if !document.selection.isEmpty && app.state.whiteboardOn {
                document.select([])
            } else {
                app.perform(.stop)
            }
            return true
        }
        if cmd {
            switch code {
            case kVK_ANSI_Z: app.perform(shift ? .redo : .undo); return true
            case kVK_ANSI_C: tools.copySelection(); return true
            case kVK_ANSI_V: tools.paste(); return true
            case kVK_ANSI_X: tools.copySelection(); document.deleteSelection(); return true
            case kVK_ANSI_A: document.select(Set(document.marks.map(\.id))); return true
            case kVK_Delete, kVK_ForwardDelete: app.perform(.clear); return true
            case kVK_ANSI_Equal where onBoard: boardZoom(to: nil, step: true); return true
            case kVK_ANSI_Minus where onBoard: boardZoom(to: nil, step: false); return true
            case kVK_ANSI_0 where onBoard: boardZoom(to: 1); return true
            default:
                return app.whiteboardKey(event)
            }
        }
        if code == kVK_Delete || code == kVK_ForwardDelete {
            document.deleteSelection()
            return true
        }
        if f.subtracting([.shift, .capsLock, .function, .numericPad]).isEmpty, event.type == .keyDown {
            if app.whiteboardKey(event) { return true }
            if let action = app.drawKeyAction(code) {
                app.perform(action)
                return true
            }
        }
        return false
    }
}
