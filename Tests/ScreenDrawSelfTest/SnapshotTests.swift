import AppKit
import SwiftUI
@testable import ScreenDrawKit

/// Renders SwiftUI screens to PNG files for a visual check, without showing a window.
@MainActor
func snapshot<V: View>(_ view: V, size: CGSize, dark: Bool = false, to path: String) {
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(origin: .zero, size: size)
    host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let win = NSWindow(contentRect: CGRect(x: -5000, y: -5000, width: size.width, height: size.height),
                       styleMask: [.borderless], backing: .buffered, defer: false)
    win.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}

@MainActor
func snapshotSuite() {
    let store = SettingsStore.shared
    run("snapshots") {
        snapshot(GeneralSettingsView(store: store), size: CGSize(width: 620, height: 520), to: "/tmp/sd-general.png")
        snapshot(DrawingSettingsView(store: store), size: CGSize(width: 620, height: 700), to: "/tmp/sd-drawing.png")
        snapshot(HaloSettingsView(store: store), size: CGSize(width: 620, height: 760), to: "/tmp/sd-halo.png")
        snapshot(ShortcutsSettingsView(store: store), size: CGSize(width: 620, height: 900), to: "/tmp/sd-shortcuts.png")
        snapshot(ExtrasSettingsView(store: store), size: CGSize(width: 620, height: 900), to: "/tmp/sd-extras.png")
        snapshot(ToolbarView(model: ToolbarModel(), store: store, state: AppState.shared).background(Color(white: 0.15)),
                 size: CGSize(width: 1250, height: 50), dark: true, to: "/tmp/sd-toolbar.png")
        snapshot(WhiteboardBarView(store: store).padding(6).background(Color(white: 0.15)),
                 size: CGSize(width: 620, height: 46), dark: true, to: "/tmp/sd-boardbar.png")
        snapshot(PermissionCardView(granted: false).padding(20), size: CGSize(width: 400, height: 160), to: "/tmp/sd-permission.png")
        snapshot(VStack(alignment: .leading, spacing: 8) {
            TooltipLabel(text: "Pen (P)")
            TooltipLabel(text: "Clear (⌘⌫ or X)")
            TooltipLabel(text: "Zoom (⌥⇧Z)")
            TooltipLabel(text: "Shape fill: Solid")
        }.padding(10), size: CGSize(width: 260, height: 160), dark: true, to: "/tmp/sd-tooltips.png")
        check(FileManager.default.fileExists(atPath: "/tmp/sd-general.png"))
    }
}
