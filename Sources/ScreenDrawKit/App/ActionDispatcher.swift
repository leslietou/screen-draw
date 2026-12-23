import AppKit
import Carbon.HIToolbox
import Combine

/// The hub. Every trigger calls `perform`. Owns the windows and controllers.
@MainActor
public final class AppController {
    public static let shared = AppController()

    public let state = AppState.shared
    public let store = SettingsStore.shared
    public let overlay = OverlayManager()
    public let modifiers = ModifierWatcher()
    public let focus = FocusKeeper()
    public let fade = FadeScheduler()
    public let drawingStore = DrawingStore()
    public lazy var effects = EffectsController()
    public lazy var toolbar = ToolbarController()
    /// Part 2 hooks. Nil until the extras are wired.
    public var extras: ExtrasHooks?

    private var cancellables: Set<AnyCancellable> = []
    /// Whiteboard turned annotation on, so turning the board off also stops annotating.
    private var annotationFromBoard = false

    private init() {
        modifiers.onChange = { [weak self] _ in self?.updateInputMode() }
        fade.onFire = { [weak self] in self?.fadeDue() }
    }

    /// Lets the self-test point undo, redo and clear at an offscreen canvas.
    var overlayTestDocument: Document?
    var activeDocument: Document? { overlayTestDocument ?? overlay.activeDocument }

    var settings: Settings {
        get { store.settings }
        set { store.settings = newValue }
    }

    // MARK: launch

