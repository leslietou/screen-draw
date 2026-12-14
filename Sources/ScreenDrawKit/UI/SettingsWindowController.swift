import AppKit
import SwiftUI

/// Opens Settings and brings the app forward. Annotation turns off first.
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    public static let shared = SettingsWindowController()
    private var window: NSWindow?

    public func show() {
        if AppState.shared.annotating { AppController.shared.stopAnnotation() }
        let w = window ?? make()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    private func make() -> NSWindow {
        let host = NSHostingController(rootView: SettingsView(store: SettingsStore.shared))
        let w = NSWindow(contentViewController: host)
        w.title = "Screen Draw Settings"
        w.styleMask = [.titled, .closable, .miniaturizable]
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.setContentSize(NSSize(width: 620, height: 560))
        w.center()
        w.setFrameAutosaveName("SettingsWindow")
        window = w
        return w
    }

    public func windowWillClose(_ notification: Notification) {
        HotKeyCenter.shared.suspend(false)
        SettingsStore.shared.saveNow()
    }
}
