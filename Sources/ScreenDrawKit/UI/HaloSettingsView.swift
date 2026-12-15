import SwiftUI

struct HaloSettingsView: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                Picker("Show the ring", selection: $store.settings.halo.visibility) {
                    ForEach(HaloVisibility.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Text("A ring around your pointer so viewers can follow it. Turn it on and off from the toolbar or the menu bar.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Look") {
                Picker("Shape", selection: $store.settings.halo.shape) {
                    ForEach(HaloShape.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                ColorPicker("Color", selection: colorBinding($store.settings.halo.color), supportsOpacity: false)
                SliderRow(title: "Size", value: $store.settings.halo.size, range: 16...240)
                SliderRow(title: "Ring thickness", value: $store.settings.halo.thickness, range: 1...12)
                SliderRow(title: "Opacity", value: $store.settings.halo.opacity, range: 0.1...1, step: 0.05,
                          format: { "\(Int(($0 * 100).rounded()))%" })
                Toggle("Dashed ring", isOn: $store.settings.halo.dashed)
                Toggle("Glow", isOn: $store.settings.halo.glow)
                Picker("Animation", selection: $store.settings.halo.animationStyle) {
                    ForEach(HaloAnimation.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            Section("Click animations") {
                HStack {
                    Toggle("Left click", isOn: $store.settings.halo.leftRipple)
                    Spacer()
                    ColorPicker("Left click color", selection: colorBinding($store.settings.halo.leftRippleColor), supportsOpacity: false)
                        .labelsHidden()
                }
                HStack {
                    Toggle("Right click", isOn: $store.settings.halo.rightRipple)
                    Spacer()
                    ColorPicker("Right click color", selection: colorBinding($store.settings.halo.rightRippleColor), supportsOpacity: false)
                        .labelsHidden()
                }
            }
        }
        .formStyle(.grouped)
    }
}
