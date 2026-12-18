import CoreGraphics
import Foundation
@testable import ScreenDrawKit

private func pen(_ pts: [(Double, Double)]) -> Mark {
    Mark(tool: .pen, points: pts.map { StrokePoint(x: $0.0, y: $0.1) }, style: MarkStyle(paint: .solid(RGBA(1, 0, 0)), width: 4))
}

struct UndoStackTests {
    func undoRedoAdd() {
        let d = Document()
        let m = pen([(0, 0), (10, 10)])
        d.add([m])
        check(d.marks.count == 1)
        d.performUndo()
        check(d.marks.isEmpty)
        d.performRedo()
        check(d.marks.count == 1)
    }

    func moveThenUndoRedo() {
        let d = Document()
        let m = pen([(0, 0), (10, 10)])
        d.add([m])
        d.translate([m.id], by: CGVector(dx: 5, dy: 0))
        d.translate([m.id], by: CGVector(dx: 5, dy: 0))
        d.commitMove([m.id], total: CGVector(dx: 10, dy: 0))
        check(d.marks[0].points[0].x == 10)
        d.performUndo()
        check(d.marks[0].points[0].x == 0)
        d.performRedo()
        check(d.marks[0].points[0].x == 10)
        d.performUndo()
        d.performUndo()
        check(d.marks.isEmpty)
    }

    func clickOnSelectedAddsNoStep() {
        let d = Document()
        d.add([pen([(0, 0), (10, 10)])])
        let before = d.undo.undoItems.count
        d.commitMove([d.marks[0].id], total: .zero)
        check(d.undo.undoItems.count == before)
    }

    func fadedMarksLeaveUndo() {
        let d = Document()
        let a = pen([(0, 0), (1, 1)]), b = pen([(5, 5), (6, 6)])
        d.add([a])
        d.add([b])
        d.fadeOut([a.id])
        check(d.undo.undoItems.count == 1)
        d.performUndo()
        check(d.marks.isEmpty)
        check(!d.undo.canUndo)
    }

    func clearIsUndoable() {
        let d = Document()
        d.add([pen([(0, 0), (1, 1)]), pen([(2, 2), (3, 3)])])
        d.clearAll()
        check(d.marks.isEmpty)
        d.performUndo()
        check(d.marks.count == 2)
    }

    func deleteSelection() {
        let d = Document()
        let a = pen([(0, 0), (1, 1)])
        d.add([a, pen([(9, 9), (10, 10)])])
        d.select([a.id])
        d.deleteSelection()
        check(d.marks.count == 1)
        check(d.selection.isEmpty)
        d.performUndo()
        check(d.marks.count == 2)
    }

    func rescale() {
        let d = Document(canvasSize: CGSize(width: 100, height: 100))
        d.add([pen([(50, 50), (60, 60)])])
        d.rescale(to: CGSize(width: 200, height: 100))
        check(d.marks[0].points[0].x == 100)
        check(d.marks[0].points[0].y == 50)
    }
}

struct GeometryTests {
    /// Fast, sparse points around a circle. The smoothed stroke must stay round.
    func noSharpCornersOnSparseInput() {
        let pts = (0..<9).map { i -> StrokePoint in
            let a = Double(i) / 8 * 2 * .pi
            return StrokePoint(x: 200 + cos(a) * 100, y: 200 + sin(a) * 100)
        }
        let dense = StrokeSmoother.densify(pts)
        check(dense.count > 100)
        var maxTurn = 0.0
        for i in 2..<dense.count {
            let a = atan2(dense[i - 1].y - dense[i - 2].y, dense[i - 1].x - dense[i - 2].x)
            let b = atan2(dense[i].y - dense[i - 1].y, dense[i].x - dense[i - 1].x)
            var d = abs(b - a)
            if d > .pi { d = 2 * .pi - d }
            maxTurn = max(maxTurn, d)
        }
        check(maxTurn < 0.35, "max turn \(maxTurn)")
    }

    func wobbleIsStableForSeed() {
        let pts = (0..<50).map { StrokePoint(x: Double($0) * 4, y: 10) }
        let a = Wobble.apply(pts, seed: 42, width: 4)
        let b = Wobble.apply(pts, seed: 42, width: 4)
        let c = Wobble.apply(pts, seed: 43, width: 4)
        check(a == b)
        check(a != c)
        check(a.allSatisfy { abs($0.y - 10) < 2 })
    }

    func liveSmootherDropsJitter() {
        var s = LiveSmoother()
        s.add(StrokePoint(x: 0, y: 0))
        s.add(StrokePoint(x: 0.5, y: 0.5))
        check(s.points.count == 1)
        s.add(StrokePoint(x: 20, y: 0))
        check(s.points.count == 2)
    }

    func shiftConstraints() {
        let e = ShapePaths.constrainLine(from: .zero, to: CGPoint(x: 100, y: 10))
        check(abs(e.y) < 0.001)
        let d = ShapePaths.constrainLine(from: .zero, to: CGPoint(x: 100, y: 90))
        check(abs(d.x - d.y) < 0.001)
        let sq = ShapePaths.constrainSquare(from: .zero, to: CGPoint(x: -50, y: 20))
        check(sq == CGPoint(x: -50, y: 50))
    }

    func arrowHasHead() {
        let p = ShapePaths.arrow(.zero, CGPoint(x: 100, y: 0), width: 4)
        let box = p.boundingBoxOfPath
        check(box.height > 10)
    }

