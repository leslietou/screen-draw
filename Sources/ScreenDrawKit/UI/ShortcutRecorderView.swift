import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Click, then press keys. Esc cancels, Delete clears.
struct ShortcutRecorderView: NSViewRepresentable {
    var combo: KeyCombo?
    var allowModifiers: Bool
    var onChange: (KeyCombo?) -> Void

    func makeNSView(context: Context) -> RecorderButton {
        let b = RecorderButton()
        b.allowModifiers = allowModifiers
        b.onChange = onChange
        b.combo = combo
        return b
    }

    func updateNSView(_ b: RecorderButton, context: Context) {
        b.allowModifiers = allowModifiers
        b.onChange = onChange
        if !b.recording { b.combo = combo }
    }
}

final class RecorderButton: NSButton {
    var allowModifiers = true
    var onChange: ((KeyCombo?) -> Void)?
    var combo: KeyCombo? { didSet { updateTitle() } }
    private(set) var recording = false

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(click)
        widthAnchor.constraint(equalToConstant: 120).isActive = true
        updateTitle()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    @objc private func click() {
        recording.toggle()
        if recording {
            window?.makeFirstResponder(self)
            HotKeyCenter.shared.suspend(true)
        } else {
            HotKeyCenter.shared.suspend(false)
        }
        updateTitle()
    }

    private func updateTitle() {
        if recording { title = allowModifiers ? "Press keys…" : "Press a key…" }
        else { title = combo?.display ?? "None" }
        setAccessibilityLabel(recording ? "Recording shortcut" : "Shortcut \(title)")
    }

    override func resignFirstResponder() -> Bool {
        if recording { stop() }
        return super.resignFirstResponder()
    }

    private func stop() {
        recording = false
        HotKeyCenter.shared.suspend(false)
        updateTitle()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if recording { keyDown(with: event); return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { return super.keyDown(with: event) }
        let code = Int(event.keyCode)
        if code == kVK_Escape { stop(); return }
        if code == kVK_Delete || code == kVK_ForwardDelete {
            combo = nil
            onChange?(nil)
            stop()
            return
        }
        if KeyCombo.isModifierKey(code) { return }
        let f = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let c: KeyCombo
        if allowModifiers {
            c = KeyCombo(code, command: f.contains(.command), option: f.contains(.option),
                         shift: f.contains(.shift), control: f.contains(.control))
        } else {
            c = KeyCombo(code)
        }
        // Stop before saving so the new set of hot keys registers once.
        recording = false
        combo = c
        HotKeyCenter.shared.suspend(false)
        onChange?(c)
        updateTitle()
    }
}
