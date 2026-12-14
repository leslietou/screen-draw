import CoreGraphics
import Foundation

public struct StrokePoint: Codable, Equatable {
    public var x: Double
    public var y: Double
    /// 0...1. 0.5 when the device has no pressure.
    public var pressure: Double

    public init(x: Double, y: Double, pressure: Double = 0.5) {
        self.x = x; self.y = y; self.pressure = pressure
    }

    public init(_ p: CGPoint, pressure: Double = 0.5) {
        self.init(x: Double(p.x), y: Double(p.y), pressure: pressure)
    }

    public var cg: CGPoint { CGPoint(x: x, y: y) }
}

/// One drawn thing on screen. Coordinates are points, top-left origin, relative to its display.
public struct Mark: Codable, Equatable, Identifiable {
    public var id: UUID
    public var tool: Tool
    /// Pen and highlighter: every sample. Shapes: start and end. Text: the top-left anchor.
    public var points: [StrokePoint]
    public var text: String
    public var style: MarkStyle
    /// Shift was held: straight line, square or circle. Already applied to `points` for shapes.
    public var usesPressure: Bool
    public var seed: UInt64
    public var created: Date
    /// When this mark starts fading. Nil means it never fades.
    public var fadeAt: Date?
    /// Control was held while drawing: never fades.
    public var pinned: Bool

    public init(id: UUID = UUID(), tool: Tool, points: [StrokePoint], text: String = "", style: MarkStyle,
                usesPressure: Bool = false, seed: UInt64 = UInt64.random(in: 1...UInt64.max),
                created: Date = Date(), fadeAt: Date? = nil, pinned: Bool = false) {
        self.id = id
        self.tool = tool
        self.points = points
        self.text = text
        self.style = style
        self.usesPressure = usesPressure
        self.seed = seed
        self.created = created
        self.fadeAt = fadeAt
        self.pinned = pinned
    }

    public func moved(by d: CGVector) -> Mark {
        var m = self
        m.points = points.map { StrokePoint(x: $0.x + Double(d.dx), y: $0.y + Double(d.dy), pressure: $0.pressure) }
        return m
    }

    public func scaled(x sx: Double, y sy: Double) -> Mark {
        var m = self
        m.points = points.map { StrokePoint(x: $0.x * sx, y: $0.y * sy, pressure: $0.pressure) }
        return m
    }

    /// Size of a text mark, measured by the renderer and stored for hit testing.
    public var textSize: CGSize = .zero

    enum CodingKeys: String, CodingKey {
        case id, tool, points, text, style, usesPressure, seed, created, fadeAt, pinned, textW, textH
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        tool = try c.decode(Tool.self, forKey: .tool)
        points = try c.decode([StrokePoint].self, forKey: .points)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        style = try c.decode(MarkStyle.self, forKey: .style)
        usesPressure = try c.decodeIfPresent(Bool.self, forKey: .usesPressure) ?? false
        seed = try c.decodeIfPresent(UInt64.self, forKey: .seed) ?? 1
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        fadeAt = try c.decodeIfPresent(Date.self, forKey: .fadeAt)
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        let w = try c.decodeIfPresent(Double.self, forKey: .textW) ?? 0
        let h = try c.decodeIfPresent(Double.self, forKey: .textH) ?? 0
        textSize = CGSize(width: w, height: h)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(tool, forKey: .tool)
        try c.encode(points, forKey: .points)
        try c.encode(text, forKey: .text)
        try c.encode(style, forKey: .style)
        try c.encode(usesPressure, forKey: .usesPressure)
        try c.encode(seed, forKey: .seed)
        try c.encode(created, forKey: .created)
        try c.encodeIfPresent(fadeAt, forKey: .fadeAt)
        try c.encode(pinned, forKey: .pinned)
        try c.encode(Double(textSize.width), forKey: .textW)
        try c.encode(Double(textSize.height), forKey: .textH)
    }
}
