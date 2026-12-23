import SwiftUI

/// Mirrors undo availability so the toolbar can dim the buttons.
@MainActor
final class ToolbarModel: ObservableObject {
    @Published var canUndo = false
    @Published var canRedo = false
    @Published var hasMarks = false

    func refresh() {
        let doc = AppController.shared.overlay.activeDocument
        canUndo = doc?.undo.canUndo ?? false
        canRedo = doc?.undo.canRedo ?? false
        hasMarks = !(doc?.isEmpty ?? true)
    }
}

struct ToolbarView: View {
    @ObservedObject var model: ToolbarModel
    @ObservedObject var store: SettingsStore
    @ObservedObject var state: AppState

    private var d: DrawingSettings { store.settings.drawing }
    private func perform(_ a: Action) { AppController.shared.perform(a) }
    private func key(_ a: Action) -> String {
        store.settings.shortcuts.drawCombo(a).map { " (\($0.display))" } ?? ""
    }

    /// Drawing key and global shortcut together, e.g. " (I or ⌥⇧I)".
    private func keys(_ a: Action) -> String {
        let k = [store.settings.shortcuts.drawCombo(a), store.settings.shortcuts.globalCombo(a)].compactMap { $0?.display }
        return k.isEmpty ? "" : " (" + k.joined(separator: " or ") + ")"
    }

    /// Tooltip for a mode button: its name, whether it's on, and its global shortcut.
    private func mode(_ name: String, on: Bool, _ a: Action) -> String {
        let k = store.settings.shortcuts.globalCombo(a).map { " (\($0.display))" } ?? ""
        return (on ? "\(name) on. Turn off" : name) + k
    }

    private var switchKey: String { store.settings.general.switchKey.action }

    /// The key shown on a button. Only short keys fit, so combos with modifiers stay in the tooltip.
    private func hint(_ a: Action) -> String? {
        guard store.settings.toolbar.showKeyHints, let c = store.settings.shortcuts.drawCombo(a) else { return nil }
        let s = c.display
        return s.count <= 2 ? s : nil
    }

