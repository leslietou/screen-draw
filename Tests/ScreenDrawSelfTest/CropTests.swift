import AppKit
import Carbon.HIToolbox
import SwiftUI
@testable import ScreenDrawKit

/// Four colored quarters: red top left, green top right, blue bottom left, white bottom right.
private func quarters(_ w: Int, _ h: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let hw = CGFloat(w) / 2, hh = CGFloat(h) / 2
    for (x, y, c) in [(0, hh, [1, 0, 0]), (hw, hh, [0, 1, 0]), (0, 0, [0, 0, 1]), (hw, 0, [1, 1, 1])] as [(CGFloat, CGFloat, [CGFloat])] {
        ctx.setFillColor(CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: 1))
        ctx.fill(CGRect(x: x, y: y, width: hw, height: hh))
    }
    return ctx.makeImage()!
}

private func color(_ img: CGImage, _ x: Int, _ y: Int) -> [Int] {
    let c = NSBitmapImageRep(cgImage: img).colorAt(x: x, y: y)!
    return [c.redComponent, c.greenComponent, c.blueComponent].map { Int($0.rounded()) }
}

/// Says it's visible but has no window number, as the menu bar icon's window sometimes does.
private final class NumberlessWindow: NSWindow {
    override var isVisible: Bool { true }
    override var windowNumber: Int { -1 }
}

