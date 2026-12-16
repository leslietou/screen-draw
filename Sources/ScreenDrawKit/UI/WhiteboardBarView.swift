import SwiftUI

/// The second toolbar row, shown only on the whiteboard.
struct WhiteboardBarView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var state = AppState.shared
    private var ex: ExtrasSettings { store.settings.extras }
    private var d: DrawingSettings { store.settings.drawing }
    private var editor: WhiteboardEditor? { (AppController.shared.extras as? ExtrasController)?.board }
    private var board: CanvasView? { AppController.shared.overlay.activeCanvas }
    private func key(_ a: Action) -> String {
        store.settings.shortcuts.drawCombo(a).map { " (\($0.display))" } ?? ""
    }

    var body: some View {
        HStack(spacing: 2) {
            ToolButton(symbol: Tool.diamond.symbol, label: "Diamond" + key(.diamond), selected: d.tool == .diamond,
                       hint: store.settings.toolbar.showKeyHints ? store.settings.shortcuts.drawCombo(.diamond).map(\.display).flatMap { $0.count <= 2 ? $0 : nil } : nil) {
                AppController.shared.perform(.diamond)
            }
            ToolButton(symbol: ex.elbowArrows ? "arrow.turn.down.right" : "arrow.right",
                       label: ex.elbowArrows ? "Elbow arrows. Switch to straight" : "Straight arrows. Switch to elbow",
                       selected: false) {
                store.settings.extras.elbowArrows.toggle()
                editor?.applyToSelection(route: store.settings.extras.elbowArrows ? .elbow : .straight)
            }
            Menu {
                ForEach(FillStyle.allCases, id: \.self) { f in
                    Button { store.settings.extras.boardFill = f; editor?.applyToSelection(fill: f) } label: {
                        if f == ex.boardFill { Label(f.title, systemImage: "checkmark") } else { Text(f.title) }
                    }
                }
            } label: { BarIcon(symbol: "square.dashed.inset.filled") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .tip("Shape fill: \(ex.boardFill.title)")
            ToolButton(symbol: ex.sketch ? "hand.draw" : "square",
                       label: ex.sketch ? "Hand-drawn look. Switch to clean" : "Clean look. Switch to hand-drawn",
                       selected: false) { store.settings.extras.sketch.toggle() }
            ToolButton(symbol: "grid", label: ex.grid ? "Snap to grid on (⌘')" : "Snap to grid off (⌘')", selected: ex.grid) {
                editor?.toggleGrid()
            }
            Spacer().frame(width: 14)
            Menu {
                ForEach(Arrange.Alignment.allCases, id: \.self) { a in
                    Button(a.title) { editor?.align(a) }
                }
                Divider()
                Button("Distribute horizontally") { editor?.distribute(horizontal: true) }
                Button("Distribute vertically") { editor?.distribute(horizontal: false) }
            } label: { BarIcon(symbol: "align.horizontal.left") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .tip("Align and distribute")
            ToolButton(symbol: "square.on.square", label: "Group (⌘G)", selected: false) { editor?.group() }
            ToolButton(symbol: "square.on.square.dashed", label: "Ungroup (⇧⌘G)", selected: false) { editor?.ungroup() }
            Spacer().frame(width: 14)
            ToolButton(symbol: "minus.magnifyingglass", label: "Zoom out (⌘−)", selected: false) { board?.boardZoom(to: nil, step: false) }
            Button { board?.boardZoom(to: 1) } label: {
                Text("\(Int((state.boardZoom * 100).rounded()))%")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.9))
                    .frame(minWidth: 40, minHeight: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .tip("Back to 100% (⌘0). Pinch or ⌘ + scroll to zoom, scroll to move around")
            ToolButton(symbol: "plus.magnifyingglass", label: "Zoom in (⌘+)", selected: false) { board?.boardZoom(to: nil, step: true) }
            Spacer().frame(width: 14)
            Menu {
                Button("Export as PNG…") { BoardExporter.export(svg: false) }
                Button("Export as SVG…") { BoardExporter.export(svg: true) }
            } label: { BarIcon(symbol: "square.and.arrow.up") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .tip("Export board")
        }
    }
}

private struct BarIcon: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.9))
            .frame(width: 30, height: 30)
    }
}