    private let tools: [(Tool, Action)] = [
        (.select, .select), (.pen, .pen), (.highlighter, .highlighter), (.line, .line), (.arrow, .arrow),
        (.rectangle, .rectangle), (.ellipse, .ellipse), (.text, .text), (.eraser, .eraser),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            mainRow
            if state.whiteboardOn {
                WhiteboardBarView(store: store)
            }
        }
        .padding(.vertical, 6)
        .padding(.leading, 2)
        .fixedSize()
    }

    private var mainRow: some View {
        HStack(spacing: 2) {
            drawingTools
                .opacity(toolsLive ? 1 : 0.4)
                .overlay { if !toolsLive { wakeHint } }
                .animation(.easeOut(duration: 0.12), value: toolsLive)
            Spacer().frame(width: 14)
            // Modes you switch on the fly. The menu bar menu has them too, for when you're not drawing.
            ToolButton(symbol: "rectangle.and.pencil.and.ellipsis", label: mode("Whiteboard", on: state.whiteboardOn, .whiteboard),
                       selected: state.whiteboardOn) { perform(.whiteboard) }
            ToolButton(symbol: "cursorarrow.rays", label: mode("Cursor highlight", on: store.settings.halo.enabled, .halo),
                       selected: store.settings.halo.enabled) { perform(.halo) }
            ToolButton(symbol: "flashlight.on.fill", label: mode("Spotlight", on: state.spotlightOn, .spotlight),
                       selected: state.spotlightOn) { perform(.spotlight) }
            ToolButton(symbol: "magnifyingglass.circle", label: mode("Magnifier", on: state.magnifierOn, .magnifier),
                       selected: state.magnifierOn) { perform(.magnifier) }
            ToolButton(symbol: "plus.magnifyingglass", label: mode("Zoom", on: state.zoomOn && !state.magnifierOn, .zoom),
                       selected: state.zoomOn && !state.magnifierOn, unused: state.whiteboardOn) { perform(.zoom) }
            ToolButton(symbol: "cursorarrow.click.2",
                       label: (store.settings.general.interactiveMode
                               ? "Click-through mode on: clicks reach your apps, \(switchKey) to draw. Turn off"
                               : "Click-through mode: let clicks reach your apps") + keys(.interactive),
                       selected: store.settings.general.interactiveMode && !state.whiteboardOn, hint: hint(.interactive),
                       unused: state.whiteboardOn) { perform(.interactive) }
            Spacer().frame(width: 14)
            ToolButton(symbol: "doc.on.doc", label: "Copy screenshot" + keys(.screenshotCopy), selected: false) { perform(.screenshotCopy) }
            ToolButton(symbol: "gearshape", label: "Settings (⌘,)", selected: false) { perform(.settings) }
            Spacer().frame(width: 14)
            ToolButton(symbol: "xmark", label: "Stop annotating (Esc)", selected: false) { perform(.stop) }
        }
    }

    /// The drawing tools only work while the canvas takes your clicks. When clicks pass
    /// through to your apps, they dim so it's clear they need the switch key first.
    private var toolsLive: Bool { state.catchingMouse || !state.annotating }

    /// Shown over the dimmed tools: how to wake them up.
    private var wakeHint: some View {
        let text = wakeText
        return Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.black.opacity(0.75)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.15)))
            .allowsHitTesting(false)
            .accessibilityLabel("Drawing tools are paused. \(text)")
    }

    /// Settings open: close it. Click-through mode: how to draw. Draw mode with the switch key held: let go to draw again.
    private var wakeText: String {
        if state.settingsPause { return "Close Settings to draw" }
        if store.settings.general.interactiveMode {
            let a = switchKey
            return "Click-through mode on. " + a.prefix(1).uppercased() + a.dropFirst() + " to draw"
        }
        switch store.settings.general.switchKey {
        case .fn: return "Let go of Fn to draw"
        case .capsLock: return "Turn off Caps Lock to draw"
        case .both: return "Let go of Fn or turn off Caps Lock to draw"
        }
    }

    @ViewBuilder private var drawingTools: some View {
        HStack(spacing: 2) {
                ForEach(tools, id: \.0) { tool, action in
                    ToolButton(symbol: tool.symbol, label: tool.title + key(action), selected: d.tool == tool, hint: hint(action)) { perform(action) }
                }
                Spacer().frame(width: 14)
                ForEach(0..<5, id: \.self) { i in
                    let selected = d.gradient == nil && d.colorIndex == i
                    let action = [Action.color1, .color2, .color3, .color4, .color5][i]
                    Button { perform(action) } label: {
                        Circle()
                            .fill(Color(cgColor: d.colors[i].cgColor))
                            .frame(width: 16, height: 16)
                            .overlay(Circle().strokeBorder(Color.white.opacity(selected ? 1 : 0.25), lineWidth: selected ? 2 : 1))
                            .frame(width: 30, height: 32)
                            .overlay(alignment: .bottomTrailing) { KeyHint(text: hint(action), selected: false) }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tip("Color \(i + 1)\(key([Action.color1, .color2, .color3, .color4, .color5][i]))")
                    .accessibilityLabel("Color \(i + 1)")
                }
                Button { perform(.gradient) } label: {
                    Circle()
                        .fill(LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().strokeBorder(Color.white.opacity(d.gradient != nil ? 1 : 0.25), lineWidth: d.gradient != nil ? 2 : 1))
                        .frame(width: 30, height: 32)
                        .overlay(alignment: .bottomTrailing) { KeyHint(text: hint(.gradient), selected: false) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tip("Random gradient" + key(.gradient))
                .accessibilityLabel("Random gradient")
                Spacer().frame(width: 14)
                ToolButton(symbol: "minus", label: "Thinner" + key(.thinner), selected: false, hint: hint(.thinner)) { perform(.thinner) }
                Text("\(Int(d.width))")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 22)
                    .accessibilityLabel("Width \(Int(d.width))")
                ToolButton(symbol: "plus", label: "Wider" + key(.wider), selected: false, hint: hint(.wider)) { perform(.wider) }
                Spacer().frame(width: 14)
                ToolButton(symbol: d.fadeEnabled ? "timer" : "infinity",
                           label: (d.fadeEnabled ? "Fade on. Turn off" : "Fade off. Turn on") + key(.fade),
                           selected: false, hint: hint(.fade), unused: state.whiteboardOn) { perform(.fade) }
                ToolButton(symbol: "arrow.uturn.backward", label: "Undo (⌘Z)", selected: false) { perform(.undo) }
                    .disabled(!model.canUndo).opacity(model.canUndo ? 1 : 0.4)
                ToolButton(symbol: "arrow.uturn.forward", label: "Redo (⇧⌘Z)", selected: false) { perform(.redo) }
                    .disabled(!model.canRedo).opacity(model.canRedo ? 1 : 0.4)
                ToolButton(symbol: "trash", label: "Clear (⌘⌫" + (store.settings.shortcuts.drawCombo(.clear).map { " or \($0.display)" } ?? "") + ")",
                           selected: false, hint: hint(.clear)) { perform(.clear) }
                    .disabled(!model.hasMarks).opacity(model.hasMarks ? 1 : 0.4)
        }
    }

    private var gradientColors: [Color] {
        let g = d.gradient ?? [RGBA(hex: 0xFF2D55), RGBA(hex: 0x5E5CE6)]
        return g.map { Color(cgColor: $0.cgColor) }
    }
}

struct ToolButton: View {
    let symbol: String
    let label: String
    let selected: Bool
    var hint: String? = nil
    /// Dimmed and inert, but still shows its tooltip so you can see why.
    var unused = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: { Tooltip.shared.dismiss(); if !unused { action() } }) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 32)
                .foregroundStyle(selected ? Color.black : Color.white.opacity(0.9))
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? Color.white : Color.white.opacity(hover && !unused ? 0.12 : 0))
                )
                .opacity(unused ? 0.35 : 1)
                .overlay(alignment: .bottomTrailing) { KeyHint(text: hint, selected: selected) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .tip(unused ? "Not used on the whiteboard" : label)
        .accessibilityLabel(unused ? "\(label), not used on the whiteboard" : label)
    }
}

/// The small key letter in a toolbar button's corner.
struct KeyHint: View {
    let text: String?
    let selected: Bool

    var body: some View {
        if let text {
            Text(text)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(selected ? Color.black.opacity(0.5) : Color.white.opacity(0.45))
                .padding(.trailing, 3)
                .padding(.bottom, 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
