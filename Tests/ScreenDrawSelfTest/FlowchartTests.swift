import AppKit
import Carbon.HIToolbox
@testable import ScreenDrawKit

@MainActor
func flowchartSuite() {
    let h = CanvasHarness()
    let store = SettingsStore.shared
    store.settings = Settings()
    store.settings.drawing.fadeEnabled = false
    let app = AppController.shared
    app.overlayTestDocument = h.doc
    let extras = ExtrasController()
    app.extras = extras
    app.state.extrasAvailable = true
    app.state.whiteboardOn = true
    defer {
        app.state.whiteboardOn = false
        app.extras = nil
        app.state.extrasAvailable = false
    }

    var a: Mark!
    var b: Mark!
    var arrow: Mark!

    run("arrow attaches to two shapes") {
        h.key(kVK_ANSI_R, "r")
        h.drag([CGPoint(x: 100, y: 100), CGPoint(x: 200, y: 180)])
        a = h.doc.marks.last!
        h.drag([CGPoint(x: 400, y: 100), CGPoint(x: 500, y: 180)])
        b = h.doc.marks.last!
        h.key(kVK_ANSI_A, "a")
        h.drag([CGPoint(x: 208, y: 140), CGPoint(x: 300, y: 141), CGPoint(x: 392, y: 140)])
        arrow = h.doc.marks.last!
        check(arrow.tool == .arrow)
        check(arrow.startBinding?.markID == a.id, "start bound")
        check(arrow.endBinding?.markID == b.id, "end bound")
        let s = arrow.points.first!.cg, e = arrow.points.last!.cg
        check(s.x > 200 && s.x < 215, "start on A's edge \(s)")
        check(e.x < 400 && e.x > 385, "end on B's edge \(e)")
    }

    run("moving a shape drags its arrow, one undo step") {
        let before = h.doc.mark(arrow.id)!
        h.drag([CGPoint(x: 450, y: 140), CGPoint(x: 450, y: 250), CGPoint(x: 450, y: 340)], [.command])
        let moved = h.doc.mark(b.id)!
        check(moved.points[0].y > 250, "shape moved")
        let after = h.doc.mark(arrow.id)!
        check(after.points.last!.y > before.points.last!.y + 50, "arrow end followed")
        check(after.endBinding?.markID == b.id, "still attached")
        h.doc.performUndo()
        check(h.doc.mark(b.id)!.points[0].y == b.points[0].y, "shape back")
        check(h.doc.mark(arrow.id)! == before, "arrow back in the same step")
        h.doc.performRedo()
        check(h.doc.mark(arrow.id)!.points.last!.y > before.points.last!.y + 50, "redo moves both")
        h.doc.performUndo()
    }

    run("arrow dragged alone lets go") {
        h.doc.select([])
        let mid = h.doc.mark(arrow.id)!.points[1].cg
        h.drag([mid, CGPoint(x: mid.x, y: mid.y + 60)], [.command])
        let m = h.doc.mark(arrow.id)!
        check(m.startBinding == nil && m.endBinding == nil, "unbound after solo move")
        h.doc.performUndo()
        check(h.doc.mark(arrow.id)!.endBinding?.markID == b.id, "undo restores the attachment")
    }

    run("diamond tool and labels") {
        h.key(kVK_ANSI_D, "d")
        check(store.settings.drawing.tool == .diamond)
        h.drag([CGPoint(x: 100, y: 400), CGPoint(x: 220, y: 480)])
        var d = h.doc.marks.last!
        check(d.tool == .diamond)
        d.label = "Is it ready to ship?"
        h.doc.replace([d])
        check(h.doc.mark(d.id)!.label == "Is it ready to ship?")
        h.doc.performUndo()
        check(h.doc.mark(d.id)!.label.isEmpty, "label edit is undoable")
        h.doc.performRedo()
        var ar = h.doc.mark(arrow.id)!
        ar.label = "yes"
        h.doc.replace([ar])
    }

    run("Cmd+arrow adds a linked shape") {
        h.doc.select([a.id])
        let n = h.doc.marks.count
        h.key(kVK_DownArrow, "", [.command])
        check(h.doc.marks.count == n + 2, "shape and arrow added")
        let added = h.doc.marks.suffix(2)
        let shape = added.first { $0.tool.isShape }
        let link = added.first { $0.tool.isConnector }
        check(shape?.tool == a.tool, "same shape kind")
        check((shape.map { Connector.shapeRect($0).minY } ?? 0) > Connector.shapeRect(a).maxY, "placed below")
        check(link?.startBinding?.markID == a.id && link?.endBinding?.markID == shape?.id, "linked")
        h.doc.performUndo()
        check(h.doc.marks.count == n, "one undo removes both")
    }

    run("group, select together, ungroup") {
        h.doc.select([a.id, b.id])
        h.key(kVK_ANSI_G, "g", [.command])
        let g = h.doc.mark(a.id)!.groupID
        check(g != nil && g == h.doc.mark(b.id)!.groupID, "grouped")
        h.doc.select([])
        h.drag([CGPoint(x: 150, y: 140), CGPoint(x: 150, y: 140)], [.command])
        check(h.doc.selection == [a.id, b.id], "click selects the group \(h.doc.selection.count)")
        h.key(kVK_ANSI_G, "g", [.command, .shift])
        check(h.doc.mark(a.id)!.groupID == nil, "ungrouped")
    }

    run("align and distribute") {
        var x = h.doc.mark(b.id)!
        x = x.moved(by: CGVector(dx: 0, dy: 37))
        let out = Arrange.align([h.doc.mark(a.id)!, x], .top)
        check(out.count == 2 && abs(Connector.shapeRect(out[0]).minY - Connector.shapeRect(out[1]).minY) < 0.01)
        let r = { (x: Double) in Mark(tool: .rectangle, points: [StrokePoint(x: x, y: 0), StrokePoint(x: x + 40, y: 40)], style: MarkStyle(paint: .solid(RGBA(hex: 0xFF0000)), width: 4)) }
        let d = Arrange.distribute([r(0), r(70), r(300)], horizontal: true)
        let xs = d.map { Connector.shapeRect($0).minX }.sorted()
        check(xs.count == 3 && abs((xs[1] - xs[0]) - (xs[2] - xs[1])) < 0.01, "even gaps \(xs)")
    }

    run("Option-drag duplicates") {
        h.doc.select([])
        let n = h.doc.marks.count
        h.drag([CGPoint(x: 150, y: 140), CGPoint(x: 150, y: 200), CGPoint(x: 150, y: 260)], [.command, .option])
        check(h.doc.marks.count == n + 1, "one copy \(h.doc.marks.count - n)")
        check(h.doc.mark(a.id)!.points == a.points, "original stays")
        h.doc.performUndo()
        check(h.doc.marks.count == n)
    }

    run("snap to grid") {
        store.settings.extras.grid = true
        h.key(kVK_ANSI_R, "r")
        h.drag([CGPoint(x: 613, y: 417), CGPoint(x: 700, y: 470), CGPoint(x: 757, y: 529)])
        let m = h.doc.marks.last!
        check(m.points.allSatisfy { Int($0.x) % 20 == 0 && Int($0.y) % 20 == 0 }, "on grid \(m.points)")
        h.doc.performUndo()
        store.settings.extras.grid = false
    }

    run("export PNG and SVG") {
        store.settings.extras.boardFill = .hatch
        var c = h.doc.mark(a.id)!
        c.fill = .hatch
        c.label = "Start"
        h.doc.replace([c])
        let png = BoardExporter.png(h.doc.marks, background: RGBA(hex: 0xFFFFFF), sketch: true)
        check(png != nil && png!.count > 2000, "png")
        try? png?.write(to: URL(fileURLWithPath: "/tmp/sd-board.png"))
        let clean = BoardExporter.png(h.doc.marks, background: RGBA(hex: 0xFFFFFF), sketch: false)
        try? clean?.write(to: URL(fileURLWithPath: "/tmp/sd-board-clean.png"))
        let svg = BoardExporter.svg(h.doc.marks, background: RGBA(hex: 0xFFFFFF), sketch: true) ?? ""
        try? svg.write(toFile: "/tmp/sd-board.svg", atomically: true, encoding: .utf8)
        check(svg.contains("<svg") && svg.contains("Start") && svg.contains("ready to ship"))
        let parser = XMLParser(data: Data(svg.utf8))
        check(parser.parse(), "svg is well-formed: \(String(describing: parser.parserError))")
        check(BoardExporter.png([], background: RGBA(hex: 0xFFFFFF), sketch: true) == nil, "empty board")
    }
}

