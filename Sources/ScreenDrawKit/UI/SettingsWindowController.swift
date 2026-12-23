import AppKit
import Combine
import SwiftUI

/// Opens Settings and brings the app forward. Drawings stay on screen under it, and drawing waits until it closes.
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    public static let shared = SettingsWindowController()
    private var window: NSWindow?
    private var pauseSub: AnyCancellable?

    public func show() {
        // Whole-screen zoom would cover the window.
        if AppState.shared.zoomOn && !AppState.shared.magnifierOn { AppController.shared.perform(.zoom) }
        let w = window ?? make()
        AppController.shared.pauseForSettings()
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
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        pauseSub = AppState.shared.$settingsPause.sink { [weak w] on in w?.level = on ? .floating : .normal }
        window = w
        return w
    }

    public func windowDidMiniaturize(_ notification: Notification) { AppController.shared.resumeFromSettings() }
    public func windowDidDeminiaturize(_ notification: Notification) { AppController.shared.pauseForSettings() }

    public func windowWillClose(_ notification: Notification) {
        // Once the window is gone, so the canvas gets the keyboard back.
        DispatchQueue.main.async { MainActor.assumeIsolated { AppController.shared.resumeFromSettings() } }
        HotKeyCenter.shared.suspend(false)
        SettingsStore.shared.saveNow()
    }
}
