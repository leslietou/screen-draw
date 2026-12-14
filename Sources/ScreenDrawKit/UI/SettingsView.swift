import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        TabView {
            GeneralSettingsView(store: store)
                .tabItem { Label("General", systemImage: "gearshape") }
            DrawingSettingsView(store: store)
                .tabItem { Label("Drawing", systemImage: "scribble") }
            HaloSettingsView(store: store)
                .tabItem { Label("Cursor highlight", systemImage: "circle.dashed") }
            ShortcutsSettingsView(store: store)
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            ExtrasTab.view(store: store)
        }
        .frame(width: 620, height: 560)
    }
}

/// Binds a SwiftUI color picker to an RGBA setting.
func colorBinding(_ b: Binding<RGBA>) -> Binding<Color> {
    Binding(
        get: { Color(cgColor: b.wrappedValue.cgColor) },
        set: { c in
            let ns = NSColor(c).usingColorSpace(.sRGB) ?? .red
            b.wrappedValue = RGBA(Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent), Double(ns.alphaComponent))
        }
    )
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var format: (Double) -> String = { "\(Int($0))" }

    var body: some View {
        LabeledContent(title) {
            HStack {
                // Continuous track (no tick marks); the value snaps to the step.
                Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range)
                    .frame(minWidth: 180)
                Text(format(value)).monospacedDigit().frame(width: 52, alignment: .trailing).foregroundStyle(.secondary)
            }
        }
    }
}
