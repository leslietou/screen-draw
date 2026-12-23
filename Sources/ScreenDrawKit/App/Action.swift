import Carbon.HIToolbox
import Foundation

public enum ShortcutSection: String, Codable { case global, drawing }

/// Every user action. Hotkeys, URLs, menus, the Dock menu, the toolbar and drawing keys all go through this.
public enum Action: String, CaseIterable, Codable {
    // Modes
    case toggle, start, stop, interactive
    case halo, haloBigger = "halo-bigger", haloSmaller = "halo-smaller"
    case toolbar
    case whiteboard, spotlight, magnifier, zoom
    // Drawing
    case select, pen, line, arrow, rectangle, ellipse, diamond, text, highlighter, eraser
    case color1, color2, color3, color4, color5, gradient
    case wider, thinner, width
    case undo, redo, clear, fade
    // Extras
    case spotlightBigger = "spotlight-bigger", spotlightSmaller = "spotlight-smaller"
    case zoomIn = "zoom-in", zoomOut = "zoom-out", zoomMode = "zoom-mode"
    case screenshot, screenshotCopy = "screenshot-copy"
    case settings

    public var urlName: String { rawValue }

    public var title: String {
        switch self {
        case .toggle: return "Annotate screen"
        case .start: return "Start annotating"
        case .stop: return "Stop annotating"
        case .interactive: return "Click-through mode"
        case .halo: return "Cursor highlight"
        case .haloBigger: return "Cursor highlight bigger"
        case .haloSmaller: return "Cursor highlight smaller"
        case .toolbar: return "Toggle toolbar"
        case .whiteboard: return "Whiteboard"
        case .spotlight: return "Spotlight"
        case .magnifier: return "Magnifier"
        case .zoom: return "Zoom"
        case .select: return "Select"
        case .pen: return "Pen"
        case .line: return "Line"
        case .arrow: return "Arrow"
        case .rectangle: return "Rectangle"
        case .ellipse: return "Ellipse"
        case .diamond: return "Diamond"
        case .text: return "Text"
        case .highlighter: return "Highlighter"
        case .eraser: return "Eraser"
        case .color1: return "Color 1"
        case .color2: return "Color 2"
        case .color3: return "Color 3"
        case .color4: return "Color 4"
        case .color5: return "Color 5"
        case .gradient: return "Random gradient"
        case .wider: return "Wider line"
        case .thinner: return "Thinner line"
        case .width: return "Set line width"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .clear: return "Clear"
        case .fade: return "Toggle fade"
        case .spotlightBigger: return "Spotlight bigger"
        case .spotlightSmaller: return "Spotlight smaller"
        case .zoomIn: return "Magnify more"
        case .zoomOut: return "Magnify less"
        case .zoomMode: return "Switch magnifier and zoom"
        case .screenshot: return "Save screenshot"
        case .screenshotCopy: return "Copy screenshot"
        case .settings: return "Settings"
        }
    }

    /// Menu label when the thing is already on.
    public var offTitle: String? {
        switch self {
        case .toggle: return "Turn off annotation"
        case .halo: return "Turn off cursor highlight"
        case .whiteboard: return "Turn off whiteboard"
        case .spotlight: return "Turn off spotlight"
        case .magnifier: return "Turn off magnifier"
        case .zoom: return "Turn off zoom"
        default: return nil
        }
    }

    public var tool: Tool? {
        switch self {
        case .select: return .select
        case .pen: return .pen
        case .line: return .line
        case .arrow: return .arrow
        case .rectangle: return .rectangle
        case .ellipse: return .ellipse
        case .diamond: return .diamond
        case .text: return .text
        case .highlighter: return .highlighter
        case .eraser: return .eraser
        default: return nil
        }
    }

    public var colorIndex: Int? {
        switch self {
        case .color1: return 0
        case .color2: return 1
        case .color3: return 2
        case .color4: return 3
        case .color5: return 4
        default: return nil
        }
    }

    /// Default global shortcut. Most actions ship unassigned.
    public var defaultGlobal: KeyCombo? {
        switch self {
        case .toggle: return .optShift(kVK_ANSI_D)
        case .halo: return .optShift(kVK_ANSI_H)
        case .toolbar: return .optShift(kVK_ANSI_T)
        case .whiteboard: return .optShift(kVK_ANSI_W)
        case .spotlight: return .optShift(kVK_ANSI_S)
        case .magnifier: return .optShift(kVK_ANSI_M)
        case .zoom: return .optShift(kVK_ANSI_Z)
        case .screenshotCopy: return .optShift(kVK_ANSI_C)
        // Click-through mode hands the keyboard to your apps, so I can't turn it off. This can.
        case .interactive: return .optShift(kVK_ANSI_I)
        case .haloBigger: return .optShift(kVK_ANSI_Equal)
        case .haloSmaller: return .optShift(kVK_ANSI_Minus)
        default: return nil
        }
    }

    /// Default single key while drawing.
    public var defaultDrawKey: KeyCombo? {
        let code: Int?
        switch self {
        case .select: code = kVK_ANSI_V
        case .pen: code = kVK_ANSI_P
        case .line: code = kVK_ANSI_L
        case .arrow: code = kVK_ANSI_A
        case .rectangle: code = kVK_ANSI_R
        case .ellipse: code = kVK_ANSI_C
        case .diamond: code = kVK_ANSI_D
        case .text: code = kVK_ANSI_T
        case .highlighter: code = kVK_ANSI_H
        case .eraser: code = kVK_ANSI_E
        case .color1: code = kVK_ANSI_1
        case .color2: code = kVK_ANSI_2
        case .color3: code = kVK_ANSI_3
        case .color4: code = kVK_ANSI_4
        case .color5: code = kVK_ANSI_5
        case .gradient: code = kVK_ANSI_G
        case .wider: code = kVK_ANSI_RightBracket
        case .thinner: code = kVK_ANSI_LeftBracket
        case .fade: code = kVK_ANSI_F
        case .screenshot: code = kVK_ANSI_S
        case .interactive: code = kVK_ANSI_I
        case .width: code = kVK_ANSI_W
        default: code = nil
        }
        return code.map { KeyCombo($0) }
    }

    /// Actions that can have a drawing key (only active while the canvas has the keyboard).
    public var allowsDrawKey: Bool {
        ![.toggle, .start, .stop, .settings].contains(self)
    }

    /// Part 2 actions. Present everywhere.
    /// Features that do nothing useful on the whiteboard: board drawings never fade, the board
    /// always takes clicks, and the board zooms itself.
    public var unusedOnWhiteboard: Bool {
        switch self {
        case .fade, .interactive, .zoom, .zoomMode: return true
        default: return false
        }
    }

    public var isExtra: Bool {
        switch self {
        case .whiteboard, .spotlight, .magnifier, .zoom, .spotlightBigger, .spotlightSmaller, .zoomIn, .zoomOut, .zoomMode,
             .screenshot, .screenshotCopy, .diamond:
            return true
        default:
            return false
        }
    }

    /// Short description for the README and URL docs.
    public var urlHelp: String {
        switch self {
        case .width: return "Set line width. `screendraw://width?value=8` (without a value, uses the preset width)"
        case .color1, .color2, .color3, .color4, .color5: return "Pick \(title.lowercased())"
        default: return title
        }
    }
}
