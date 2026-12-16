@preconcurrency import IOSurface
import AppKit
import Carbon.HIToolbox
import QuartzCore
@preconcurrency import ScreenCaptureKit

/// Pure math for what part of the screen the zoom shows. Top-left origin, points.
public enum ZoomMath {
    /// The screen area shown in the lens, kept inside the screen.
    public static func lensSource(pointer p: CGPoint, screen: CGSize, viewSize: CGFloat, level: CGFloat) -> CGRect {
        let s = min(viewSize / max(level, 1), min(screen.width, screen.height))
        let x = min(max(p.x - s / 2, 0), screen.width - s)
        let y = min(max(p.y - s / 2, 0), screen.height - s)
        return CGRect(x: x, y: y, width: s, height: s)
    }

    /// Whole-screen zoom: the point under the pointer stays under the pointer.
    public static func fullSource(pointer p: CGPoint, screen: CGSize, level: CGFloat) -> CGRect {
        let l = max(level, 1)
        let px = min(max(p.x, 0), screen.width), py = min(max(p.y, 0), screen.height)
        return CGRect(x: px * (1 - 1 / l), y: py * (1 - 1 / l), width: screen.width / l, height: screen.height / l)
    }

    /// Keeps a whole-screen view inside the screen.
    public static func clamp(_ o: CGPoint, screen: CGSize, level: CGFloat) -> CGPoint {
        let l = max(level, 1)
        return CGPoint(x: min(max(o.x, 0), screen.width - screen.width / l),
                       y: min(max(o.y, 0), screen.height - screen.height / l))
    }

    /// Changes the level while the spot under the pointer stays under the pointer.
    public static func rezoom(_ o: CGPoint, level: CGFloat, to new: CGFloat, about p: CGPoint, screen: CGSize) -> CGPoint {
        let m = CGPoint(x: o.x + p.x / level, y: o.y + p.y / level)
        return clamp(CGPoint(x: m.x - p.x / new, y: m.y - p.y / new), screen: screen, level: new)
    }

    /// Moves the view as if the picture were dragged by d screen points.
    public static func pan(_ o: CGPoint, by d: CGVector, level: CGFloat, screen: CGSize) -> CGPoint {
        clamp(CGPoint(x: o.x - d.dx / level, y: o.y - d.dy / level), screen: screen, level: level)
    }

    /// Converts a top-left source rect into a contentsRect for the zoom window's flipped layers (unit space, top-left).
    public static func contentsRect(_ r: CGRect, screen: CGSize) -> CGRect {
        CGRect(x: r.minX / screen.width, y: r.minY / screen.height,
               width: r.width / screen.width, height: r.height / screen.height)
    }

    public static func text(_ l: Double) -> String {
        l == l.rounded() ? "\(Int(l))×" : String(format: "%.1f×", l)
    }

    public static let levels: [Double] = [1.5, 2, 3, 4, 6, 8]

    public static func step(_ level: Double, up: Bool) -> Double {
        if up { return levels.first { $0 > level + 0.01 } ?? levels.last! }
        return levels.last { $0 < level - 0.01 } ?? levels.first!
    }
}

/// Click-through window that shows the magnified screen.
final class ZoomWindow: NSPanel {
    let root = CALayer()
    init() {
        super.init(contentRect: NSScreen.main?.frame ?? .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = WindowLevels.zoom
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        sharingType = .none
        let v = ZoomInputView(frame: CGRect(origin: .zero, size: frame.size))
        v.wantsLayer = true
        root.isGeometryFlipped = true
        root.frame = v.bounds
        v.layer?.addSublayer(root)
        contentView = v
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func fit(_ screen: NSScreen) {
        setFrame(screen.frame, display: false)
        Motion.instant { root.frame = CGRect(origin: .zero, size: screen.frame.size) }
        root.contentsScale = screen.backingScaleFactor
    }

    func local(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x - frame.minX, y: frame.maxY - p.y) }
}

/// Takes the trackpad and mouse while the whole screen is zoomed: scroll or drag to move around,
/// ⌘-scroll or pinch to zoom. Clicks into apps can't land right while zoomed, so nothing is lost.
final class ZoomInputView: NSView {
    var onScroll: ((NSEvent) -> Void)?
    var onMagnify: ((NSEvent) -> Void)?
    var onDrag: ((NSEvent) -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) { onScroll?(event) }
    override func magnify(with event: NSEvent) { onMagnify?(event) }
    override func mouseDown(with event: NSEvent) { NSCursor.closedHand.push() }
    override func mouseDragged(with event: NSEvent) { onDrag?(event) }
    override func mouseUp(with event: NSEvent) { NSCursor.pop() }
}

/// Magnifier that follows the pointer, or zooms the whole screen.
@MainActor
final class ZoomController: NSObject, SCStreamOutput, SCStreamDelegate {
    private let window = ZoomWindow()
    private let dim = CAShapeLayer()
    private let lens = CALayer()
    private let image = CALayer()
    private let border = CAShapeLayer()
    private var stream: SCStream?
    private var displayID: CGDirectDisplayID?
    private var starting = false
    private let queue = DispatchQueue(label: "screendraw.zoom")
    private var store: SettingsStore { SettingsStore.shared }
    private var state: AppState { AppState.shared }

