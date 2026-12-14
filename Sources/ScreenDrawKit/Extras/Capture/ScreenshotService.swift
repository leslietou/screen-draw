import AppKit
import UniformTypeIdentifiers

/// S key and the screenshot shortcuts. Saves to a remembered folder or copies to the clipboard.
@MainActor
final class ScreenshotService {
    private var store: SettingsStore { SettingsStore.shared }
    private var busy = false

    func take(copy: Bool) {
        ScreenCapturePermission.ensure { [weak self] in self?.capture(copy: copy) }
    }

    private func capture(copy: Bool) {
        guard !busy else { return }
        let app = AppController.shared
        let screen = app.state.activeDisplay.flatMap(OverlayManager.screen) ?? OverlayManager.screenUnderPointer() ?? NSScreen.main
        guard let screen else { return }
        if !copy, folder() == nil { return }
        busy = true
        let id = OverlayManager.displayID(screen)
        let scale = screen.backingScaleFactor
        let skip = ScreenCapturer.ownWindowsToSkip()
        Task { @MainActor in
            defer { self.busy = false }
            do {
                let img = try await ScreenCapturer.image(displayID: id, scale: scale, skipping: skip)
                if copy { self.copyToClipboard(img, scale: scale) } else { self.save(img) }
            } catch {
                app.toast("Couldn't take the screenshot")
            }
        }
    }

    private func copyToClipboard(_ img: CGImage, scale: CGFloat) {
        let ns = NSImage(cgImage: img, size: CGSize(width: CGFloat(img.width) / scale, height: CGFloat(img.height) / scale))
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([ns])
        AppController.shared.toast("Screenshot copied")
    }

    private func save(_ img: CGImage) {
        guard let dir = folder() else { return }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = dir.appendingPathComponent("Screen Draw \(f.string(from: Date())).png")
        guard let data = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else { return }
        do {
            try data.write(to: url)
            AppController.shared.toast("Screenshot saved to \(dir.lastPathComponent)")
        } catch {
            store.settings.extras.screenshotFolder = nil
            AppController.shared.toast("Couldn't save to \(dir.lastPathComponent). Choose another folder")
        }
    }

    /// The remembered folder, or asks once and remembers the answer.
    func folder() -> URL? {
        if let p = store.settings.extras.screenshotFolder {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue {
                return URL(fileURLWithPath: p)
            }
        }
        return chooseFolder()
    }

    @discardableResult
    func chooseFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use This Folder"
        panel.message = "Choose where Screen Draw saves screenshots"
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        NSApp.activate(ignoringOtherApps: true)
        panel.level = NSWindow.Level(rawValue: WindowLevels.zoom.rawValue + 1)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        store.settings.extras.screenshotFolder = url.path
        return url
    }
}
