import AppKit

/// The menu bar icon. Rebuilds its menu each time it opens so labels are current.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private var item: NSStatusItem?

    func update(visible: Bool) {
        if visible, item == nil {
            let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let img = NSImage(systemSymbolName: "pencil.tip.crop.circle", accessibilityDescription: "Screen Draw")
            img?.isTemplate = true
            i.button?.image = img
            let menu = NSMenu()
            menu.delegate = self
            i.menu = menu
            item = i
        } else if !visible, let i = item {
            NSStatusBar.system.removeStatusItem(i)
            item = nil
        }
        updateIcon()
    }

    func updateIcon() {
        let on = AppState.shared.annotating
        let name = on ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle"
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "Screen Draw")
        img?.isTemplate = true
        item?.button?.image = img
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let fresh = MenuBuilder.build(includeQuit: true)
        menu.removeAllItems()
        for i in fresh.items {
            fresh.removeItem(i)
            menu.addItem(i)
        }
    }
}
