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
                Toggle("Hand-drawn look", isOn: ex.sketch)
                Picker("New shape fill", selection: ex.boardFill) {
                    ForEach(FillStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Elbow arrows", isOn: ex.elbowArrows)
                Toggle("Snap to grid", isOn: ex.grid)
            }
            Section("Spotlight") {
                Picker("Shape", selection: ex.spotlightShape) {
                    ForEach(SpotlightShape.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                SliderRow(title: "Size", value: ex.spotlightSize, range: 60...900, step: 10)
                SliderRow(title: "Dim", value: ex.spotlightDim, range: 0.2...0.9, step: 0.05,
                          format: { "\(Int(($0 * 100).rounded()))%" })
            }
            Section("Zoom") {
                Picker("Mode", selection: ex.zoomMode) {
                    ForEach(ZoomMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                SliderRow(title: "Level", value: ex.zoomLevel, range: 1.5...8, step: 0.5, format: ZoomMath.text)
                SliderRow(title: "Magnifier size", value: ex.zoomSize, range: 160...640, step: 10)
                Picker("Magnifier shape", selection: ex.zoomShape) {
                    ForEach(ZoomShape.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Magnifier border", isOn: ex.zoomBorder)
                Toggle("Dim outside the magnifier", isOn: ex.zoomDim)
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
