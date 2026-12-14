import AppKit
import CoreGraphics

/// Asks for Screen Recording only when zoom or a screenshot first needs it.
@MainActor
enum ScreenCapturePermission {
    static let sentence = "To magnify or capture your screen, macOS needs you to allow screen recording. Nothing is sent anywhere."

    static var granted: Bool { CGPreflightScreenCaptureAccess() }

    /// Runs `then` when access is on. Otherwise explains once, asks macOS, and returns without running.
    static func ensure(_ then: @escaping () -> Void) {
        if granted { then(); return }
        let store = SettingsStore.shared
        if store.settings.extras.captureAsked {
            AppController.shared.toast("Allow Screen Draw in System Settings > Privacy & Security > Screen Recording")
            return
        }
        store.settings.extras.captureAsked = true
        let alert = NSAlert()
        alert.messageText = "Allow screen recording"
        alert.informativeText = sentence
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.level = NSWindow.Level(rawValue: WindowLevels.zoom.rawValue + 1)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if CGRequestScreenCaptureAccess() {
            then()
        } else {
            AppController.shared.toast("Turn on Screen Draw in Screen Recording settings, then try again")
        }
    }
}
