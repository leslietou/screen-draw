import AppKit

/// One canvas window per display, created the first time it is needed.
@MainActor
public final class OverlayManager {
    public private(set) var windows: [CGDirectDisplayID: CanvasWindow] = [:]
    /// Screen drawings, keyed by display UUID so they survive reconnects.
    public private(set) var docs: [String: Document] = [:]
    public private(set) var boards: [String: Document] = [:]
    public private(set) var activeID: CGDirectDisplayID?

    /// Drops the drawings under the Settings window while it's open. They stay above your apps.
    var lowered = false {
        didSet { for w in windows.values { w.level = level } }
    }
    private var level: NSWindow.Level { lowered ? WindowLevels.canvasUnderSettings : WindowLevels.canvas }

    public init() {}

    // MARK: displays

    public static func displayID(_ screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }

    public static func uuid(_ id: CGDirectDisplayID) -> String {
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "display-\(id)" }
        return CFUUIDCreateString(nil, u) as String
    }

    public static func screen(_ id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { displayID($0) == id }
    }

    public static func screenUnderPointer() -> NSScreen? {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens.first
    }

    // MARK: documents

    public func document(for id: CGDirectDisplayID, board: Bool) -> Document {
        let key = OverlayManager.uuid(id)
        let size = OverlayManager.screen(id)?.frame.size ?? .zero
        if board {
            if let d = boards[key] { return d }
            let d = Document(canvasSize: size)
            boards[key] = d
            return d
        }
        if let d = docs[key] { return d }
        let d = Document(canvasSize: size)
        docs[key] = d
        return d
    }

    public var allDocuments: [Document] { Array(docs.values) + Array(boards.values) }

    public func load(_ snap: DrawingStore.Snapshot) {
        for (k, marks) in snap.screens {
            let s = snap.sizes[k].map { CGSize(width: $0[0], height: $0[1]) } ?? .zero
            docs[k] = Document(canvasSize: s, marks: marks)
        }
        for (k, marks) in snap.boards {
            let s = snap.sizes[k].map { CGSize(width: $0[0], height: $0[1]) } ?? .zero
            boards[k] = Document(canvasSize: s, marks: marks)
        }
    }

    public func snapshot() -> DrawingStore.Snapshot {
        var s = DrawingStore.Snapshot()
        for (k, d) in docs where !d.isEmpty {
            s.screens[k] = d.marks
            s.sizes[k] = [Double(d.canvasSize.width), Double(d.canvasSize.height)]
        }
        for (k, d) in boards where !d.isEmpty {
            s.boards[k] = d.marks
            if s.sizes[k] == nil { s.sizes[k] = [Double(d.canvasSize.width), Double(d.canvasSize.height)] }
        }
        return s
    }

    public func clearAllDocuments() {
        for d in docs.values { d.replaceAll([]) }
        for d in boards.values { d.replaceAll([]) }
    }

    // MARK: windows

    public var activeWindow: CanvasWindow? { activeID.flatMap { windows[$0] } }
    public var activeCanvas: CanvasView? { activeWindow?.canvas }
    public var activeDocument: Document? { activeCanvas?.document }

    public func canvas(for doc: Document) -> CanvasView? {
        windows.values.first { $0.canvas.document === doc }?.canvas
    }

    func window(for screen: NSScreen, board: Bool) -> CanvasWindow {
        let id = OverlayManager.displayID(screen)
        let doc = document(for: id, board: board)
        doc.rescale(to: screen.frame.size)
        if let w = windows[id] {
            if w.canvas.document !== doc { w.canvas.setDocument(doc) }
            return w
        }
        let w = CanvasWindow(screen: screen, displayID: id, document: doc)
        w.level = level
        windows[id] = w
        return w
    }

    /// Shows the canvas on the given screen and makes it the one that catches the mouse.
    public func activate(on screen: NSScreen, board: Bool, boardColor: RGBA?) {
        let w = window(for: screen, board: board)
        let newID = w.displayID
        if let old = activeID, old != newID, let ow = windows[old] {
            ow.canvas.textEditor.commit()
            ow.ignoresMouseEvents = true
            ow.canvas.document.select([])
            if ow.canvas.document.isEmpty || board { ow.orderOut(nil) }
        }
        activeID = newID
        let ex = SettingsStore.shared.settings.extras
        w.canvas.setBoard(board ? boardColor : nil, sketch: ex.sketch, grid: ex.grid)
        w.orderFrontRegardless()
        // Other displays keep their drawings visible without catching the mouse.
        for (id, other) in windows where id != newID {
            other.ignoresMouseEvents = true
            if !board, !other.canvas.document.isEmpty, OverlayManager.screen(id) != nil {
                other.canvas.setBoard(nil)
                other.orderFrontRegardless()
            }
        }
    }

    public func setCatching(_ catching: Bool) {
        guard let w = activeWindow else { return }
        if catching {
            w.setCatching(true)
        } else {
            w.canvas.textEditor.commit()
            w.ignoresMouseEvents = true
        }
    }

    /// Drops keyboard focus so typing reaches the app below.
    public func releaseKeyboard() {
        guard let w = activeWindow, w.isKeyWindow else { return }
        w.orderOut(nil)
        w.orderFrontRegardless()
    }

    public func hideAll() {
        for w in windows.values {
            w.canvas.textEditor.commit()
            w.canvas.document.select([])
            w.ignoresMouseEvents = true
            w.orderOut(nil)
        }
        activeID = nil
    }

    /// Display added, removed or resized.
    public func screensChanged(annotating: Bool) {
        let live = Set(NSScreen.screens.map(OverlayManager.displayID))
        for (id, w) in windows where !live.contains(id) {
            w.orderOut(nil)
            w.canvas.document.onChange = nil
            windows.removeValue(forKey: id)
            if activeID == id { activeID = nil }
        }
        for screen in NSScreen.screens {
            let id = OverlayManager.displayID(screen)
            guard let w = windows[id] else { continue }
            w.fit(to: screen)
            w.canvas.document.rescale(to: screen.frame.size)
        }
    }
}