    override init() {
        super.init()
        dim.fillRule = .evenOdd
        lens.masksToBounds = true
        image.contentsGravity = .resize
        image.magnificationFilter = .linear
        border.fillColor = nil
        lens.addSublayer(image)
        for l in [dim, lens, border, badge] { window.root.addSublayer(l) }
        badge.backgroundColor = NSColor(white: 0.1, alpha: 0.85).cgColor
        badge.cornerRadius = 14
        badge.isHidden = true
        badgeText.fontSize = 13
        badgeText.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        badgeText.foregroundColor = NSColor.white.cgColor
        badgeText.alignmentMode = .center
        badge.addSublayer(badgeText)
        if let v = window.contentView as? ZoomInputView {
            v.onScroll = { [weak self] e in self?.scroll(e) }
            v.onMagnify = { [weak self] e in self?.magnify(e) }
            v.onDrag = { [weak self] e in self?.pan(CGVector(dx: e.deltaX, dy: e.deltaY)) }
        }
        CanvasView.zoomScroll = { [weak self] e in self?.scroll(e) }
        CanvasView.zoomMagnify = { [weak self] e in self?.magnify(e) }
    }

    // MARK: whole-screen zoom controls

    private let badge = CALayer()
    private let badgeText = CATextLayer()
    private var escKey: UInt32?
    private var fullLevel: CGFloat = 2
    var fullScreenActive: Bool { state.zoomOn && capturedMode == .fullScreen }

    /// Plain scroll moves around; ⌘-scroll zooms toward the pointer.
    func scroll(_ e: NSEvent) {
        guard fullScreenActive else { return }
        if e.modifierFlags.contains(.command) {
            let dy = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY : e.scrollingDeltaY * 6
            zoom(by: exp(dy * 0.012), at: NSEvent.mouseLocation)
        } else {
            let k: CGFloat = e.hasPreciseScrollingDeltas ? 1 : 12
            pan(CGVector(dx: e.scrollingDeltaX * k, dy: e.scrollingDeltaY * k))
        }
    }

    func magnify(_ e: NSEvent) {
        guard fullScreenActive else { return }
        zoom(by: 1 + e.magnification, at: NSEvent.mouseLocation)
    }

    private func pan(_ d: CGVector) {
        guard fullScreenActive, let o = fullOrigin else { return }
        fullOrigin = ZoomMath.pan(o, by: d, level: fullLevel, screen: window.frame.size)
        applyFull()
    }

    private func zoom(by factor: CGFloat, at p: NSPoint) {
        guard fullScreenActive, let o = fullOrigin else { return }
        var new = min(max(fullLevel * factor, 1), 8)
        // Zooming all the way out stops at 100% and stays in zoom. Esc or the shortcut ends it.
        if new < 1.02 { new = 1 }
        fullOrigin = ZoomMath.rezoom(o, level: fullLevel, to: new, about: window.local(p), screen: window.frame.size)
        fullLevel = new
        applyFull()
    }

    private func startFull(at p: NSPoint) {
        fullLevel = CGFloat(store.settings.extras.zoomLevel)
        let size = window.frame.size
        fullOrigin = ZoomMath.fullSource(pointer: window.local(p), screen: size, level: fullLevel).origin
        Motion.instant {
            lens.frame = CGRect(origin: .zero, size: size)
            lens.cornerRadius = 0
            lens.mask = nil
            image.frame = lens.bounds
            border.path = nil
            dim.path = nil
        }
        window.ignoresMouseEvents = false
        if escKey == nil {
            escKey = HotKeyCenter.shared.addTemporary(keyCode: UInt32(kVK_Escape), modifiers: 0) { [weak self] in self?.stop() }
        }
        applyFull()
    }

    private func endFull() {
        if let k = escKey { HotKeyCenter.shared.removeTemporary(k); escKey = nil }
        window.ignoresMouseEvents = true
        Motion.instant { badge.isHidden = true }
        badgeHide?.cancel(); badgeLevel = 0
        // Remember the level you ended on for next time.
        if capturedMode == .fullScreen, fullLevel >= 1.5 { store.settings.extras.zoomLevel = Double((fullLevel * 2).rounded() / 2) }
    }

