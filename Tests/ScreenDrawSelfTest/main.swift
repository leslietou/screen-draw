import Foundation

// A tiny test runner. Run with: swift run ScreenDrawSelfTest
var failures: [String] = []
var current = ""
var count = 0

func check(_ cond: @autoclosure () -> Bool, _ msg: String = "", file: StaticString = #fileID, line: UInt = #line) {
    count += 1
    if !cond() { failures.append("\(current): \(file):\(line) \(msg)") }
}

func run(_ name: String, _ body: () throws -> Void) {
    current = name
    do { try body() } catch { failures.append("\(name): threw \(error)") }
}

let u = UndoStackTests()
run("undoRedoAdd", u.undoRedoAdd)
run("moveThenUndoRedo", u.moveThenUndoRedo)
run("clickOnSelectedAddsNoStep", u.clickOnSelectedAddsNoStep)
run("fadedMarksLeaveUndo", u.fadedMarksLeaveUndo)
run("clearIsUndoable", u.clearIsUndoable)
run("deleteSelection", u.deleteSelection)
run("rescale", u.rescale)
let g = GeometryTests()
run("noSharpCornersOnSparseInput", g.noSharpCornersOnSparseInput)
run("wobbleIsStableForSeed", g.wobbleIsStableForSeed)
run("liveSmootherDropsJitter", g.liveSmootherDropsJitter)
run("shiftConstraints", g.shiftConstraints)
run("arrowHasHead", g.arrowHasHead)
run("hitTesting", g.hitTesting)
let i = InputTests()
run("urlsParse", i.urlsParse)
run("conflicts", i.conflicts)
run("clearAllSection", i.clearAllSection)
let s = SettingsTests()
run("defaults", s.defaults)
run("partialDataKeepsDefaults", s.partialDataKeepsDefaults)
run("roundTripWithOptionalsAndShortcuts", s.roundTripWithOptionalsAndShortcuts)
run("garbage", s.garbage)
run("markDecodesWithMissingFields", s.markDecodesWithMissingFields)
MainActor.assumeIsolated { runExtraSuites() }

if failures.isEmpty {
    print("All \(count) checks passed.")
    exit(0)
} else {
    print("\(failures.count) of \(count) checks failed:")
    failures.forEach { print("  ✘ \($0)") }
    exit(1)
}
