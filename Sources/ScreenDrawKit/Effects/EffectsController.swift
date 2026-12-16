import AppKit
import QuartzCore

/// Runs the effects window: halo, click ripples, tool indicator, toasts, and Part 2's spotlight.
@MainActor
public final class EffectsController {
    let window = EffectsWindow()
    private let halo = HaloLayer()
    private let indicator = ToolIndicatorLayer()
    private let toastLayer = ToastLayer()
    /// Layers Part 2 adds under the halo (spotlight).
    public let underlay = CALayer()
    private var haloHideWork: DispatchWorkItem?
    private var toastWork: DispatchWorkItem?
    private var toastVisible = false
    private var lastPoint = NSPoint.zero
    /// Extra pointer listeners (spotlight, zoom).
    public var pointerListeners: [(NSPoint) -> Void] = []
    /// Extra reasons to keep the window up and the pointer tracked.
    public var extraNeedsWindow: () -> Bool = { false }

    private var store: SettingsStore { SettingsStore.shared }
    private var state: AppState { AppState.shared }

    init() {
        underlay.isGeometryFlipped = false
        window.root.addSublayer(underlay)
        window.root.addSublayer(halo)
        window.root.addSublayer(indicator)
        window.root.addSublayer(toastLayer)
        halo.isHidden = true
        indicator.isHidden = true
        toastLayer.isHidden = true
    }

    func start() {
        let tracker = PointerTracker.shared
        tracker.onMove = { [weak self] p in self?.moved(p) }
        tracker.onClick = { [weak self] p, right in self?.clicked(p, right: right) }
        refresh()
        NotificationCenter.default.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(force: true) }
        }
    }

    private var haloSettings: HaloSettings { store.settings.halo }
    private var indicatorWanted: Bool {
        state.annotating && state.catchingMouse && store.settings.general.showToolIndicator && !state.textEditing && store.settings.drawing.tool != .select
    }

    /// Only the display you're drawing on draws, so the tool badge shows only there.
    private func indicatorShown(at p: NSPoint) -> Bool {
        guard indicatorWanted, let active = state.activeDisplay else { return false }
        guard let s = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) else { return false }
        return OverlayManager.displayID(s) == active
    }

    /// Re-applies settings and decides what is shown. Cheap; call on any change.
    public func refresh(force: Bool = false) {
        let h = haloSettings
        let needTracking = h.enabled || indicatorWanted || extraNeedsWindow()
        if needTracking { PointerTracker.shared.start() } else { PointerTracker.shared.stop() }
        let needWindow = needTracking || toastVisible
        if needWindow {
            followPointerScreen()
            if !window.isVisible { window.orderFrontRegardless() }
        } else if window.isVisible {
            window.orderOut(nil)
        }
        let scale = window.screen?.backingScaleFactor ?? 2
        if force { halo.apply(HaloSettings(), scale: scale) }
        halo.apply(h, scale: scale)
        Motion.instant {
            halo.isHidden = !h.enabled || h.visibility != .always
            let shown = indicatorShown(at: NSEvent.mouseLocation)
            indicator.isHidden = !shown
            if shown {
                indicator.update(tool: store.settings.drawing.tool, paint: store.settings.drawing.paint, scale: scale)
            }
            place(NSEvent.mouseLocation)
        }
    }

    private func followPointerScreen() {
        let p = NSEvent.mouseLocation
        if let s = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) { window.fit(s) }
    }

    private func place(_ p: NSPoint) {
        let local = window.local(p)
        halo.position = local
        indicator.position = CGPoint(x: local.x + 30, y: local.y + 26)
    }

    private func moved(_ p: NSPoint) {
        lastPoint = p
        if !window.frame.contains(p) { followPointerScreen() }
        let h = haloSettings
        Motion.instant {
            place(p)
            let shown = indicatorShown(at: p)
            indicator.isHidden = !shown
            if shown {
                indicator.update(tool: store.settings.drawing.tool, paint: store.settings.drawing.paint,
                                 scale: window.screen?.backingScaleFactor ?? 2)
            }
            if h.enabled && h.visibility == .moving {
                halo.isHidden = false
            }
        }
        if h.enabled && h.visibility == .moving { scheduleHaloHide(after: Motion.haloIdleHide) }
        for l in pointerListeners { l(p) }
    }

    private func clicked(_ p: NSPoint, right: Bool) {
        let h = haloSettings
        guard h.enabled else { return }
        if !window.frame.contains(p) { followPointerScreen() }
        let scale = window.screen?.backingScaleFactor ?? 2
        if right ? h.rightRipple : h.leftRipple {
            RippleLayer.play(in: window.root, at: window.local(p), color: right ? h.rightRippleColor : h.leftRippleColor,
                             right: right, baseSize: CGFloat(h.size), scale: scale)
        }
        if h.visibility == .click {
            Motion.instant {
                place(p)
                halo.isHidden = false
            }
            scheduleHaloHide(after: Motion.haloClickShow)
        }
    }

    private func scheduleHaloHide(after t: TimeInterval) {
        haloHideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.haloSettings.visibility != .always else { return }
                Motion.instant { self.halo.isHidden = true }
            }
        }
        haloHideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: w)
    }

    // MARK: toasts

    public func toast(_ text: String) {
        toastVisible = true
        followPointerScreen()
        if !window.isVisible { window.orderFrontRegardless() }
        let size = window.root.bounds.size
        toastLayer.show(text, scale: window.screen?.backingScaleFactor ?? 2,
                        center: CGPoint(x: size.width / 2, y: size.height - 120))
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        toastWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.toastLayer.hide()
                DispatchQueue.main.asyncAfter(deadline: .now() + Motion.toastOut) {
                    MainActor.assumeIsolated {
                        self.toastVisible = false
                        self.refresh()
                    }
                }
            }
        }
        toastWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Motion.toastHold, execute: w)
    }
}

/// A dark pill with one line of text.
final class ToastLayer: CALayer {
    private let text = CATextLayer()

    override init() {
        super.init()
        backgroundColor = NSColor(white: 0.08, alpha: 0.85).cgColor
        borderColor = NSColor(white: 1, alpha: 0.15).cgColor
        borderWidth = 0.5
        text.alignmentMode = .center
        text.foregroundColor = NSColor.white.cgColor
        let font = NSFont.systemFont(ofSize: 15, weight: .medium)
        text.font = font
        text.fontSize = 15
        addSublayer(text)
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ s: String, scale: CGFloat, center: CGPoint) {
        let font = NSFont.systemFont(ofSize: 15, weight: .medium)
        let size = (s as NSString).size(withAttributes: [.font: font])
        let w = ceil(size.width) + 36, h: CGFloat = 36
        Motion.instant {
            contentsScale = scale
            text.contentsScale = scale
            bounds = CGRect(x: 0, y: 0, width: w, height: h)
            cornerRadius = h / 2
            position = center
            text.string = s
            text.frame = CGRect(x: 0, y: (h - ceil(size.height)) / 2, width: w, height: ceil(size.height))
            isHidden = false
        }
        removeAllAnimations()
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = presentation()?.opacity ?? 0
        a.toValue = 1
        a.duration = Motion.toastIn
        opacity = 1
        add(a, forKey: "in")
    }

    func hide() {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 1
        a.toValue = 0
        a.duration = Motion.toastOut
        opacity = 0
        add(a, forKey: "out")
    }
}