    public func launch() {
        if settings.general.keepDrawings {
            let (snap, failed) = drawingStore.load()
            overlay.load(snap)
            if failed { toast("Saved drawings could not be read") }
        }
        HotKeyCenter.shared.install()
        HotKeyCenter.shared.onAction = { [weak self] a in self?.perform(a) }
        registerHotKeys()
        store.$settings
            .map(\.shortcuts)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { MainActor.assumeIsolated { self?.registerHotKeys() } } }
            .store(in: &cancellables)
        store.$settings
            .map(\.general.keepDrawings)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] keep in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if keep { self.saveDrawings() } else { self.drawingStore.erase() }
                }
            }
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
        effects.start()
    }

    public func registerHotKeys() {
        let s = settings.shortcuts
        let map: [(Action, KeyCombo)] = Action.allCases.compactMap { a in
            if a.isExtra && !state.extrasAvailable { return nil }
            return s.globalCombo(a).map { (a, $0) }
        }
        HotKeyCenter.shared.register(map)
    }

    /// Second keys for the pen and circle, for people used to other drawing tools.
    /// They only apply when no action is assigned to that key.
    static let secondKeyAliases: [Int: Action] = [kVK_ANSI_X: .pen, kVK_ANSI_O: .ellipse]

    public func drawKeyAction(_ keyCode: Int) -> Action? {
        let s = settings.shortcuts
        let assigned = Action.allCases.first { a in
            a.allowsDrawKey && (!a.isExtra || state.extrasAvailable) && s.drawCombo(a)?.keyCode == UInt32(keyCode)
        }
        if let assigned { return assigned }
        let taken = Action.allCases.contains { s.drawCombo($0)?.keyCode == UInt32(keyCode) }
        return taken ? nil : Self.secondKeyAliases[keyCode]
    }

    // MARK: perform

    public func perform(_ action: Action, value: Double? = nil) {
        if let tool = action.tool {
            setTool(tool)
            return
        }
        if let idx = action.colorIndex {
            settings.drawing.colorIndex = idx
            settings.drawing.gradient = nil
            return
        }
        if state.whiteboardOn, action.unusedOnWhiteboard {
            let name = action == .fade ? "Fade" : action == .interactive ? "Click-through mode" : "Zoom"
            toast("\(name) is not used on the whiteboard")
            return
        }
        switch action {
        case .toggle:
            toggleAnnotation()
        case .start:
            if !state.annotating { startAnnotation(on: OverlayManager.screenUnderPointer()) }
        case .stop:
            stopAnnotation()
        case .interactive:
            settings.general.interactiveMode.toggle()
            let how = settings.general.switchKey.action
            toast(settings.general.interactiveMode ? "Click-through mode: \(how) to draw" : "Draw mode: \(how) to click through")
            updateInputMode()
        case .halo:
            settings.halo.enabled.toggle()
            effects.refresh()
        case .haloBigger, .haloSmaller:
            let step = action == .haloBigger ? 8.0 : -8.0
            settings.halo.size = max(16, min(240, settings.halo.size + step))
            if !settings.halo.enabled { settings.halo.enabled = true }
            effects.refresh()
        case .toolbar:
            settings.toolbar.visible.toggle()
            toolbar.refresh()
            toast(settings.toolbar.visible ? "Toolbar shown" : "Toolbar hidden. ⌥⇧T shows it")
        case .gradient:
            settings.drawing.gradient = AppController.randomGradient()
            toast("Random gradient")
        case .wider, .thinner:
            let list = DrawingSettings.widths
            let w = settings.drawing.width
            let next = action == .wider ? (list.first { $0 > w } ?? list.last!) : (list.last { $0 < w } ?? list.first!)
            settings.drawing.width = next
            toast("Width \(Int(next))")
        case .width:
            let w = value ?? settings.drawing.presetWidth
            settings.drawing.width = max(1, min(64, w))
            toast("Width \(Int(settings.drawing.width))")
        case .undo:
            activeDocument?.performUndo()
        case .redo:
            activeDocument?.performRedo()
        case .clear:
            activeDocument?.clearAll()
        case .fade:
            settings.drawing.fadeEnabled.toggle()
            if settings.drawing.fadeEnabled {
                toast("Fade on (\(AppController.seconds(settings.drawing.fadeSeconds)))")
                restartFadeClock()
            } else {
                toast("Fade off")
                fade.cancel()
                for d in overlay.allDocuments { d.setFadeDeadline(nil, for: Set(d.marks.map(\.id))) }
            }
        case .settings:
            SettingsWindowController.shared.show()
        case .whiteboard, .spotlight, .magnifier, .zoom, .spotlightBigger, .spotlightSmaller, .zoomIn, .zoomOut, .zoomMode,
             .screenshot, .screenshotCopy:
            if let extras { extras.perform(action, value: value) } else { toast("\(action.title) is not available yet") }
        default:
            break
        }
    }

    static func seconds(_ s: Double) -> String {
        s == s.rounded() ? "\(Int(s))s" : String(format: "%.1fs", s)
    }

    static func randomGradient() -> [RGBA] {
        let h = Double.random(in: 0..<1)
        func hsv(_ h: Double) -> RGBA {
            let c = NSColor(calibratedHue: CGFloat(h.truncatingRemainder(dividingBy: 1)), saturation: 0.85, brightness: 1, alpha: 1)
                .usingColorSpace(.sRGB) ?? .red
            return RGBA(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
        }
        return [hsv(h), hsv(h + Double.random(in: 0.15...0.4))]
    }

    func setTool(_ tool: Tool) {
        if overlay.activeCanvas?.textEditor.isEditing == true, tool != .text { overlay.activeCanvas?.textEditor.commit() }
        settings.drawing.tool = tool
        if let c = overlay.activeCanvas {
            c.window?.invalidateCursorRects(for: c)
            if state.annotating { (tool == .select ? NSCursor.arrow : NSCursor.crosshair).set() }
        }
    }

    // MARK: annotation on and off

    public func toggleAnnotation() {
        guard let screen = OverlayManager.screenUnderPointer() else { return }
        if state.annotating {
            // Pointer on another display: move drawing there instead of turning off.
            if OverlayManager.displayID(screen) != state.activeDisplay, !state.whiteboardOn {
                startAnnotation(on: screen)
            } else {
                stopAnnotation()
            }
        } else {
            startAnnotation(on: screen)
        }
    }

    /// From a menu: on or off, never "move to another display".
    public func toggleAnnotationFromMenu() {
        if state.whiteboardOn { setWhiteboard(false) }
        else if state.annotating { stopAnnotation() }
        else { startAnnotation(on: OverlayManager.screenUnderPointer()) }
    }

    public func startAnnotation(on screen: NSScreen?, board: Bool = false) {
        guard let screen else { return }
        if !state.annotating { focus.remember() }
        overlay.activate(on: screen, board: board, boardColor: settings.extras.whiteboardColor)
        state.activeDisplay = overlay.activeID
        state.annotating = true
        state.catchingMouse = false
        modifiers.start()
        updateInputMode(force: true)
        toolbar.refresh()
        effects.refresh()
        restartFadeClock()
    }

    public func stopAnnotation() {
        guard state.annotating else { return }
        let settingsUp = state.settingsPause
        endSettingsPause()
        overlay.activeCanvas?.textEditor.commit()
        if state.whiteboardOn {
            state.whiteboardOn = false
            annotationFromBoard = false
        }
        let keep = settings.general.keepDrawings
        overlay.hideAll()
        if !keep { for d in overlay.docs.values { d.replaceAll([]) } }
        state.annotating = false
        state.catchingMouse = false
        state.activeDisplay = nil
        modifiers.stop()
        fade.cancel()
        toolbar.refresh()
        effects.refresh()
        // Settings is in front, so leave it there.
        if !settingsUp { focus.restore() }
        if keep { saveDrawings() }
    }

    // MARK: Settings while drawing

    /// Settings opened: keep the drawings up, but let it sit on top and take the mouse and keyboard.
    func pauseForSettings() {
        guard state.annotating, !state.settingsPause else { return }
        state.settingsPause = true
        overlay.lowered = true
        pauseFade(true)
        updateInputMode(force: true)
        toolbar.refresh()
    }

    /// Settings closed: draw again where you left off. Marks get their full fade time back.
    func resumeFromSettings() {
        guard state.settingsPause else { return }
        endSettingsPause()
        updateInputMode(force: true)
        toolbar.refresh()
    }

    private func endSettingsPause() {
        guard state.settingsPause else { return }
        state.settingsPause = false
        overlay.lowered = false
        pauseFade(false)
    }

    /// Whiteboard: show the board on the pointer's display.
    public func setWhiteboard(_ on: Bool) {
        if on {
            // The board zooms itself, so whole-screen zoom turns off. The magnifier stays.
            if state.zoomOn && !state.magnifierOn { extras?.perform(.zoom, value: nil) }
            annotationFromBoard = !state.annotating
            state.whiteboardOn = true
            startAnnotation(on: OverlayManager.screenUnderPointer(), board: true)
        } else {
            state.whiteboardOn = false
            if annotationFromBoard {
                annotationFromBoard = false
                stopAnnotation()
            } else if let screen = state.activeDisplay.flatMap(OverlayManager.screen) {
                startAnnotation(on: screen, board: false)
            }
        }
    }

    // MARK: input mode

    public func updateInputMode(force: Bool = false) {
        guard state.annotating else { return }
        let g = settings.general
        var override = false
        if g.fnEnabled && modifiers.fn { override = true }
        if g.capsLockToggle && modifiers.capsLock { override = true }
        var catching = g.interactiveMode ? override : !override
        if state.whiteboardOn { catching = true }
        if state.permissionSetup || state.settingsPause { catching = false }
        if !catching, overlay.activeCanvas?.tools.isDrawing == true { return }
        guard force || catching != state.catchingMouse else { return }
        state.catchingMouse = catching
        overlay.setCatching(catching)
        if !catching && g.interactiveMode && !state.settingsPause {
            overlay.releaseKeyboard()
            focus.restore()
        }
        effects.refresh()
    }

    // MARK: fade

    func pauseFade(_ on: Bool) {
        fade.pause(on)
        if !on { restartFadeClock() }
    }

    /// Every unpinned mark fades a set time after the last drawing.
    func restartFadeClock() {
        fade.cancel()
        let d = settings.drawing
        guard d.fadeEnabled, !fade.paused, state.annotating else { return }
        let deadline = Date().addingTimeInterval(max(0, d.fadeSeconds))
        var any = false
        for doc in overlay.allDocuments where !doc.isEmpty {
            if state.whiteboardOn && overlay.boards.values.contains(where: { $0 === doc }) { continue }
            let ids = Set(doc.marks.filter { !$0.pinned }.map(\.id))
            doc.setFadeDeadline(deadline, for: ids)
            any = any || !ids.isEmpty
        }
        if any { fade.schedule(at: deadline) }
    }

    private func fadeDue() {
        let now = Date().addingTimeInterval(0.05)
        for doc in overlay.allDocuments {
            let ids = Set(doc.marks.filter { m in m.fadeAt.map { $0 <= now } ?? false }.map(\.id))
            guard !ids.isEmpty else { continue }
            if let canvas = overlay.canvas(for: doc), canvas.window?.isVisible == true {
                canvas.renderer.fade(Array(ids))
                DispatchQueue.main.asyncAfter(deadline: .now() + Motion.fadeOut) {
                    MainActor.assumeIsolated { doc.fadeOut(ids) }
                }
            } else {
                doc.fadeOut(ids)
            }
        }
    }

    func marksAdded(_ marks: [Mark], in doc: Document) {
        if !fade.paused { restartFadeClock() }
    }

    func documentChanged() {
        toolbar.documentChanged()
        if settings.general.keepDrawings { saveDrawings() }
    }

    func saveDrawings() {
        drawingStore.save(overlay.snapshot())
    }

    // MARK: screens

    private func screensChanged() {
        overlay.screensChanged(annotating: state.annotating)
        if state.annotating, overlay.activeID == nil {
            // The active display went away. Continue on the pointer's display.
            startAnnotation(on: OverlayManager.screenUnderPointer(), board: state.whiteboardOn)
        }
        toolbar.clampToScreen()
        effects.refresh()
    }

    // MARK: toasts

    public func toast(_ text: String) {
        guard settings.general.showToasts else { return }
        effects.toast(text)
    }

    // MARK: hooks the whiteboard fills in (Part 2)

    func whiteboardKey(_ e: NSEvent) -> Bool { extras?.whiteboardKey(e) ?? false }
    func whiteboardDoubleClick(at p: CGPoint, in view: CanvasView) -> Bool { extras?.doubleClick(at: p, in: view) ?? false }
    func expandGroup(_ ids: Set<UUID>, in doc: Document) -> Set<UUID> { extras?.expandGroup(ids, in: doc) ?? ids }
    func snapArrowEnd(_ p: CGPoint, in doc: Document) -> CGPoint? { extras?.snapArrowEnd(p, in: doc) }
    func snapMove(_ d: CGVector, total: CGVector, ids: Set<UUID>, in doc: Document) -> CGVector {
        extras?.snapMove(d, total: total, ids: ids, in: doc) ?? d
    }
    func bindArrow(_ m: inout Mark, in doc: Document) { extras?.bindArrow(&m, in: doc) }
    func snapPoint(_ p: CGPoint, in doc: Document) -> CGPoint { extras?.snapPoint(p, in: doc) ?? p }
    func prepareNewMark(_ m: inout Mark) { extras?.prepareNewMark(&m) }
    func finishMove(_ ids: Set<UUID>, total: CGVector, in doc: Document) { extras?.finishMove(ids, total: total, in: doc) }

    func duplicate(_ marks: [Mark], offset: CGVector) -> [Mark] {
        if let extras { return extras.duplicate(marks, offset: offset) }
        return marks.map { m in
            var c = m.moved(by: offset)
            c.id = UUID()
            c.fadeAt = nil
            c.created = Date()
            return c
        }
    }
}

/// What Part 2 plugs into the core.
@MainActor
public protocol ExtrasHooks: AnyObject {
    func perform(_ action: Action, value: Double?)
    func whiteboardKey(_ e: NSEvent) -> Bool
    func doubleClick(at p: CGPoint, in view: CanvasView) -> Bool
    func expandGroup(_ ids: Set<UUID>, in doc: Document) -> Set<UUID>
    func snapArrowEnd(_ p: CGPoint, in doc: Document) -> CGPoint?
    func snapMove(_ d: CGVector, total: CGVector, ids: Set<UUID>, in doc: Document) -> CGVector
    func bindArrow(_ m: inout Mark, in doc: Document)
    func finishMove(_ ids: Set<UUID>, total: CGVector, in doc: Document)
    func duplicate(_ marks: [Mark], offset: CGVector) -> [Mark]
    func snapPoint(_ p: CGPoint, in doc: Document) -> CGPoint
    func prepareNewMark(_ m: inout Mark)
}
