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
                Toggle("Interactive mode", isOn: $store.settings.general.interactiveMode)
                Text(store.settings.general.interactiveMode
                     ? "Clicks and typing reach your apps while drawings stay visible. Hold Fn to draw."
                     : "Annotation catches the mouse. Hold Fn to click through to the app below.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Hold Fn to switch between drawing and clicking", isOn: $store.settings.general.fnEnabled)
                Toggle("Caps Lock switches too (press once, press again to switch back)", isOn: $store.settings.general.capsLockToggle)
                if store.settings.general.capsLockToggle {
                    Text("Caps Lock also turns on capitals while it is on.").font(.callout).foregroundStyle(.secondary)
                }
            } header: { Text("Drawing and clicking") } footer: {
                Text("If holding Fn opens the emoji picker, set System Settings > Keyboard > \"Press 🌐 key to\" to \"Do Nothing\".")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Drawings") {
                Toggle("Keep drawings when annotation turns off and across launches", isOn: $store.settings.general.keepDrawings)
                Toggle("Show the tool and color next to the cursor", isOn: $store.settings.general.showToolIndicator)
                Toggle("Show short tips on screen", isOn: $store.settings.general.showToasts)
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
