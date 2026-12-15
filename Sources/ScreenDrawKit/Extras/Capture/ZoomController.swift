@preconcurrency import IOSurface
import AppKit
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
        let v = NSView(frame: CGRect(origin: .zero, size: frame.size))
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
        for l in [dim, lens, border] { window.root.addSublayer(l) }
    }

    func install() {
        AppController.shared.effects.pointerListeners.append { [weak self] p in self?.follow(p) }
    }

    func toggle() {
        if state.zoomOn { stop() } else { ScreenCapturePermission.ensure { [weak self] in self?.start() } }
    }

    func changeLevel(up: Bool) {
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

    // Whole-screen view position. It eases toward the pointer, and holds still while you draw.
    private var fullOrigin: CGPoint?
    private var fullTarget: CGPoint = .zero
    private var easeTimer: Timer?

    private var drawingNow: Bool {
        state.catchingMouse && (NSEvent.pressedMouseButtons & 1) != 0
    }

    private func applyFull() {
        guard let o = fullOrigin else { return }
        let size = window.frame.size
        let level = CGFloat(store.settings.extras.zoomLevel)
        let src = CGRect(origin: o, size: CGSize(width: size.width / level, height: size.height / level))
        Motion.instant { image.contentsRect = ZoomMath.contentsRect(src, screen: size) }
        if let id = displayID { AppController.shared.overlay.windows[id]?.canvas.setZoom(origin: o, level: level) }
    }

    private func easeStep() {
        guard var o = fullOrigin else { easeTimer?.invalidate(); easeTimer = nil; return }
        if drawingNow { return }
        let dx = fullTarget.x - o.x, dy = fullTarget.y - o.y
        if abs(dx) < 0.5 && abs(dy) < 0.5 {
            o = fullTarget
            easeTimer?.invalidate(); easeTimer = nil
        } else {
            o.x += dx * 0.35; o.y += dy * 0.35
        }
        fullOrigin = o
        applyFull()
    }

    private func clearCanvasZoom() {
        fullOrigin = nil
        easeTimer?.invalidate(); easeTimer = nil
        AppController.shared.overlay.windows.values.forEach { $0.canvas.clearZoom() }
    }

    func start() {
        state.zoomOn = true
        AppController.shared.effects.refresh()
        restart(on: OverlayManager.screenUnderPointer() ?? NSScreen.main)
    }

    func stop() {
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
        if capturedMode != nil, capturedMode != store.settings.extras.zoomMode { restartForMode() } else { follow(NSEvent.mouseLocation) }
    }

    private func restart(on screen: NSScreen?) {
        guard let screen, !starting else { return }
        let id = OverlayManager.displayID(screen)
        stream?.stopCapture { _ in }
        stream = nil
        clearCanvasZoom()
        displayID = id
        let mode = store.settings.extras.zoomMode
        capturedMode = mode
        window.level = mode == .fullScreen ? NSWindow.Level(rawValue: WindowLevels.canvas.rawValue - 1) : WindowLevels.zoom
        window.fit(screen)
        Motion.instant { image.contents = nil }
        window.orderFrontRegardless()
        follow(NSEvent.mouseLocation)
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
        guard state.zoomOn else { return }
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
            if ex.zoomMode == .fullScreen {
                let src = ZoomMath.fullSource(pointer: local, screen: size, level: level)
                lens.frame = CGRect(origin: .zero, size: size)
                lens.cornerRadius = 0
                lens.mask = nil
                image.frame = lens.bounds
                border.path = nil
                dim.path = nil
                // Hold the view still mid-stroke so the mark doesn't slide away from the pen.
                if !drawingNow { fullTarget = src.origin }
                if fullOrigin == nil { fullOrigin = fullTarget }
                applyFull()
                if easeTimer == nil {
                    easeTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                        MainActor.assumeIsolated { self?.easeStep() }
                    }
                }
                return
            }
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
