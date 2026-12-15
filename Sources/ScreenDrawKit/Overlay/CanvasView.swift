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
        Motion.instant {
            boardLayer.isHidden = color == nil
            if let color {
                boardLayer.backgroundColor = color.cgColor
                let lum = 0.299 * color.r + 0.587 * color.g + 0.114 * color.b
                gridLayer.strokeColor = (lum > 0.5 ? RGBA(0, 0, 0, 0.07) : RGBA(1, 1, 1, 0.08)).cgColor
            }
            gridLayer.isHidden = !grid
            if grid { gridLayer.path = gridPath() }
        }
        renderer.board = color.map { MarkRenderer.BoardLook(sketch: sketch, background: $0) }
        renderer.redrawIfNeeded(document.marks)
    }

    private func gridPath() -> CGPath {
        let p = CGMutablePath()
        let g = Arrange.grid
        var x: CGFloat = 0
        while x <= bounds.width { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: bounds.height)); x += g }
        // Rows from the top, so the grid lines up with snapped marks (top-left model origin).
        var y: CGFloat = 0
        while y <= bounds.height {
            p.move(to: CGPoint(x: 0, y: bounds.height - y)); p.addLine(to: CGPoint(x: bounds.width, y: bounds.height - y)); y += g
        }
        return p
    }

    public override func layout() {
        super.layout()
        Motion.instant {
            boardLayer.frame = bounds
            gridLayer.frame = bounds
            if !gridLayer.isHidden { gridLayer.path = gridPath() }
        }
        renderer.layout(bounds)
    }

    public override var acceptsFirstResponder: Bool { true }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    public override var isOpaque: Bool { false }

    public override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    /// Whole-screen zoom: the part of the model on screen (top-left origin) and its magnification.
    /// Marks are drawn magnified and the pointer maps back, so the pen lands under the cursor.
    public private(set) var zoom: (origin: CGPoint, level: CGFloat)?

    public func setZoom(origin: CGPoint, level: CGFloat) {
        zoom = level > 1.001 ? (origin, level) : nil
        let t = zoomLayerTransform()
        Motion.instant {
            renderer.root.setAffineTransform(t)
            gridLayer.setAffineTransform(t)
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

    public override func mouseDown(with event: NSEvent) { tools.mouseDown(event) }
    public override func mouseDragged(with event: NSEvent) { tools.mouseDragged(event) }
    public override func mouseUp(with event: NSEvent) { tools.mouseUp(event) }
    public override func rightMouseDown(with event: NSEvent) {}

    public override func tabletPoint(with event: NSEvent) { tools.mouseDragged(event) }

    public override func scrollWheel(with event: NSEvent) {
        if textEditor.isEditing { textEditor.scroll(event) }
        else if zoom != nil { Self.zoomScroll?(event) }
    }

    public override func magnify(with event: NSEvent) {
        if zoom != nil { Self.zoomMagnify?(event) }
    }

    /// While the whole screen is zoomed, scroll and pinch on the canvas move or zoom the view.
    static var zoomScroll: ((NSEvent) -> Void)?
    static var zoomMagnify: ((NSEvent) -> Void)?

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