@MainActor
func zoomSpotlightSuite() {
    run("magnifier glass shader compiles") {
        // A shader error makes the magnifier quietly fall back to the plain lens.
        check(GlassLensLayer.make() != nil, "glass lens shader failed to build")
    }
    run("zoom math") {
        let screen = CGSize(width: 1000, height: 800)
        let l = ZoomMath.lensSource(pointer: CGPoint(x: 500, y: 400), screen: screen, viewSize: 300, level: 2)
        check(l == CGRect(x: 425, y: 325, width: 150, height: 150))
        let edge = ZoomMath.lensSource(pointer: CGPoint(x: 5, y: 790), screen: screen, viewSize: 300, level: 2)
        check(edge.minX == 0 && edge.maxY == 800, "kept on screen")
        for p in [CGPoint(x: 0, y: 0), CGPoint(x: 333, y: 512), CGPoint(x: 1000, y: 800)] {
            let f = ZoomMath.fullSource(pointer: p, screen: screen, level: 3)
            let shown = CGPoint(x: f.minX + p.x / 3, y: f.minY + p.y / 3)
            check(abs(shown.x - p.x) < 0.001 && abs(shown.y - p.y) < 0.001, "pointer stays put at \(p)")
        }
        check(ZoomMath.step(2, up: true) == 3 && ZoomMath.step(2, up: false) == 1.5 && ZoomMath.step(8, up: true) == 8)
    }

    run("whole-screen zoom: zoom toward the pointer, then pan, never off screen") {
        let screen = CGSize(width: 1000, height: 800)
        let o = ZoomMath.fullSource(pointer: CGPoint(x: 600, y: 300), screen: screen, level: 2).origin
        // Zooming from 2x to 4x keeps the spot under the pointer in place.
        let p = CGPoint(x: 600, y: 300)
        let o4 = ZoomMath.rezoom(o, level: 2, to: 4, about: p, screen: screen)
        let before = CGPoint(x: o.x + p.x / 2, y: o.y + p.y / 2), after = CGPoint(x: o4.x + p.x / 4, y: o4.y + p.y / 4)
        check(abs(before.x - after.x) < 0.001 && abs(before.y - after.y) < 0.001, "spot stays under pointer")
        // Dragging the picture right shows more of the left side.
        let moved = ZoomMath.pan(o4, by: CGVector(dx: 100, dy: 0), level: 4, screen: screen)
        check(abs(moved.x - (o4.x - 25)) < 0.001 && moved.y == o4.y)
        // Panning or zooming can't leave the screen.
        let far = ZoomMath.pan(o4, by: CGVector(dx: -99999, dy: 99999), level: 4, screen: screen)
        check(far.x == 750 && far.y == 0, "clamped at \(far)")
        let corner = ZoomMath.rezoom(.zero, level: 2, to: 1.5, about: CGPoint(x: 1000, y: 800), screen: screen)
        check(corner.x >= 0 && corner.y >= 0 && corner.x <= 1000 - 1000 / 1.5 + 0.001)
    }

    run("zoom crop shows the right part of the image") {
        // Top half red, bottom half blue. Crop the top half the way the zoom window does.
        let w = 40, hgt = 40
        let ctx = CGContext(data: nil, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: 20))
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 20, width: w, height: 20))
        let img = ctx.makeImage()!
        let root = CALayer()
        root.isGeometryFlipped = true
        root.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        let layer = CALayer()
        layer.frame = root.bounds
        layer.contents = img
        layer.contentsGravity = .resize
        layer.contentsRect = ZoomMath.contentsRect(CGRect(x: 0, y: 0, width: 40, height: 20), screen: CGSize(width: 40, height: 40))
        root.addSublayer(layer)
        let out = CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 160,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        root.render(in: out)
        let px = out.data!.assumingMemoryBound(to: UInt8.self)
        let mid = 20 * 160 + 20 * 4
        check(px[mid] > 200 && px[mid + 2] < 50, "top half (red) fills the view: r\(px[mid]) b\(px[mid + 2])")
    }

    run("spotlight hole") {
        let p = SpotlightController.path(screen: CGRect(x: 0, y: 0, width: 800, height: 600), center: CGPoint(x: 400, y: 300),
                                         size: 200, shape: .circle)
        check(!p.contains(CGPoint(x: 400, y: 300), using: .evenOdd), "center is clear")
        check(p.contains(CGPoint(x: 50, y: 50), using: .evenOdd), "outside is dimmed")
        for s in SpotlightShape.allCases {
            check(!SpotlightController.hole(center: .zero, size: 100, shape: s).boundingBoxOfPath.isEmpty)
        }
    }
}

/// Takes one real capture of the main display. Needs Screen Recording for the terminal; skipped without it.
@MainActor
func captureSuite() {
    run("screen capture") {
        guard CGPreflightScreenCaptureAccess(), let screen = NSScreen.main else { print("  (capture skipped: no permission)"); return }
        var result: CGImage?
        var done = false
        Task { @MainActor in
            result = try? await ScreenCapturer.image(displayID: OverlayManager.displayID(screen), scale: screen.backingScaleFactor, skipping: [])
            done = true
        }
        let end = Date().addingTimeInterval(10)
        while !done && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        check(result != nil, "got an image")
        check(result.map { $0.width == Int(screen.frame.width * screen.backingScaleFactor) } ?? false, "full resolution")
    }
}
