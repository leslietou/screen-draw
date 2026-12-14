import SwiftUI

struct ShortcutsSettingsView: View {
    @ObservedObject var store: SettingsStore

    private var globalActions: [Action] {
        Action.allCases.filter { $0 != .settings && (!$0.isExtra || AppState.shared.extrasAvailable) }
    }
    /// Tools and colors rarely need a global shortcut, so they sit behind a disclosure.
    private func isToolOrColor(_ a: Action) -> Bool { a.tool != nil || a.colorIndex != nil || a == .gradient }
    @State private var showToolGlobals = false
    private var drawActions: [Action] {
        Action.allCases.filter { $0.allowsDrawKey && (!$0.isExtra || AppState.shared.extrasAvailable) }
    }

    var body: some View {
        let globalIssues = ShortcutConflicts.check(store.settings.shortcuts, failures: HotKeyCenter.shared.failures)
        let drawIssues = ShortcutConflicts.checkDrawing(store.settings.shortcuts)
        Form {
            Section {
                ForEach(globalActions.filter { !isToolOrColor($0) }, id: \.self) { a in
                    row(a, combo: store.settings.shortcuts.globalCombo(a), issue: globalIssues[a], modifiers: true) {
                        store.settings.shortcuts.setGlobal(a, $0)
                    }
                }
                DisclosureGroup("Tools and colors", isExpanded: $showToolGlobals) {
                    ForEach(globalActions.filter(isToolOrColor), id: \.self) { a in
                        row(a, combo: store.settings.shortcuts.globalCombo(a), issue: globalIssues[a], modifiers: true) {
                            store.settings.shortcuts.setGlobal(a, $0)
                        }
                    }
                }
            } header: {
                sectionHeader("Global shortcuts", detail: "Work in any app.", section: .global)
            }
            Section {
                ForEach(drawActions, id: \.self) { a in
                    row(a, combo: store.settings.shortcuts.drawCombo(a), issue: drawIssues[a], modifiers: false) {
                        store.settings.shortcuts.setDrawing(a, $0)
                    }
                }
            } header: {
                sectionHeader("Drawing keys", detail: "Single keys while drawing. ⌘Z undo, ⇧⌘Z redo, ⌘C copy, ⌘V paste, Delete and Esc are fixed.", section: .drawing)
            }
            Section("URL actions") {
                Text("Every action also runs from a link, for Stream Deck, Raycast or Shortcuts. For example screendraw://toggle or screendraw://color?index=2. The README lists them all.")
                    .font(.callout).foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func sectionHeader(_ title: String, detail: String, section: ShortcutSection) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.callout).foregroundStyle(.secondary).fontWeight(.regular)
            }
            Spacer()
            Button("Restore defaults") { store.settings.shortcuts.resetDefaults(section) }
            Button("Clear all") { store.settings.shortcuts.clearAll(section) }
        }
    }

    private func row(_ a: Action, combo: KeyCombo?, issue: String?, modifiers: Bool,
                     set: @escaping (KeyCombo?) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(a.title) {
                ShortcutRecorderView(combo: combo, allowModifiers: modifiers, onChange: set)
                    .frame(width: 120)
            }
            if let issue {
                Label(issue, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
    }
}
