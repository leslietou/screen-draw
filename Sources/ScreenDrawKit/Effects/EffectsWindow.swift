import AppKit

/// Click-through panel on the pointer's display for halo, ripples, tool indicator, spotlight and toasts.
final class EffectsWindow: NSPanel {
    let root = CALayer()

    init() {
        let frame = NSScreen.main?.frame ?? .zero
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = WindowLevels.effects
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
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
        guard frame != screen.frame else { return }
        setFrame(screen.frame, display: false)
        Motion.instant { root.frame = CGRect(origin: .zero, size: screen.frame.size) }
        root.contentsScale = screen.backingScaleFactor
    }

    /// Converts a global AppKit point to this window's top-left coordinates.
    func local(_ p: NSPoint) -> CGPoint {
        CGPoint(x: p.x - frame.minX, y: frame.maxY - p.y)
    }
}