    private var badgeHide: DispatchWorkItem?
    private var badgeLevel: CGFloat = 0

    private func updateBadge() {
        // Pans don't change the level, so they don't bring the label back.
        let shown = (fullLevel * 10).rounded()
        guard shown != badgeLevel else { return }
        badgeLevel = shown
        badgeHide?.cancel()
        let hide = DispatchWorkItem { [weak self] in
            guard let self else { return }
            CATransaction.begin(); CATransaction.setAnimationDuration(0.4)
            self.badge.opacity = 0
            CATransaction.commit()
        }
        badgeHide = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: hide)
        badge.opacity = 1
        let text = "Zoom \(ZoomMath.text(Double((fullLevel * 10).rounded() / 10)))  ·  Esc to exit"
        let w: CGFloat = CGFloat(text.count) * 7.6 + 28
        Motion.instant {
            badge.isHidden = false
            badge.frame = CGRect(x: (window.frame.width - w) / 2, y: 44, width: w, height: 28)
            badgeText.frame = CGRect(x: 0, y: 6, width: w, height: 18)
            badgeText.string = text
            badgeText.contentsScale = window.backingScaleFactor
        }
    }

    func install() {
        AppController.shared.effects.pointerListeners.append { [weak self] p in self?.follow(p) }
    }

    func toggle() {
        if state.zoomOn { stop() } else { ScreenCapturePermission.ensure { [weak self] in self?.start() } }
    }

    func changeLevel(up: Bool) {
        if fullScreenActive {
            zoom(by: CGFloat(ZoomMath.step(Double(fullLevel), up: up)) / fullLevel, at: NSEvent.mouseLocation)
            return
        }
        store.settings.extras.zoomLevel = ZoomMath.step(store.settings.extras.zoomLevel, up: up)
        AppController.shared.toast("Zoom \(ZoomMath.text(store.settings.extras.zoomLevel))")
        if !state.zoomOn { toggle() } else { follow(NSEvent.mouseLocation) }
    }

    func switchMode() {
        store.settings.extras.zoomMode = store.settings.extras.zoomMode == .lens ? .fullScreen : .lens
        AppController.shared.toast(store.settings.extras.zoomMode.title)
        if !state.zoomOn { toggle() } else { restartForMode() }
    }

    /// Whole-screen zoom sits under the drawing layer, so you can draw on the magnified screen.
    /// The lens stays on top and magnifies your drawings with everything else.
    private var capturedMode: ZoomMode?
    private func restartForMode() {
        let screen = displayID.flatMap { id in NSScreen.screens.first { OverlayManager.displayID($0) == id } }
        clearCanvasZoom()
        restart(on: screen ?? OverlayManager.screenUnderPointer() ?? NSScreen.main)
    }

    // Whole-screen view position, top-left. It stays put until you scroll or drag.
    private var fullOrigin: CGPoint?

    private func applyFull() {
        guard let o = fullOrigin else { return }
        let size = window.frame.size
        let level = fullLevel
        let src = CGRect(origin: o, size: CGSize(width: size.width / level, height: size.height / level))
        Motion.instant { image.contentsRect = ZoomMath.contentsRect(src, screen: size) }
        if let id = displayID { AppController.shared.overlay.windows[id]?.canvas.setZoom(origin: o, level: level) }
        updateBadge()
    }

    private func clearCanvasZoom() {
        fullOrigin = nil
        AppController.shared.overlay.windows.values.forEach { $0.canvas.clearZoom() }
    }

    func start() {
        state.zoomOn = true
        AppController.shared.effects.refresh()
        restart(on: OverlayManager.screenUnderPointer() ?? NSScreen.main)
    }

    func stop() {
        endFull()
        state.zoomOn = false
        stream?.stopCapture { _ in }
        stream = nil
        displayID = nil
        window.orderOut(nil)
        Motion.instant { image.contents = nil }
        clearCanvasZoom()
        capturedMode = nil
        AppController.shared.effects.refresh()
    }

    /// Settings changed while zooming.
    func apply() {
        guard state.zoomOn else { return }
        if capturedMode != nil, capturedMode != store.settings.extras.zoomMode { restartForMode() }
        else if fullScreenActive {
            let want = CGFloat(store.settings.extras.zoomLevel)
            if abs(want - fullLevel) > 0.25 {
                let c = NSPoint(x: window.frame.midX, y: window.frame.midY)
                zoom(by: want / fullLevel, at: c)
            }
        } else { follow(NSEvent.mouseLocation) }
    }

