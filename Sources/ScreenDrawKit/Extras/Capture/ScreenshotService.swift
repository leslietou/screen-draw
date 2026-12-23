import AppKit
import UniformTypeIdentifiers

/// S key and the screenshot shortcuts. Saves to a remembered folder or copies to the clipboard.
@MainActor
final class ScreenshotService {
    private var store: SettingsStore { SettingsStore.shared }
    private var busy = false
    private let preview = ScreenshotPreview()
    private let cropper = CropController()

    func take(copy: Bool) {
        ScreenCapturePermission.ensure { [weak self] in self?.capture(copy: copy) }
    }

    /// Closes the crop screen if it's open.
    func cancelCrop() -> Bool {
        guard cropper.isOpen else { return false }
        cropper.close()
        return true
    }

    private func capture(copy: Bool) {
        guard !busy, !cropper.isOpen else { return }
        let app = AppController.shared
        let screen = app.state.activeDisplay.flatMap(OverlayManager.screen) ?? OverlayManager.screenUnderPointer() ?? NSScreen.main
        guard let screen else { return }
        if !copy, folder() == nil { return }
        busy = true
        let id = OverlayManager.displayID(screen)
        let scale = screen.backingScaleFactor
        var skip = ScreenCapturer.ownWindowsToSkip()
        // The zoom window hides itself from captures. Let this one see it.
        let zoomed = (app.extras as? ExtrasController)?.zoom.windowForScreenshot
        let sharing = zoomed?.sharingType
        if let zoomed {
            zoomed.sharingType = .readOnly
            if let id = zoomed.captureID { skip.remove(id) }
        }
        Task { @MainActor in
            defer { self.busy = false; if let sharing { zoomed?.sharingType = sharing } }
            do {
                let img = try await ScreenCapturer.image(displayID: id, scale: scale, skipping: skip)
                if copy { self.copied(img, scale: scale, on: screen) } else { self.save(img) }
            } catch {
                app.toast("Couldn't take the screenshot")
            }
        }
    }

    /// The whole screen is on the clipboard at once. The preview offers a crop for a few seconds.
    private func copied(_ img: CGImage, scale: CGFloat, on screen: NSScreen) {
        copyToClipboard(img, scale: scale)
        preview.show(img, on: screen) { [weak self] in
            self?.cropper.open(img, on: screen) { cropped in
                self?.copyToClipboard(cropped, scale: scale)
                AppController.shared.toast("Cropped screenshot copied")
            }
        }
    }

    private func copyToClipboard(_ img: CGImage, scale: CGFloat) {
        let ns = NSImage(cgImage: img, size: CGSize(width: CGFloat(img.width) / scale, height: CGFloat(img.height) / scale))
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([ns])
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