    func hitTesting() {
        let line = Mark(tool: .line, points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 100, y: 0)],
                        style: MarkStyle(paint: .solid(RGBA(1, 0, 0)), width: 2))
        check(HitTest.hits(line, point: CGPoint(x: 50, y: 4)))
        check(!HitTest.hits(line, point: CGPoint(x: 50, y: 30)))
        var rect = Mark(tool: .rectangle, points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 100, y: 100)],
                        style: MarkStyle(paint: .solid(RGBA(1, 0, 0)), width: 2))
        check(!HitTest.hits(rect, point: CGPoint(x: 50, y: 50)))
        rect.style.fillOpacity = 0.25
        check(HitTest.hits(rect, point: CGPoint(x: 50, y: 50)))
        var text = Mark(tool: .text, points: [StrokePoint(x: 10, y: 10)], text: "Hi", style: MarkStyle(paint: .solid(RGBA(1, 0, 0)), width: 2))
        text.textSize = CGSize(width: 40, height: 30)
        check(HitTest.hits(text, point: CGPoint(x: 30, y: 20)))
        let band = HitTest.marks(in: [line, rect, text], intersecting: CGRect(x: 5, y: 5, width: 30, height: 30))
        check(band.count == 2)
    }
}

struct InputTests {
    func urlsParse() {
        for a in Action.allCases {
            let r = URLRouter.parse(URL(string: "screendraw://\(a.urlName)")!)
            check(r?.action == a)
        }
        check(URLRouter.parse(URL(string: "screendraw://width?value=8")!) == .init(action: .width, value: 8))
        check(URLRouter.parse(URL(string: "screendraw://color?index=3")!)?.action == .color3)
        check(URLRouter.parse(URL(string: "screendraw://click-through")!)?.action == .interactive)
        // The whiteboard turns off fade, click-through and zoom, but keeps the magnifier and spotlight.
        check(Action.fade.unusedOnWhiteboard && Action.interactive.unusedOnWhiteboard && Action.zoom.unusedOnWhiteboard)
        check(!Action.magnifier.unusedOnWhiteboard && !Action.spotlight.unusedOnWhiteboard && !Action.halo.unusedOnWhiteboard)
        check(URLRouter.parse(URL(string: "screendraw://nope")!) == nil)
        check(URLRouter.parse(URL(string: "https://toggle")!) == nil)
        check(URLRouter.parse(URL(string: "screendraw://color?index=9")!) == nil)
    }

    func conflicts() {
        var s = ShortcutSettings()
        check(ShortcutConflicts.check(s).isEmpty)
        s.setGlobal(.clear, KeyCombo(6, command: true)) // Cmd+Z
        check(ShortcutConflicts.check(s)[.clear] != nil)
        s.setGlobal(.clear, KeyCombo.optShift(2)) // same as toggle
        let issues = ShortcutConflicts.check(s)
        check(issues[.clear] != nil && issues[.toggle] != nil)
        s.setGlobal(.clear, nil)
        s.setDrawing(.pen, KeyCombo(37)) // L, same as line
        check(ShortcutConflicts.checkDrawing(s)[.pen] != nil)
        check(ShortcutConflicts.checkDrawing(ShortcutSettings()).isEmpty)
    }

    func clearAllSection() {
        var s = ShortcutSettings()
        s.clearAll(.global)
        check(s.globalCombo(.toggle) == nil)
        check(s.drawCombo(.pen) != nil)
        s.resetDefaults(.global)
        check(s.globalCombo(.toggle) == .optShift(2))
    }
}

struct SettingsTests {
    func defaults() {
        let s = Settings()
        check(s.drawing.fadeSeconds == 3)
        check(s.halo.opacity == 0.75)
        check(s.general.keepDrawings == false)
    }

    func partialDataKeepsDefaults() throws {
        let json = #"{"drawing":{"width":9},"halo":{"size":"oops"},"unknown":1}"#
        let s = Settings.decode(Data(json.utf8))
        check(s.drawing.width == 9)
        check(s.drawing.fadeSeconds == 3)
        check(s.halo.size == HaloSettings().size)
        // Settings saved before key hints existed still get them, on.
        let old = Settings.decode(Data(#"{"toolbar":{"visible":false}}"#.utf8))
        check(old.toolbar.visible == false)
        check(old.toolbar.showKeyHints == true)
        // Both switch keys off stranded interactive mode with no way to draw; loading repairs it.
        let stranded = Settings.decode(Data(#"{"general":{"fnEnabled":false,"capsLockToggle":false,"interactiveMode":true}}"#.utf8))
        check(stranded.general.fnEnabled == true)
        check(stranded.general.switchKey == .fn)
        // The switch-key choice maps onto the two keys and never turns both off.
        var g = GeneralSettings()
        for k in SwitchKey.allCases {
            g.switchKey = k
            check(g.switchKey == k)
            check(g.fnEnabled || g.capsLockToggle)
        }
    }

    func roundTripWithOptionalsAndShortcuts() throws {
        var s = Settings()
        s.toolbar.x = 0.3
        s.drawing.gradient = [RGBA(1, 0, 0), RGBA(0, 0, 1)]
        s.shortcuts.setGlobal(.clear, KeyCombo.optShift(7))
        s.shortcuts.setGlobal(.toggle, nil)
        let back = Settings.decode(try JSONEncoder().encode(s))
        check(back == s)
    }

    func garbage() {
        check(Settings.decode(Data("nope".utf8)) == Settings())
    }

    func markDecodesWithMissingFields() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","tool":"pen","points":[{"x":1,"y":2,"pressure":0.5}],"style":{"paint":{"solid":{"_0":{"r":1,"g":0,"b":0,"a":1}}},"width":4,"fillOpacity":0,"fontName":"x","fontSize":10}}"#
        let m = try JSONDecoder().decode(Mark.self, from: Data(json.utf8))
        check(m.points.count == 1)
        check(m.pinned == false)
    }
}
