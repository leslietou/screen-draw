import AppKit
@testable import ScreenDrawKit

@MainActor
func fadeSuite() {
    let app = AppController.shared
    let store = SettingsStore.shared
    run("marks fade after the set time; pinned marks stay") {
        store.settings.drawing.fadeEnabled = true
        store.settings.drawing.fadeSeconds = 0.3
        let doc = app.overlay.document(for: CGMainDisplayID(), board: false)
        doc.replaceAll([])
        let style = MarkStyle(paint: .solid(RGBA(1, 0, 0)), width: 4)
        var pinned = Mark(tool: .line, points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 9, y: 9)], style: style)
        pinned.pinned = true
        doc.add([Mark(tool: .line, points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 5, y: 5)], style: style), pinned])
        app.state.annotating = true
        app.restartFadeClock()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        check(doc.marks.count == 2, "not yet")
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        check(doc.marks.count == 1, "faded \(doc.marks.count)")
        check(doc.marks.first?.pinned == true)
        app.state.annotating = false
        doc.replaceAll([])
        store.settings.drawing.fadeEnabled = false
    }

    run("drawings save and load") {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sd-store-\(UUID())")
        let ds = DrawingStore(directory: dir)
        var snap = DrawingStore.Snapshot()
        snap.screens["X"] = [Mark(tool: .pen, points: [StrokePoint(x: 1, y: 2)], style: MarkStyle(paint: .gradient(RGBA(1, 0, 0), RGBA(0, 0, 1)), width: 3))]
        snap.sizes["X"] = [100, 50]
        ds.save(snap, debounce: 0)
        let (back, failed) = ds.load()
        check(!failed)
        check(back.screens["X"]?.count == 1)
        check(back.screens["X"]?.first?.style.paint == snap.screens["X"]?.first?.style.paint)
        try? Data("garbage".utf8).write(to: dir.appendingPathComponent("drawings.json"))
        let (empty, failed2) = ds.load()
        check(failed2 && empty.screens.isEmpty, "bad file treated as empty")
    }
}
