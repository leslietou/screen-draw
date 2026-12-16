import AppKit
import Carbon.HIToolbox
@testable import ScreenDrawKit

/// Drives a real CanvasView in an offscreen window with synthetic events.
@MainActor
final class CanvasHarness {
    let window: NSWindow
    let view: CanvasView
    let doc = Document(canvasSize: CGSize(width: 800, height: 600))

    init() {
        _ = NSApplication.shared
        window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 800, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        view = CanvasView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), document: doc)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        view.layout()
    }

    /// Model point (top-left) to window point.
    func wp(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: 600 - p.y) }

    func mouse(_ type: NSEvent.EventType, _ p: CGPoint, _ flags: NSEvent.ModifierFlags = [], clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: wp(p), modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
    }

    func drag(_ pts: [CGPoint], _ flags: NSEvent.ModifierFlags = []) {
        view.mouseDown(with: mouse(.leftMouseDown, pts[0], flags))
        for p in pts.dropFirst() { view.mouseDragged(with: mouse(.leftMouseDragged, p, flags)) }
        view.mouseUp(with: mouse(.leftMouseUp, pts.last!, flags))
    }

    func key(_ code: Int, _ chars: String, _ flags: NSEvent.ModifierFlags = []) {
        let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber,
                                 context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: UInt16(code))!
        view.handleKey(e)
    }

    func png(_ path: String) {
        let scale: CGFloat = 1
        let ctx = CGContext(data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(gray: 0.15, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        ctx.scaleBy(x: scale, y: scale)
        view.layer!.render(in: ctx)
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try? rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
func canvasSuite() {
    let h = CanvasHarness()
    let store = SettingsStore.shared
    store.settings = Settings()
    store.settings.drawing.fadeEnabled = false
    let app = AppController.shared
    app.overlayTestDocument = h.doc

    run("pen stroke, fast and sparse") {
        store.settings.drawing.tool = .pen
        let pts = (0...12).map { i -> CGPoint in
            let a = Double(i) / 12 * 2 * .pi
            return CGPoint(x: 150 + cos(a) * 80, y: 150 + sin(a) * 80)
        }
        h.drag(pts)
        check(h.doc.marks.count == 1)
        check(h.doc.marks.first?.tool == .pen)
    }

    run("drawing keys pick tools, colors and width") {
        h.key(kVK_ANSI_R, "r")
        check(store.settings.drawing.tool == .rectangle)
        h.key(kVK_ANSI_2, "2")
        check(store.settings.drawing.colorIndex == 1)
        let w = store.settings.drawing.width
        h.key(kVK_ANSI_RightBracket, "]")
        check(store.settings.drawing.width > w)
        h.key(kVK_ANSI_LeftBracket, "[")
        check(store.settings.drawing.width == w)
    }

    run("every shape, with Shift and Option") {
        h.key(kVK_ANSI_R, "r")
        h.drag([CGPoint(x: 300, y: 80), CGPoint(x: 400, y: 120), CGPoint(x: 420, y: 140)], [.shift])
        let sq = h.doc.marks.last!
        check(sq.tool == .rectangle)
        check(abs(abs(sq.points[1].x - sq.points[0].x) - abs(sq.points[1].y - sq.points[0].y)) < 0.01, "square")
        h.key(kVK_ANSI_C, "c")
        h.key(kVK_ANSI_3, "3")
        h.drag([CGPoint(x: 460, y: 80), CGPoint(x: 600, y: 160)], [.option])
        check(h.doc.marks.last!.tool == .ellipse)
        check(h.doc.marks.last!.style.fillOpacity > 0, "option fill")
        h.key(kVK_ANSI_L, "l")
        h.drag([CGPoint(x: 60, y: 300), CGPoint(x: 200, y: 310)], [.shift])
        check(h.doc.marks.last!.points[1].y == 300, "shift line is level")
        h.key(kVK_ANSI_A, "a")
        h.key(kVK_ANSI_4, "4")
        h.drag([CGPoint(x: 260, y: 300), CGPoint(x: 400, y: 380)])
        check(h.doc.marks.last!.tool == .arrow)
        h.key(kVK_ANSI_H, "h")
        h.key(kVK_ANSI_2, "2")
        h.drag([CGPoint(x: 450, y: 320), CGPoint(x: 520, y: 322), CGPoint(x: 600, y: 318), CGPoint(x: 700, y: 321)])
        check(h.doc.marks.last!.tool == .highlighter)
        h.key(kVK_ANSI_G, "g")
        check(store.settings.drawing.gradient != nil)
        h.key(kVK_ANSI_P, "p")
        h.drag((0...20).map { CGPoint(x: 80 + Double($0) * 12, y: 450 + sin(Double($0) / 2) * 30) })
        if case .gradient = h.doc.marks.last!.style.paint {} else { check(false, "gradient mark") }
        h.key(kVK_ANSI_1, "1")
        check(store.settings.drawing.gradient == nil)
        check(h.doc.marks.count == 7)
    }

    run("text tool commits typed text") {
        h.key(kVK_ANSI_T, "t")
        h.view.mouseDown(with: h.mouse(.leftMouseDown, CGPoint(x: 420, y: 430)))
        h.view.mouseUp(with: h.mouse(.leftMouseUp, CGPoint(x: 420, y: 430)))
        check(h.view.textEditor.isEditing)
        if let f = h.view.subviews.compactMap({ $0 as? NSTextField }).first {
            f.stringValue = "Look here"
        } else { check(false, "editor field") }
        h.view.textEditor.commit()
        check(h.doc.marks.last?.tool == .text)
        check(h.doc.marks.last?.text == "Look here")
        check(!h.view.textEditor.isEditing)
    }

    h.png("/tmp/screendraw-shapes.png")

    run("cmd-drag selects, drag moves, undo and redo") {
        let count = h.doc.marks.count
        let undoSteps = h.doc.undo.undoItems.count
        // Band-select the square and ellipse.
        h.drag([CGPoint(x: 290, y: 60), CGPoint(x: 620, y: 170)], [.command])
        check(h.doc.selection.count == 2, "selected \(h.doc.selection.count)")
        check(h.doc.undo.undoItems.count == undoSteps, "selection adds no undo step")
        // Click on a selected mark without moving: no undo step.
        h.drag([CGPoint(x: 300, y: 100)], [.command])
        check(h.doc.undo.undoItems.count == undoSteps, "click adds no step")
        check(h.doc.selection.count == 2, "click keeps selection")
        let before = h.doc.selectedMarks.map { $0.points[0].x }
        h.drag([CGPoint(x: 300, y: 100), CGPoint(x: 330, y: 150), CGPoint(x: 350, y: 200)], [.command])
        let after = h.doc.selectedMarks.map { $0.points[0].x }
        check(zip(before, after).allSatisfy { $1 - $0 == 50 }, "moved by 50")
        check(h.doc.undo.undoItems.count == undoSteps + 1)
        h.key(kVK_ANSI_Z, "z", [.command])
        check(zip(before, h.doc.selectedMarks.map { $0.points[0].x }).allSatisfy { $0 == $1 }, "undo move")
        h.key(kVK_ANSI_Z, "z", [.command, .shift])
        check(zip(before, h.doc.selectedMarks.map { $0.points[0].x }).allSatisfy { $1 - $0 == 50 }, "redo move")
        // Copy and paste.
        h.key(kVK_ANSI_C, "c", [.command])
        h.key(kVK_ANSI_V, "v", [.command])
        check(h.doc.marks.count == count + 2)
        h.key(kVK_Delete, "\u{8}")
        check(h.doc.marks.count == count)
        h.key(kVK_ANSI_Z, "z", [.command])
        check(h.doc.marks.count == count + 2)
        h.key(kVK_ANSI_Z, "z", [.command])
        check(h.doc.marks.count == count)
    }

    h.png("/tmp/screendraw-moved.png")

    run("eraser removes touched marks, undo brings them back") {
        let count = h.doc.marks.count
        h.doc.select([])
        h.key(kVK_ANSI_E, "e")
        h.drag([CGPoint(x: 60, y: 300), CGPoint(x: 130, y: 300), CGPoint(x: 200, y: 300)])
        check(h.doc.marks.count == count - 1, "erased \(count - h.doc.marks.count)")
        h.key(kVK_ANSI_Z, "z", [.command])
        check(h.doc.marks.count == count)
    }

    run("⌘Delete clears all, undo restores") {
        let count = h.doc.marks.count
        check(count > 0)
        h.key(kVK_Delete, "\u{7F}", [.command])
        check(h.doc.marks.isEmpty)
        h.key(kVK_ANSI_Z, "z", [.command])
        check(h.doc.marks.count == count)
    }

    run("X and O also pick pen and circle") {
        let count = h.doc.marks.count
        h.key(kVK_ANSI_O, "o")
        check(SettingsStore.shared.settings.drawing.tool == .ellipse)
        h.key(kVK_ANSI_X, "x")
        check(SettingsStore.shared.settings.drawing.tool == .pen)
        check(h.doc.marks.count == count, "X no longer clears")
    }

    run("whole-screen zoom: the pen lands under the cursor and marks magnify") {
        h.key(kVK_ANSI_P, "p")
        h.view.setZoom(origin: CGPoint(x: 100, y: 50), level: 2)
        let before = h.doc.marks.count
        h.drag([CGPoint(x: 200, y: 200), CGPoint(x: 300, y: 210), CGPoint(x: 400, y: 220)])
        check(h.doc.marks.count == before + 1)
        if let m = h.doc.marks.last, let first = m.points.first {
            // Screen (200, 200) at 2× from origin (100, 50) is model (200, 150).
            check(abs(first.x - 200) < 1 && abs(first.y - 150) < 1, "first point \(first.x), \(first.y)")
        }
        // The magnified layer puts model (200, 150) back at screen (200, 200).
        let shown = h.view.renderer.root.convert(CGPoint(x: 200, y: 150), to: h.view.layer)
        let flippedY = h.view.layer!.isGeometryFlipped ? shown.y : 600 - shown.y
        check(abs(shown.x - 200) < 1 && abs(flippedY - 200) < 1, "shown at \(shown)")
        check(h.view.viewPoint(CGPoint(x: 200, y: 150)).x == 200)
        h.png("/tmp/screendraw-zoomed.png")
        h.view.clearZoom()
        let back = h.view.renderer.root.convert(CGPoint(x: 200, y: 150), to: h.view.layer)
        check(abs(back.x - 200) < 1, "unzoomed x \(back.x)")
    }

    run("whiteboard: zoom out and move around a bigger board; the pen still lands under the cursor") {
        var cam = BoardCamera()
        cam.zoom(by: 0.5, at: CGPoint(x: 400, y: 300))
        // The spot under the pointer stays put.
        check(abs((cam.origin.x + 400 / cam.level) - 400) < 0.01 && abs((cam.origin.y + 300 / cam.level) - 300) < 0.01)
        cam.zoom(by: 0.01, at: .zero)
        check(cam.level == BoardCamera.minLevel)
        cam = BoardCamera(); cam.pan(by: CGVector(dx: -100, dy: 0))
        check(cam.origin.x == 100, "scrolling left shows what's to the right")

        h.view.setBoard(RGBA(1, 1, 1), sketch: false, grid: true)
        h.view.moveBoard { $0.zoom(by: 0.5, at: .zero) }
        h.view.moveBoard { $0.pan(by: CGVector(dx: -200, dy: 0)) }
        // Origin is now (400, 0) at 0.5×: screen (100, 100) is model (600, 200), past the screen's edge.
        h.key(kVK_ANSI_P, "p")
        h.drag([CGPoint(x: 100, y: 100), CGPoint(x: 150, y: 110), CGPoint(x: 200, y: 120)])
        if let m = h.doc.marks.last, let first = m.points.first {
            check(abs(first.x - 600) < 1 && abs(first.y - 200) < 1, "first point \(first.x), \(first.y)")
        }
        check(AppState.shared.boardZoom == 0.5)
        // Whole-screen zoom stacks on top of the board's view.
        h.view.setZoom(origin: CGPoint(x: 100, y: 0), level: 2)
        check(abs(h.view.zoom!.level - 1) < 0.001 && abs(h.view.zoom!.origin.x - 600) < 0.01)
        h.view.clearZoom()
        h.png("/tmp/screendraw-board-zoomed.png")
        h.view.boardZoom(to: 1)
        check(h.view.document.camera.level == 1)
        h.view.document.camera = BoardCamera()
        h.view.setBoard(nil)
        check(h.view.zoom == nil)
    }

    run("select tool: V, then plain clicks select and drags move, and nothing is drawn") {
        h.key(kVK_ANSI_R, "r")
        h.drag([CGPoint(x: 300, y: 300), CGPoint(x: 400, y: 380)])
        let box = h.doc.marks.last!.id
        h.key(kVK_ANSI_V, "v")
        check(SettingsStore.shared.settings.drawing.tool == .select)
        let count = h.doc.marks.count
        h.drag([CGPoint(x: 300, y: 340), CGPoint(x: 340, y: 360)])
        check(h.doc.marks.count == count, "no new mark")
        check(h.doc.selection == [box], "clicked shape is selected")
        if let m = h.doc.mark(box) { check(abs(m.points[0].x - 340) < 1, "moved to \(m.points[0].x)") }
        // Dragging empty space draws a selection box.
        h.drag([CGPoint(x: 10, y: 10), CGPoint(x: 600, y: 590)])
        check(h.doc.selection.count == h.doc.marks.count)
        h.key(kVK_ANSI_P, "p")
    }
}
