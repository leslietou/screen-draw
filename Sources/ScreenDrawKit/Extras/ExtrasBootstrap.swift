import AppKit
import Combine
import SwiftUI

/// Wires Part 2 features into the core.
@MainActor
enum ExtrasBootstrap {
    static func install() {
        let app = AppController.shared
        guard app.extras == nil else { return }
        let c = ExtrasController()
        app.extras = c
        c.install()
        app.state.extrasAvailable = true
        app.registerHotKeys()
    }
}

@MainActor
public final class ExtrasController: ExtrasHooks {
    let board = WhiteboardEditor()
    let spotlight = SpotlightController()
    let zoom = ZoomController()
    let screenshots = ScreenshotService()
    private var settingsSub: AnyCancellable?
    private var lastExtras = ExtrasSettings()
    private var app: AppController { AppController.shared }

    func install() {
        spotlight.install()
        zoom.install()
        app.effects.extraNeedsWindow = { AppState.shared.spotlightOn || AppState.shared.zoomOn }
        lastExtras = SettingsStore.shared.settings.extras
        settingsSub = SettingsStore.shared.$settings
            .map(\.extras)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] ex in MainActor.assumeIsolated { self?.extrasChanged(ex) } }
    }

    private func extrasChanged(_ ex: ExtrasSettings) {
        let old = lastExtras
        lastExtras = ex
        spotlight.apply()
        zoom.apply()
        if old.sketch != ex.sketch || old.grid != ex.grid || old.whiteboardColor != ex.whiteboardColor {
            board.refreshBoard()
        }
    }

    // MARK: actions

    public func perform(_ action: Action, value: Double?) {
        switch action {
        case .whiteboard:
            app.setWhiteboard(!app.state.whiteboardOn)
        case .spotlight: spotlight.toggle()
        case .spotlightBigger: spotlight.resize(by: 30)
        case .spotlightSmaller: spotlight.resize(by: -30)
        case .magnifier: zoom.toggle(.lens)
        case .zoom: zoom.toggle(.fullScreen)
        case .zoomIn: zoom.changeLevel(up: true)
        case .zoomOut: zoom.changeLevel(up: false)
        case .zoomMode: zoom.switchMode()
        case .screenshot: screenshots.take(copy: false)
        case .screenshotCopy: screenshots.take(copy: true)
        default: break
        }
    }

    // MARK: whiteboard hooks

    public func whiteboardKey(_ e: NSEvent) -> Bool { board.key(e) }
    public func doubleClick(at p: CGPoint, in view: CanvasView) -> Bool { board.doubleClick(at: p, in: view) }
    public func expandGroup(_ ids: Set<UUID>, in doc: Document) -> Set<UUID> { Arrange.expandGroups(ids, in: doc.marks) }
    public func snapArrowEnd(_ p: CGPoint, in doc: Document) -> CGPoint? { board.snapArrowEnd(p, in: doc) }
    public func snapMove(_ d: CGVector, total: CGVector, ids: Set<UUID>, in doc: Document) -> CGVector {
        board.snapMove(d, total: total, ids: ids, in: doc)
    }
    public func bindArrow(_ m: inout Mark, in doc: Document) { board.bindArrow(&m, in: doc) }
    public func finishMove(_ ids: Set<UUID>, total: CGVector, in doc: Document) { board.finishMove(ids, total: total, in: doc) }
    public func duplicate(_ marks: [Mark], offset: CGVector) -> [Mark] { Arrange.duplicate(marks, offset: offset) }
    public func snapPoint(_ p: CGPoint, in doc: Document) -> CGPoint { board.snapPoint(p) }
    public func prepareNewMark(_ m: inout Mark) { board.prepare(&m) }
}