@MainActor
func cropSuite() {
    let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)

    run("a screenshot survives a window with no number") {
        let w = NumberlessWindow(contentRect: CGRect(x: -3000, y: -3000, width: 10, height: 10), styleMask: [.borderless], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false
        check(NSApp.windows.contains(w), "the app lists it")
        let normal = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 10, height: 10), styleMask: [.borderless], backing: .buffered, defer: false)
        normal.isReleasedWhenClosed = false
        normal.orderFrontRegardless()
        check(ScreenCapturer.ownWindowsToSkip().contains(CGWindowID(normal.windowNumber)), "other windows are still skipped")
        normal.close()
        w.close()
    }

    run("crop geometry") {
        check(CropMath.rect(CGPoint(x: 300, y: 200), CGPoint(x: -50, y: 700), in: bounds) == CGRect(x: 0, y: 200, width: 300, height: 400), "stays on screen")
        let r = CGRect(x: 100, y: 100, width: 200, height: 100)
        check(CropMath.edges(at: CGPoint(x: 102, y: 198), of: r) == [.left, .top])
        check(CropMath.edges(at: CGPoint(x: 200, y: 150), of: r).isEmpty)
        check(CropMath.edges(at: CGPoint(x: 330, y: 150), of: r).isEmpty)
        check(CropMath.resize(r, .left, by: CGVector(dx: 900, dy: 0), in: bounds).width == CropMath.minSide, "never flips")
        check(CropMath.move(r, by: CGVector(dx: 900, dy: -900), in: bounds) == CGRect(x: 600, y: 0, width: 200, height: 100))
        check(CropMath.pixels(CGRect(x: 0, y: 500, width: 100, height: 100), view: bounds.size, image: CGSize(width: 1600, height: 1200))
              == CGRect(x: 0, y: 0, width: 200, height: 200), "top left of the screen is the top left of the picture")
        let bar = CGSize(width: 180, height: 42)
        for s in [bounds, r, CGRect(x: 0, y: 0, width: 20, height: 20), CGRect(x: 780, y: 580, width: 20, height: 20), CGRect(x: 0, y: 0, width: 800, height: 580)] {
            check(bounds.contains(CGRect(origin: CropMath.barOrigin(bar, for: s, in: bounds), size: bar)), "bar on screen for \(s)")
        }
    }

    run("drag a crop, adjust it, press Return") {
        let img = quarters(1600, 1200)
        let win = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 800, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        let v = CropView(frame: bounds, image: img)
        win.contentView = v
        var results: [CGRect?] = []
        v.onFinish = { results.append($0) }
        func mouse(_ t: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(with: t, location: CGPoint(x: x, y: y), modifierFlags: [], timestamp: 0, windowNumber: win.windowNumber,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func drag(_ pts: (CGFloat, CGFloat)...) {
            v.mouseDown(with: mouse(.leftMouseDown, pts[0].0, pts[0].1))
            for p in pts.dropFirst() { v.mouseDragged(with: mouse(.leftMouseDragged, p.0, p.1)) }
            v.mouseUp(with: mouse(.leftMouseUp, pts.last!.0, pts.last!.1))
        }
        func key(_ code: Int) {
            v.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: win.windowNumber,
                                             context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(code))!)
        }
        drag((500, 400), (503, 402))
        check(v.selection == nil, "a click selects nothing")
        // Top right, which is green.
        drag((450, 350), (700, 550))
        check(v.selection == CGRect(x: 450, y: 350, width: 250, height: 200))
        // Past the screen edge and back: the edge comes back with the pointer.
        drag((700, 450), (900, 450), (750, 450))
        check(v.selection == CGRect(x: 450, y: 350, width: 300, height: 200), "resize \(String(describing: v.selection))")
        drag((600, 450), (590, 440))
        check(v.selection == CGRect(x: 440, y: 340, width: 300, height: 200), "move")
        key(kVK_Return)
        check(results.count == 1 && results.first! == CGRect(x: 880, y: 120, width: 600, height: 400), "\(results)")
        if let r = results.first!, let c = img.cropping(to: r) {
            check(c.width == 600 && c.height == 400)
            check(color(c, 300, 200) == [0, 1, 0], "the green quarter, got \(color(c, 300, 200))")
        }
        key(kVK_Escape)
        check(results.count == 2 && results[1] == nil, "Esc keeps the full screenshot")
        if let rep = v.bitmapImageRepForCachingDisplay(in: bounds) {
            v.cacheDisplay(in: bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/tmp/sd-crop.png"))
        }
    }

    run("copy screenshot has a shortcut") {
        check(ShortcutSettings().globalCombo(.screenshotCopy) == .optShift(kVK_ANSI_C))
        check(ShortcutConflicts.check(ShortcutSettings()).isEmpty, "clashes with nothing")
    }

    run("settings keeps the drawings and holds the fade") {
        let app = AppController.shared
        let store = SettingsStore.shared
        store.settings.drawing.fadeEnabled = true
        store.settings.drawing.fadeSeconds = 0.3
        let doc = app.overlay.document(for: CGMainDisplayID(), board: false)
        let style = MarkStyle(paint: .solid(RGBA(1, 0, 0)), width: 4)
        doc.replaceAll([])
        doc.add([Mark(tool: .line, points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 5, y: 5)], style: style)])
        app.state.annotating = true
        app.restartFadeClock()
        app.pauseForSettings()
        check(app.state.annotating && app.state.settingsPause && !app.state.catchingMouse)
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        check(doc.marks.count == 1, "still there while Settings is open")
        app.resumeFromSettings()
        check(app.state.annotating && !app.state.settingsPause && app.state.catchingMouse, "drawing again")
        check(doc.marks.count == 1, "still there after")
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        check(doc.marks.isEmpty, "then fades as usual")
        // Stopping from the toolbar while Settings is open clears the pause too.
        app.pauseForSettings()
        app.stopAnnotation()
        check(!app.state.settingsPause && !app.fade.paused && !app.overlay.lowered)
        store.settings.drawing.fadeEnabled = false
    }

    run("copy and crop snapshots") {
        let pic = quarters(1512, 982)
        snapshot(HStack(spacing: 20) {
            ScreenshotPreviewCard(image: pic, crop: {})
            ScreenshotPreviewCard(image: quarters(600, 1200), crop: {})
        }.padding(20), size: CGSize(width: 520, height: 260), to: "/tmp/sd-preview.png")
        snapshot(VStack(spacing: 12) {
            CropBar(hasSelection: false, copy: {}, cancel: {})
            CropBar(hasSelection: true, copy: {}, cancel: {})
        }.padding(20), size: CGSize(width: 420, height: 150), to: "/tmp/sd-cropbar.png")
        AppState.shared.annotating = true
        AppState.shared.settingsPause = true
        snapshot(ToolbarView(model: ToolbarModel(), store: SettingsStore.shared, state: AppState.shared).background(Color(white: 0.15)),
                 size: CGSize(width: 1300, height: 50), dark: true, to: "/tmp/sd-toolbar-paused.png")
        AppState.shared.annotating = false
        AppState.shared.settingsPause = false
    }
}
