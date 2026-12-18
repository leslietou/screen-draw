import AppKit
import Carbon.HIToolbox

/// One menu definition for the menu bar icon and the Dock menu. Labels flip when a feature is on.
@MainActor
enum MenuBuilder {
    static func build(includeQuit: Bool) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let state = AppState.shared
        let s = SettingsStore.shared.settings
        let extras = state.extrasAvailable

        func item(_ a: Action, on: Bool = false, enabled: Bool = true) -> NSMenuItem {
            let title = on ? (a.offTitle ?? a.title) : a.title
            let i = NSMenuItem(title: title, action: #selector(MenuTarget.run(_:)), keyEquivalent: "")
            i.target = MenuTarget.shared
            i.representedObject = a.rawValue
            i.isEnabled = enabled
            if let c = s.shortcuts.globalCombo(a) { apply(c, to: i) }
            return i
        }

        menu.addItem(item(.toggle, on: state.annotating && !state.whiteboardOn))
        menu.addItem(item(.whiteboard, on: state.whiteboardOn, enabled: extras))
        menu.addItem(item(.halo, on: s.halo.enabled))
        menu.addItem(item(.spotlight, on: state.spotlightOn, enabled: extras))
        menu.addItem(item(.magnifier, on: state.magnifierOn, enabled: extras))
        menu.addItem(item(.zoom, on: state.zoomOn && !state.magnifierOn, enabled: extras && !state.whiteboardOn))
        menu.addItem(.separator())
        menu.addItem(item(.clear, enabled: !(AppController.shared.overlay.activeDocument?.isEmpty ?? true)
                          || AppController.shared.overlay.docs.values.contains { !$0.isEmpty }))
        let tb = item(.toolbar)
        tb.title = s.toolbar.visible ? "Hide toolbar" : "Show toolbar"
        menu.addItem(tb)
        menu.addItem(.separator())
        let settings = item(.settings)
        settings.title = "Settings…"
        if !includeQuit {
            settings.keyEquivalent = ""
        } else {
            settings.keyEquivalent = ","
            settings.keyEquivalentModifierMask = [.command]
        }
        menu.addItem(settings)
        if includeQuit {
            menu.addItem(.separator())
            let quit = NSMenuItem(title: "Quit Screen Draw", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            menu.addItem(quit)
        }
        return menu
    }

    /// Shows the global shortcut next to the item. These are display only; Carbon handles the keys.
    static func apply(_ c: KeyCombo, to i: NSMenuItem) {
        guard let ch = keyEquivalent(Int(c.keyCode)) else { return }
        i.keyEquivalent = ch
        var m: NSEvent.ModifierFlags = []
        if c.command { m.insert(.command) }
        if c.option { m.insert(.option) }
        if c.shift { m.insert(.shift) }
        if c.control { m.insert(.control) }
        i.keyEquivalentModifierMask = m
    }

    static func keyEquivalent(_ code: Int) -> String? {
        let name = KeyCombo.keyName(code)
        guard name.count == 1 else { return nil }
        return name.lowercased()
    }
}

@MainActor
final class MenuTarget: NSObject {
    static let shared = MenuTarget()
    @objc func run(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let a = Action(rawValue: raw) else { return }
        // Let the menu close before windows change.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if a == .toggle { AppController.shared.toggleAnnotationFromMenu() } else { AppController.shared.perform(a) }
            }
        }
    }
}
