import AppKit
import SwiftUI

/// Toolbar tooltips. macOS only shows `.help` tooltips for the active app, and Screen Draw
/// stays in the background so it never steals focus. This draws its own, under the pointer.
@MainActor
final class Tooltip {
    static let shared = Tooltip()

    private var panel: NSPanel?
    private var pending: DispatchWorkItem?
    private var cooling: DispatchWorkItem?
    private var owner: UUID?
    /// Once one tip has shown, moving to the next button shows its tip right away.
    private var warm = false

    func enter(_ text: String, id: UUID) {
        owner = id
        pending?.cancel(); cooling?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.show(text) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (warm ? 0.05 : 0.6), execute: work)
    }

    func exit(id: UUID) {
        guard owner == id else { return }
        owner = nil
        pending?.cancel()
        panel?.orderOut(nil)
        let cool = DispatchWorkItem { [weak self] in self?.warm = false }
        cooling = cool
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: cool)
    }

    /// Hides any tip at once, for example when a button is clicked.
    func dismiss() {
        pending?.cancel()
        panel?.orderOut(nil)
    }

    private func show(_ text: String) {
        let p = panel ?? makePanel()
        panel = p
        let host = NSHostingView(rootView: TooltipLabel(text: text))
        let size = host.fittingSize
        host.frame = CGRect(origin: .zero, size: size)
        p.contentView = host
        let m = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(m, $0.frame, false) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? .infinite
        var origin = CGPoint(x: m.x - 6, y: m.y - 24 - size.height)
        if origin.y < area.minY { origin.y = m.y + 16 }
        origin.x = min(max(origin.x, area.minX + 4), area.maxX - size.width - 4)
        p.setFrame(CGRect(origin: origin, size: size), display: true)
        p.orderFrontRegardless()
        warm = true
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = NSWindow.Level(rawValue: WindowLevels.zoom.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.animationBehavior = .none
        p.sharingType = .none   // stays out of screenshots and recordings, like the toolbar
        return p
    }
}

struct TooltipLabel: View {
    let text: String

    /// "Pen (P)" splits into "Pen" and key chips; "Clear (⌘⌫ or X)" gives two chips.
    private var parts: (label: String, keys: [String]) {
        guard text.hasSuffix(")"), let open = text.range(of: " (", options: .backwards) else { return (text, []) }
        let inner = String(text[open.upperBound..<text.index(before: text.endIndex)])
        guard !inner.contains("("), inner.count <= 16 else { return (text, []) }
        return (String(text[..<open.lowerBound]), inner.components(separatedBy: " or "))
    }

    var body: some View {
        let p = parts
        HStack(spacing: 6) {
            Text(p.label)
            ForEach(Array(p.keys.enumerated()), id: \.offset) { i, k in
                if i > 0 { Text("or").foregroundStyle(.white.opacity(0.55)) }
                Text(k)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.14)))
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(white: 0.12).opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
        .fixedSize()
    }
}

private struct TipModifier: ViewModifier {
    let text: String
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content
            .onHover { inside in
                if inside { Tooltip.shared.enter(text, id: id) } else { Tooltip.shared.exit(id: id) }
            }
            .onDisappear { Tooltip.shared.exit(id: id) }
            .accessibilityLabel(text)
    }
}

extension View {
    /// A tooltip that shows even while Screen Draw is in the background.
    func tip(_ text: String) -> some View { modifier(TipModifier(text: text)) }
}
