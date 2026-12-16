import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                Picker("Show Screen Draw in", selection: $store.settings.general.presence) {
                    ForEach(AppPresence.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            Section {
                Picker("Switch key", selection: $store.settings.general.switchKey) {
                    ForEach(SwitchKey.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Text("While you're drawing, \(store.settings.general.switchKey.action) to click your apps instead. In click-through mode it works the other way: clicks reach your apps, and \(store.settings.general.switchKey.action) to draw. Turn click-through mode on and off from the toolbar.")
                    .font(.callout).foregroundStyle(.secondary)
                if store.settings.general.switchKey != .fn {
                    Text("Caps Lock also types capitals while it's on.").font(.callout).foregroundStyle(.secondary)
                }
            } header: { Text("Drawing and clicking") } footer: {
                Text("If holding Fn opens the emoji picker, set System Settings > Keyboard > \"Press 🌐 key to\" to \"Do Nothing\".")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Drawings") {
                Toggle("Remember drawings", isOn: $store.settings.general.keepDrawings)
                Text(store.settings.general.keepDrawings
                     ? "Your marks stay when you press Esc, and are still there the next time you open Screen Draw."
                     : "Pressing Esc clears your marks, so every session starts on a clean screen.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Show the tool and color next to the cursor", isOn: $store.settings.general.showToolIndicator)
                Toggle("Show short messages on screen", isOn: $store.settings.general.showToasts)
                Text("For example \"Screenshot copied\" or \"Draw mode: hold Fn to click through\". They disappear after a moment.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Show shortcut keys on the toolbar", isOn: $store.settings.toolbar.showKeyHints)
            } header: { Text("Toolbar") } footer: {
                Text("Hovering over a button always shows its shortcut.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
