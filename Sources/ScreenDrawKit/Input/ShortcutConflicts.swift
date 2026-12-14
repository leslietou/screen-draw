import Carbon.HIToolbox
import Foundation

/// Pure checks for shortcut problems. Returns a warning per action.
public enum ShortcutConflicts {
    static let reservedGlobal: [KeyCombo: String] = [
        KeyCombo(kVK_ANSI_Z, command: true): "This takes over Undo (⌘Z) in every app.",
        KeyCombo(kVK_ANSI_Z, command: true, shift: true): "This takes over Redo (⇧⌘Z) in every app.",
        KeyCombo(kVK_ANSI_C, command: true): "This takes over Copy (⌘C) in every app.",
        KeyCombo(kVK_ANSI_V, command: true): "This takes over Paste (⌘V) in every app.",
        KeyCombo(kVK_ANSI_X, command: true): "This takes over Cut (⌘X) in every app.",
        KeyCombo(kVK_ANSI_A, command: true): "This takes over Select All (⌘A) in every app.",
        KeyCombo(kVK_ANSI_Q, command: true): "This takes over Quit (⌘Q) in every app.",
        KeyCombo(kVK_ANSI_W, command: true): "This takes over Close (⌘W) in every app.",
        KeyCombo(kVK_ANSI_S, command: true): "This takes over Save (⌘S) in every app.",
        KeyCombo(kVK_Tab, command: true): "macOS uses ⌘⇥ to switch apps.",
        KeyCombo(kVK_Space, command: true): "macOS uses ⌘Space for Spotlight.",
    ]

    /// Drawing keys the canvas always handles itself.
    static let reservedDrawing: Set<Int> = [kVK_Escape, kVK_Delete, kVK_ForwardDelete, kVK_Return]

    public static func check(_ s: ShortcutSettings, failures: Set<Action> = []) -> [Action: String] {
        var out: [Action: String] = [:]
        var byCombo: [KeyCombo: [Action]] = [:]
        for a in Action.allCases {
            guard let c = s.globalCombo(a) else { continue }
            byCombo[c, default: []].append(a)
            if let msg = reservedGlobal[c] { out[a] = msg }
            if !c.hasModifiers && !isFKey(Int(c.keyCode)) {
                out[a] = "Without a modifier key this blocks typing \(c.display) everywhere."
            }
        }
        for (_, actions) in byCombo where actions.count > 1 {
            for a in actions {
                let others = actions.filter { $0 != a }.map(\.title).joined(separator: ", ")
                out[a] = "Also used by \(others)."
            }
        }
        for a in failures where out[a] == nil {
            out[a] = "macOS or another app already uses this shortcut."
        }
        return out
    }

    public static func checkDrawing(_ s: ShortcutSettings) -> [Action: String] {
        var out: [Action: String] = [:]
        var byCombo: [KeyCombo: [Action]] = [:]
        for a in Action.allCases where a.allowsDrawKey {
            guard let c = s.drawCombo(a) else { continue }
            byCombo[c, default: []].append(a)
            if reservedDrawing.contains(Int(c.keyCode)) { out[a] = "\(c.display) is reserved while drawing." }
        }
        for (_, actions) in byCombo where actions.count > 1 {
            for a in actions {
                let others = actions.filter { $0 != a }.map(\.title).joined(separator: ", ")
                out[a] = "Also used by \(others)."
            }
        }
        return out
    }

    static func isFKey(_ code: Int) -> Bool {
        [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
         kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20].contains(code)
    }
}
