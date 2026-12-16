import AppKit

/// The text tool: an inline editor on the canvas. Scroll resizes while typing. Esc commits and exits.
@MainActor
public final class TextEditorController: NSObject, NSTextFieldDelegate {
    unowned let view: CanvasView
    private var field: EditorField?
    private var anchor: CGPoint = .zero
    private var style = MarkStyle(paint: .solid(RGBA(1, 0, 0)), width: 4)
    /// When editing an existing mark, its id. The mark is hidden while editing.
    private var editingID: UUID?
    /// Called on commit instead of adding a mark (used by the whiteboard to edit shape labels).
    var customCommit: ((String) -> Void)?

    init(view: CanvasView) { self.view = view }

    public var isEditing: Bool { field != nil }

    func begin(at p: CGPoint, text: String = "", existing: Mark? = nil, styleOverride: MarkStyle? = nil) {
        commit()
        let d = SettingsStore.shared.settings.drawing
        style = styleOverride ?? existing?.style ?? MarkStyle(paint: d.paint, width: d.width, fontName: d.fontName, fontSize: d.fontSize)
        anchor = p
        editingID = existing?.id
        if let existing { view.renderer.setHidden([existing.id], true) }

        let f = EditorField()
        f.owner = self
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.isEditable = true
        f.isSelectable = true
        f.usesSingleLineMode = true
        f.cell?.wraps = false
        f.cell?.isScrollable = true
        f.delegate = self
        f.stringValue = text
        f.placeholderString = d.hidePlaceholder ? nil : "Type here"
        applyStyle(f)
        view.addSubview(f)
        field = f
        resize()
        AppState.shared.textEditing = true
        view.window?.makeKeyAndOrderFront(nil)
        view.window?.makeFirstResponder(f)
    }

    /// The field matches the board's zoom so the text looks the size it will be.
    private var shownStyle: MarkStyle {
        var s = style
        s.fontSize *= Double(view.zoom?.level ?? 1)
        return s
    }

    func viewChanged() {
        guard let f = field else { return }
        applyStyle(f)
        resize()
    }

    private func applyStyle(_ f: NSTextField) {
        let font = TextMetrics.font(shownStyle)
        f.font = font
        f.textColor = NSColor(cgColor: style.paint.primary.cgColor) ?? .systemRed
        if let ph = f.placeholderString {
            f.placeholderAttributedString = NSAttributedString(string: ph, attributes: [
                .font: font, .foregroundColor: (NSColor(cgColor: style.paint.primary.cgColor) ?? .systemRed).withAlphaComponent(0.45),
            ])
        }
    }

    private func resize() {
        guard let f = field else { return }
        let shown = f.stringValue.isEmpty ? (f.placeholderString ?? " ") : f.stringValue
        let size = TextMetrics.size(shown, style: shownStyle)
        let w = size.width + 12, h = size.height + 4
        // Field origin is bottom-left in view coordinates; the anchor is the text's top-left.
        let top = view.viewPoint(anchor)
        f.frame = CGRect(x: top.x - 2, y: top.y - h, width: w, height: h)
    }

    func scroll(_ e: NSEvent) {
        guard let f = field else { return }
        let delta = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 4 : e.scrollingDeltaY * 2
        let size = max(8, min(300, style.fontSize + Double(delta)))
        guard size != style.fontSize else { return }
        style.fontSize = size
        if editingID == nil, customCommit == nil { SettingsStore.shared.settings.drawing.fontSize = size.rounded() }
        applyStyle(f)
        resize()
    }

    public func controlTextDidChange(_ obj: Notification) { resize() }

    public func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) {
            // Esc: keep the text and leave draw mode in one press.
            commit()
            AppController.shared.perform(.stop)
            return true
        }
        if sel == #selector(NSResponder.insertNewline(_:)) {
            commit()
            return true
        }
        return false
    }

    /// Turns the field into a mark. Empty text adds nothing.
    func commit() {
        guard let f = field else { return }
        field = nil
        let text = f.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        f.delegate = nil
        f.removeFromSuperview()
        AppState.shared.textEditing = false
        view.window?.makeFirstResponder(view)
        let custom = customCommit
        customCommit = nil
        if let custom {
            custom(text)
            editingID = nil
            return
        }
        let doc = view.document
        if let id = editingID {
            editingID = nil
            view.renderer.setHidden([id], false)
            if text.isEmpty { doc.delete([id]); return }
            guard var m = doc.mark(id) else { return }
            if m.text != text || m.style != style {
                doc.delete([id])
                m.id = UUID()
                m.text = text
                m.style = style
                m.textSize = TextMetrics.size(text, style: style)
                doc.add([m])
            }
            return
        }
        guard !text.isEmpty else { return }
        var m = Mark(tool: .text, points: [StrokePoint(anchor)], text: text, style: style)
        m.textSize = TextMetrics.size(text, style: style)
        m.pinned = NSEvent.modifierFlags.contains(.control)
        doc.add([m])
    }
}

/// Forwards scrolls to the editor so the size changes while typing.
final class EditorField: NSTextField {
    weak var owner: TextEditorController?
    override func scrollWheel(with event: NSEvent) { owner?.scroll(event) }
    override var acceptsFirstResponder: Bool { true }
}
