import CoreGraphics
import Foundation

public enum Tool: String, Codable, CaseIterable {
    case pen, line, arrow, rectangle, ellipse, text, highlighter, eraser

    public var title: String {
        switch self {
        case .pen: return "Pen"
        case .line: return "Line"
        case .arrow: return "Arrow"
        case .rectangle: return "Rectangle"
        case .ellipse: return "Ellipse"
        case .text: return "Text"
        case .highlighter: return "Highlighter"
        case .eraser: return "Eraser"
        }
    }

    /// SF Symbol name used by the toolbar and the cursor indicator.
    public var symbol: String {
        switch self {
        case .pen: return "scribble"
        case .line: return "line.diagonal"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .text: return "textformat"
        case .highlighter: return "highlighter"
        case .eraser: return "eraser"
        }
    }
}

/// Solid color or a two-color gradient.
public enum Paint: Codable, Equatable {
    case solid(RGBA)
    case gradient(RGBA, RGBA)

    public var primary: RGBA {
        switch self {
        case .solid(let c): return c
        case .gradient(let a, _): return a
        }
    }
}

public struct MarkStyle: Codable, Equatable {
    public var paint: Paint
    public var width: Double
    /// 0 means no fill. Used by rectangle and ellipse when Option is held.
    public var fillOpacity: Double
    public var fontName: String
    public var fontSize: Double

    public init(paint: Paint, width: Double, fillOpacity: Double = 0, fontName: String = "Helvetica Neue", fontSize: Double = 28) {
        self.paint = paint
        self.width = width
        self.fillOpacity = fillOpacity
        self.fontName = fontName
        self.fontSize = fontSize
    }
}
