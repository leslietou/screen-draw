import AppKit
import SwiftUI

/// Floating control panel. Never takes the keyboard. Remembers where it was dragged.
final class ToolbarPanel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 100, height: 44),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = WindowLevels.toolbar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = true
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
        contentView = content
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Hosting view whose buttons work on the first click, even when the app is in the background.
final class FirstClickHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The grip at the left of the toolbar. Drags the panel.
final class GripView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(0.45).setFill()
        for row in 0..<3 {
            for col in 0..<2 {
                let r = CGRect(x: bounds.midX - 4 + CGFloat(col) * 5, y: bounds.midY - 7 + CGFloat(row) * 5, width: 2.5, height: 2.5)
                NSBezierPath(ovalIn: r).fill()
            }
        }
    }
}

@MainActor
public final class ToolbarController {
    private var panel: ToolbarPanel?
    private let model = ToolbarModel()
    private var moveObserver: Any?

    private var store: SettingsStore { SettingsStore.shared }

    public func refresh() {
        let state = AppState.shared
        let show = state.annotating && store.settings.toolbar.visible
        if show {
            let p = panel ?? makePanel()
            p.level = state.settingsPause ? WindowLevels.toolbarUnderSettings : WindowLevels.toolbar
            model.refresh()
            p.layoutIfNeeded()
            sizeToFit()
            position()
            // SwiftUI applies state changes (like the whiteboard row) on the next pass. Fit again then.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    self?.sizeToFit()
                    self?.position()
                }
            }
            if !p.isVisible {
                p.alphaValue = 1
                p.orderFrontRegardless()
            }
        } else if let p = panel, p.isVisible {
            p.orderOut(nil)
        }
    }

    func documentChanged() { model.refresh() }

    private func makePanel() -> ToolbarPanel {
        let host = FirstClickHostingView(rootView: ToolbarView(model: model, store: store, state: AppState.shared))
        let grip = GripView()
        let container = NSView()
        container.wantsLayer = true
        let bg = NSVisualEffectView()
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 12
        bg.layer?.masksToBounds = true
        bg.appearance = NSAppearance(named: .vibrantDark)
        // A dark tint keeps white icons readable over light screens and the white board.
        let tint = NSView()
        tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.5).cgColor
        tint.layer?.cornerRadius = 12
        for v in [bg, tint, grip, host] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(v)
        }
        host.appearance = NSAppearance(named: .darkAqua)
        NSLayoutConstraint.activate([
            bg.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bg.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            bg.topAnchor.constraint(equalTo: container.topAnchor),
            bg.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            tint.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            tint.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            tint.topAnchor.constraint(equalTo: container.topAnchor),
            tint.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            grip.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 2),
            grip.topAnchor.constraint(equalTo: container.topAnchor),
            grip.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            grip.widthAnchor.constraint(equalToConstant: 16),
            host.leadingAnchor.constraint(equalTo: grip.trailingAnchor),
            host.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
            host.topAnchor.constraint(equalTo: container.topAnchor),
            host.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        let p = ToolbarPanel(content: container)
        panel = p
        moveObserver = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: p, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.savePosition() }
        }
        return p
    }

    private func sizeToFit() {
        guard let p = panel, let content = p.contentView else { return }
        let size = content.fittingSize
        let origin = p.frame.origin
        p.setFrame(CGRect(origin: origin, size: CGSize(width: max(size.width, 200), height: max(size.height, 44))), display: true)
    }

    private var positioning = false

    /// Places the panel from the saved fraction, on the active display.
    private func position() {
        guard let p = panel else { return }
        let screen = AppState.shared.activeDisplay.flatMap(OverlayManager.screen) ?? OverlayManager.screenUnderPointer() ?? NSScreen.main
        guard let screen else { return }
        let vf = screen.frame
        let t = store.settings.toolbar
        let size = p.frame.size
        let cx = vf.minX + vf.width * CGFloat(t.x ?? 0.5)
        let cy = t.y.map { vf.minY + vf.height * CGFloat($0) } ?? (screen.visibleFrame.maxY - size.height / 2 - 12)
        var r = CGRect(x: cx - size.width / 2, y: cy - size.height / 2, width: size.width, height: size.height)
        r = clamp(r, to: vf)
        positioning = true
        p.setFrame(r, display: true)
        positioning = false
    }

    private func clamp(_ r: CGRect, to vf: CGRect) -> CGRect {
        var r = r
        r.origin.x = min(max(r.minX, vf.minX + 4), vf.maxX - r.width - 4)
        r.origin.y = min(max(r.minY, vf.minY + 4), vf.maxY - r.height - 4)
        return r
    }

    private func savePosition() {
        guard !positioning, let p = panel, p.isVisible,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: p.frame.midX, y: p.frame.midY)) }) else { return }
        let vf = screen.frame
        store.settings.toolbar.x = Double((p.frame.midX - vf.minX) / vf.width)
        store.settings.toolbar.y = Double((p.frame.midY - vf.minY) / vf.height)
        store.settings.toolbar.displayID = OverlayManager.uuid(OverlayManager.displayID(screen))
    }

    func clampToScreen() {
        guard let p = panel, p.isVisible else { return }
        position()
    }
}
