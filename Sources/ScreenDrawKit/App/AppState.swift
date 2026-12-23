import AppKit
import Combine

/// What is on right now. The single source of truth for windows and menus.
@MainActor
public final class AppState: ObservableObject {
    public static let shared = AppState()

    @Published public var annotating = false
    /// True when the canvas catches the mouse (draw mode). False in pass-through.
    @Published public var catchingMouse = false
    /// The whiteboard's zoom, for the label on its bar.
    @Published public var boardZoom: CGFloat = 1
    @Published public var whiteboardOn = false {
        didSet { HitTest.shapesHitInside = whiteboardOn }
    }
    @Published public var spotlightOn = false
    /// Zoom or the magnifier is on.
    @Published public var zoomOn = false
    /// The magnifier (not whole-screen zoom) is the one on.
    @Published public var magnifierOn = false
    /// The Screen Recording setup is on screen. Clicks pass through the drawing layer so you
    /// can use the dialog and System Settings without holding Fn.
    @Published public var permissionSetup = false
    /// Settings was opened while drawing. Drawings stay up, but drawing and fading wait until it closes.
    @Published public var settingsPause = false
    @Published public var textEditing = false
    /// The display currently being drawn on.
    @Published public var activeDisplay: CGDirectDisplayID?

    /// Part 2 features are wired in. Menus enable them when true.
    public var extrasAvailable = false

    private init() {}
}
