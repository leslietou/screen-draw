import SwiftUI

/// The settings tab for the whiteboard, spotlight, zoom and screenshots.
enum ExtrasTab {
    @ViewBuilder @MainActor
    static func view(store: SettingsStore) -> some View {
        ExtrasSettingsView(store: store)
            .tabItem { Label("More tools", systemImage: "rectangle.on.rectangle") }
    }
}

struct ExtrasSettingsView: View {
    @ObservedObject var store: SettingsStore
    private var ex: Binding<ExtrasSettings> { $store.settings.extras }

    var body: some View {
        Form {
            Section("Whiteboard") {
                ColorPicker("Board color", selection: colorBinding(ex.whiteboardColor), supportsOpacity: false)
                Text("The look, fill, arrow style and grid are on the board's own toolbar row.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Spotlight") {
                Picker("Shape", selection: ex.spotlightShape) {
                    ForEach(SpotlightShape.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                SliderRow(title: "Size", value: ex.spotlightSize, range: 60...900, step: 10)
                SliderRow(title: "Darken the rest", value: ex.spotlightDim, range: 0.2...0.9, step: 0.05,
                          format: { "\(Int(($0 * 100).rounded()))%" })
                Text("How dark everything outside the spotlight gets.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Magnifier") {
                Text("A round glass follows your pointer. Turn it on with ⌥⇧M. While it's on, ⌃[ and ⌃] change its size and ⌃− and ⌃= how much it magnifies. ⌘-scroll magnifies too while you're drawing.")
                    .font(.callout).foregroundStyle(.secondary)
                SliderRow(title: "Magnification", value: ex.magnifierLevel, range: 1.5...8, step: 0.5, format: ZoomMath.text)
                SliderRow(title: "Size", value: ex.zoomSize, range: 120...800, step: 10)
                Picker("Shape", selection: ex.zoomShape) {
                    ForEach(ZoomShape.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Dim outside the magnifier", isOn: ex.zoomDim)
            }
            Section("Zoom") {
                Text("The whole screen zooms. Turn it on with ⌥⇧Z. Scroll or drag to move around, ⌘-scroll or pinch to zoom, Esc to leave. You can keep drawing while zoomed.")
                    .font(.callout).foregroundStyle(.secondary)
                SliderRow(title: "Level", value: ex.zoomLevel, range: 1.5...8, step: 0.5, format: ZoomMath.text)
            }
            Section {
                LabeledContent("Save screenshots to") {
                    HStack {
                        Text(folderName).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Button("Choose…") { (AppController.shared.extras as? ExtrasController)?.screenshots.chooseFolder() }
                    }
                }
            } header: {
                Text("Screenshots")
            } footer: {
                Text("Zoom and screenshots need Screen Recording. Screen Draw asks the first time you use one. Nothing is sent anywhere.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var folderName: String {
        guard let p = store.settings.extras.screenshotFolder else { return "Ask the first time" }
        return (p as NSString).abbreviatingWithTildeInPath
    }
}
