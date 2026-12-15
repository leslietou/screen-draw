import AppKit
import SwiftUI

struct DrawingSettingsView: View {
    @ObservedObject var store: SettingsStore
    private let fonts: [String] = NSFontManager.shared.availableFontFamilies

    var body: some View {
        Form {
            Section("Colors") {
                LabeledContent("Favorites (keys 1 to 5)") {
                    HStack(spacing: 10) {
                        ForEach(0..<5, id: \.self) { i in
                            ColorPicker("Color \(i + 1)", selection: colorBinding($store.settings.drawing.colors[i]), supportsOpacity: false)
                                .labelsHidden()
                        }
                    }
                }
                Button("Restore default colors") { store.settings.drawing.colors = DrawingSettings().colors }
            }
            Section("Line width") {
                SliderRow(title: "W key jumps to", value: $store.settings.drawing.presetWidth, range: 1...32)
                Text("Press W while drawing to switch to this width in one step. Change the width any time with the − and + buttons on the toolbar, or [ and ].")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Text") {
                Picker("Font", selection: $store.settings.drawing.fontName) {
                    ForEach(fonts, id: \.self) { Text($0).tag($0) }
                }
                SliderRow(title: "Default size", value: $store.settings.drawing.fontSize, range: 10...120)
                Toggle("Hide the \"Type here\" hint in new text boxes", isOn: $store.settings.drawing.hidePlaceholder)
                Text("Scroll while typing to resize the text.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Fade") {
                SliderRow(title: "Marks fade after", value: $store.settings.drawing.fadeSeconds, range: 0...10, step: 0.5,
                          format: { AppController.seconds($0) })
                Text("When fade is on, your marks melt away together this long after your last stroke. Turn fade on and off with the timer button on the toolbar, or F. Hold Control while drawing to keep a mark.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
