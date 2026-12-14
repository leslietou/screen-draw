import AppKit
import QuartzCore

/// Dims the screen except a shape around the pointer. Lives in the effects window.
@MainActor
final class SpotlightController {
    private let layer = CAShapeLayer()
    private var store: SettingsStore { SettingsStore.shared }
    private var effects: EffectsController { AppController.shared.effects }
    private var on: Bool { AppState.shared.spotlightOn }

    init() {
        layer.fillRule = .evenOdd
        layer.isHidden = true
        layer.actions = ["path": NSNull(), "position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
    }

    func install() {
        effects.underlay.addSublayer(layer)
        effects.pointerListeners.append { [weak self] p in self?.follow(p) }
    }

    func toggle() {
        AppState.shared.spotlightOn.toggle()
        AppController.shared.toast(on ? "Spotlight on" : "Spotlight off")
        effects.refresh()
        apply()
    }

    func resize(by d: Double) {
        let s = store.settings.extras
        store.settings.extras.spotlightSize = min(900, max(60, s.spotlightSize + d))
        if !on { toggle() } else { apply() }
    }

    func apply() {
        layer.isHidden = !on
        guard on else { return }
        follow(NSEvent.mouseLocation)
    }

    private func follow(_ p: NSPoint) {
        guard on else { return }
        let w = effects.window
        let local = w.local(p)
        let s = store.settings.extras
        layer.frame = CGRect(origin: .zero, size: w.frame.size)
        layer.fillColor = NSColor.black.withAlphaComponent(CGFloat(s.spotlightDim)).cgColor
        layer.path = Self.path(screen: CGRect(origin: .zero, size: w.frame.size), center: local,
                               size: CGFloat(s.spotlightSize), shape: s.spotlightShape)
    }

    static func hole(center: CGPoint, size: CGFloat, shape: SpotlightShape) -> CGPath {
        let r = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
        switch shape {
        case .circle: return CGPath(ellipseIn: r, transform: nil)
        case .roundedRect:
            let wide = CGRect(x: center.x - size * 0.7, y: center.y - size * 0.4, width: size * 1.4, height: size * 0.8)
            return CGPath(roundedRect: wide, cornerWidth: size * 0.12, cornerHeight: size * 0.12, transform: nil)
        case .squircle: return HaloLayer.superellipse(r, n: 4)
        }
    }

    static func path(screen: CGRect, center: CGPoint, size: CGFloat, shape: SpotlightShape) -> CGPath {
        let p = CGMutablePath()
        p.addRect(screen)
        p.addPath(hole(center: center, size: size, shape: shape))
        return p
    }
}
