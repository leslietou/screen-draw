import AppKit
import Combine

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let status = StatusItemController()
    private var cancellables: Set<AnyCancellable> = []

    public override init() { super.init() }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            let store = SettingsStore.shared
            applyPresence(store.settings.general.presence)
            buildMainMenu()
            AppController.shared.launch()
            ExtrasBootstrap.install()
            store.$settings.map(\.general.presence).removeDuplicates().dropFirst()
                .sink { [weak self] p in MainActor.assumeIsolated { self?.applyPresence(p) } }
                .store(in: &cancellables)
            AppState.shared.$annotating.removeDuplicates()
                .sink { [weak self] _ in
                    DispatchQueue.main.async { MainActor.assumeIsolated { self?.status.updateIcon() } }
                }
                .store(in: &cancellables)
            store.$settings.removeDuplicates()
                .sink { _ in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            AppController.shared.effects.refresh()
                            AppController.shared.toolbar.documentChanged()
                        }
                    }
                }
                .store(in: &cancellables)
            if CommandLine.arguments.contains("--settings") { SettingsWindowController.shared.show() }
        }
    }

    private func applyPresence(_ p: AppPresence) {
        status.update(visible: p != .dock)
        let policy: NSApplication.ActivationPolicy = p == .menuBar ? .accessory : .regular
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
    }

    /// A minimal main menu so Cmd+W, Cmd+Q and editing keys work in Settings.
    private func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(NSMenuItem(title: "About Screen Draw", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Hide Screen Draw", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(NSMenuItem(title: "Quit Screen Draw", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        window.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowItem.submenu = window
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }

    @objc private func openSettings() {
        MainActor.assumeIsolated { SettingsWindowController.shared.show() }
    }

    public func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        MenuBuilder.build(includeQuit: false)
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated {
            if !flag { SettingsWindowController.shared.show() }
        }
        return true
    }

    public func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls {
                if let r = URLRouter.parse(url) {
                    AppController.shared.perform(r.action, value: r.value)
                } else {
                    AppController.shared.toast("Unknown action: \(url.host ?? url.absoluteString)")
                }
            }
        }
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    public func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            SettingsStore.shared.saveNow()
            let c = AppController.shared
            if c.settings.general.keepDrawings { c.drawingStore.save(c.overlay.snapshot(), debounce: 0) }
        }
    }
}
