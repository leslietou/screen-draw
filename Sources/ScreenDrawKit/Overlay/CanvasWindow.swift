import AppKit

/// Transparent, borderless panel above everything, including full-screen apps.
/// Non-activating: it takes the keyboard without pulling the previous app out of front.
public final class CanvasWindow: NSPanel {
    public let displayID: CGDirectDisplayID
    public let canvas: CanvasView

    public init(screen: NSScreen, displayID: CGDirectDisplayID, document: Document) {
        self.displayID = displayID
        canvas = CanvasView(frame: CGRect(origin: .zero, size: screen.frame.size), document: document)
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = WindowLevels.canvas
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        becomesKeyOnlyIfNeeded = false
        acceptsMouseMovedEvents = true
        contentView = canvas
        canvas.renderer.scale = screen.backingScaleFactor
        setFrame(screen.frame, display: false)
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    /// Catch the mouse (draw mode) or let everything through (pass-through).
    public func setCatching(_ catching: Bool) {
        ignoresMouseEvents = !catching
        guard catching else { return }
        // Only take the keyboard when you're on this display. If you're typing in an app on
        // another screen, pressing Fn or Caps Lock must not pull your keys over here.
        // A click on the canvas takes it back (see CanvasView.mouseDown).
        if NSMouseInRect(NSEvent.mouseLocation, frame, false) {
            makeKeyAndOrderFront(nil)
            makeFirstResponder(canvas)
        } else {
            orderFrontRegardless()
        }
        canvas.window?.invalidateCursorRects(for: canvas)
    }

    public func fit(to screen: NSScreen) {
        canvas.renderer.scale = screen.backingScaleFactor
        setFrame(screen.frame, display: true)
    }
}

public enum WindowLevels {
    public static let canvas = NSWindow.Level.screenSaver
    /// While Settings is open: drawings, then the toolbar, then Settings (.floating, like the color picker it opens).
    static let canvasUnderSettings = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 2)
    static let toolbarUnderSettings = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
    public static let effects = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
    public static let toolbar = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2)
    public static let zoom = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 3)
    /// The screenshot preview and the crop screen cover everything else.
    static let screenshot = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 5)
}