    private func restart(on screen: NSScreen?) {
        guard let screen, !starting else { return }
        let id = OverlayManager.displayID(screen)
        stream?.stopCapture { _ in }
        stream = nil
        endFull()
        clearCanvasZoom()
        displayID = id
        let mode = store.settings.extras.zoomMode
        capturedMode = mode
        window.level = mode == .fullScreen ? NSWindow.Level(rawValue: WindowLevels.canvas.rawValue - 1) : WindowLevels.zoom
        window.fit(screen)
        Motion.instant { image.contents = nil }
        window.orderFrontRegardless()
        if mode == .fullScreen { startFull(at: NSEvent.mouseLocation) } else { follow(NSEvent.mouseLocation) }
        starting = true
        var skip: Set<CGWindowID> = [CGWindowID(window.windowNumber)]
        skip.insert(CGWindowID(AppController.shared.effects.window.windowNumber))
        let scale = screen.backingScaleFactor
        Task { @MainActor in
            defer { self.starting = false }
            do {
                let (filter, display) = mode == .fullScreen
                    ? try await ScreenCapturer.filterWithoutApp(for: id)
                    : try await ScreenCapturer.filter(for: id, skipping: skip)
                guard self.state.zoomOn, self.displayID == id else { return }
                let c = SCStreamConfiguration()
                c.width = Int(CGFloat(display.width) * scale)
                c.height = Int(CGFloat(display.height) * scale)
                c.minimumFrameInterval = CMTime(value: 1, timescale: 60)
                c.showsCursor = false
                c.queueDepth = 4
                c.pixelFormat = kCVPixelFormatType_32BGRA
                let s = SCStream(filter: filter, configuration: c, delegate: self)
                try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.queue)
                try await s.startCapture()
                self.stream = s
            } catch {
                self.stop()
                AppController.shared.toast("Zoom needs Screen Recording permission")
            }
        }
    }

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, FrameInfo.isComplete(sb), let pb = CMSampleBufferGetImageBuffer(sb),
              let surface = CVPixelBufferGetIOSurface(pb)?.takeUnretainedValue() else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard self.state.zoomOn else { return }
                Motion.instant { self.image.contents = surface }
            }
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard self.state.zoomOn else { return }
                self.stop()
                AppController.shared.toast("Zoom stopped")
            }
        }
    }

    private func follow(_ p: NSPoint) {
        guard state.zoomOn, capturedMode != .fullScreen else { return }
        // Compare by display, not by frame: on the edge between two screens a point can sit
        // "inside" one screen yet "outside" the window fitted to it, which looped forever.
        if let s = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }),
           OverlayManager.displayID(s) != displayID {
            restart(on: s)
            return
        }
        let ex = store.settings.extras
        let size = window.frame.size
        let local = window.local(p)
        let level = CGFloat(ex.zoomLevel)
        Motion.instant {
            let v = CGFloat(ex.zoomSize)
            let frame = CGRect(x: local.x - v / 2, y: local.y - v / 2, width: v, height: v)
            let shape = ex.zoomShape == .circle
                ? CGPath(ellipseIn: CGRect(origin: .zero, size: frame.size), transform: nil)
                : CGPath(roundedRect: CGRect(origin: .zero, size: frame.size), cornerWidth: 22, cornerHeight: 22, transform: nil)
            lens.frame = frame
            let m = CAShapeLayer()
            m.path = shape
            lens.mask = m
            image.frame = lens.bounds
            let src = ZoomMath.lensSource(pointer: local, screen: size, viewSize: v, level: level)
            image.contentsRect = ZoomMath.contentsRect(src, screen: size)
            var t = CGAffineTransform(translationX: frame.minX, y: frame.minY)
            border.path = ex.zoomBorder ? shape.copy(using: &t) : nil
            border.strokeColor = NSColor.white.withAlphaComponent(0.9).cgColor
            border.lineWidth = 3
            border.shadowOpacity = 0.35
            border.shadowRadius = 8
            border.shadowOffset = .zero
            border.shadowColor = NSColor.black.cgColor
            if ex.zoomDim {
                let d = CGMutablePath()
                d.addRect(CGRect(origin: .zero, size: size))
                d.addPath(shape, transform: CGAffineTransform(translationX: frame.minX, y: frame.minY))
                dim.frame = CGRect(origin: .zero, size: size)
                dim.path = d
                dim.fillColor = NSColor.black.withAlphaComponent(0.5).cgColor
            } else {
                dim.path = nil
            }
        }
    }
}
