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
                SliderRow(title: "Width", value: $store.settings.drawing.width, range: 1...32)
                SliderRow(title: "Preset width (W key)", value: $store.settings.drawing.presetWidth, range: 1...32)
            }
            Section("Text") {
                Picker("Font", selection: $store.settings.drawing.fontName) {
                    ForEach(fonts, id: \.self) { Text($0).tag($0) }
                }
                SliderRow(title: "Default size", value: $store.settings.drawing.fontSize, range: 10...120)
                Toggle("Hide the \"Type here\" placeholder", isOn: $store.settings.drawing.hidePlaceholder)
                Text("Scroll while typing to resize the text.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Fade") {
                Toggle("Fade drawings away", isOn: $store.settings.drawing.fadeEnabled)
                SliderRow(title: "Fade after", value: $store.settings.drawing.fadeSeconds, range: 0...10, step: 0.5,
                          format: { AppController.seconds($0) })
                    .disabled(!store.settings.drawing.fadeEnabled)
                Text("Hold Control while drawing to keep a mark on screen.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
