import CoreGraphics
import Foundation

public enum AppPresence: String, Codable, CaseIterable {
    case menuBar, dock, both
    public var title: String {
        switch self {
        case .menuBar: return "Menu bar"
        case .dock: return "Dock"
        case .both: return "Menu bar and Dock"
        }
    }
}

public struct GeneralSettings: Codable, Equatable {
    public var presence: AppPresence = .both
    /// Stays in pass-through; holding Fn draws.
    public var interactiveMode = false
    /// Holding Fn clicks through (or draws in click-through mode).
    public var fnEnabled = true
    /// Caps Lock acts like a held Fn, as a press-once toggle.
    public var capsLockToggle = false
    public var keepDrawings = false
    public var showToolIndicator = true
    public var showToasts = true
    public init() {}

    /// The key that swaps drawing and clicking. Never "none": click-through mode would leave no way to draw.
    public var switchKey: SwitchKey {
        get { fnEnabled && capsLockToggle ? .both : capsLockToggle ? .capsLock : .fn }
        set { fnEnabled = newValue != .capsLock; capsLockToggle = newValue != .fn }
    }
}

public enum SwitchKey: String, CaseIterable {
    case fn, capsLock, both
    public var title: String {
        switch self {
        case .fn: return "Hold Fn"
        case .capsLock: return "Caps Lock"
        case .both: return "Either one"
        }
    }
    /// What you do to swap: "hold Fn", "turn on Caps Lock".
    public var action: String {
        switch self {
        case .fn: return "hold Fn"
        case .capsLock: return "turn on Caps Lock"
        case .both: return "hold Fn or turn on Caps Lock"
        }
    }
}

public enum FadeDefaults {
    public static let seconds = 3.0
}

public struct DrawingSettings: Codable, Equatable {
    public var colors: [RGBA] = [
        RGBA(hex: 0xFF3B30), RGBA(hex: 0xFFCC00), RGBA(hex: 0x34C759), RGBA(hex: 0x0A84FF), RGBA(hex: 0xFFFFFF),
    ]
    public var colorIndex = 0
    /// When set, new marks use this gradient instead of the picked color.
    public var gradient: [RGBA]? = nil
    public var width = 4.0
    public var presetWidth = 12.0
    public var fadeEnabled = true
    public var fadeSeconds = FadeDefaults.seconds
    public var fontName = "Helvetica Neue"
    public var fontSize = 28.0
    public var hidePlaceholder = false
    public var tool: Tool = .pen
    public init() {}

    public static let widths: [Double] = [1, 2, 3, 4, 6, 8, 12, 16, 24, 32]

    public var paint: Paint {
        if let g = gradient, g.count == 2 { return .gradient(g[0], g[1]) }
        return .solid(colors[max(0, min(colors.count - 1, colorIndex))])
    }
}

public enum HaloShape: String, Codable, CaseIterable {
    case circle, squircle, rhombus
    public var title: String { rawValue.capitalized }
}

public enum HaloVisibility: String, Codable, CaseIterable {
    case always, moving, click
    public var title: String {
        switch self {
        case .always: return "Always"
        case .moving: return "Only while moving"
        case .click: return "Only on click"
        }
    }
}

public enum HaloAnimation: String, Codable, CaseIterable {
    case none, pulse
    public var title: String { self == .none ? "None" : "Gentle pulse" }
}

public struct HaloSettings: Codable, Equatable {
    public var enabled = false
    public var shape: HaloShape = .circle
    public var color = RGBA(hex: 0xFFCC00)
    public var size = 48.0
    public var thickness = 3.0
    public var opacity = 0.75
    public var dashed = false
    public var glow = false
    public var animationStyle: HaloAnimation = .none
    public var visibility: HaloVisibility = .always
    public var leftRipple = true
    public var rightRipple = true
    public var leftRippleColor = RGBA(hex: 0xFFCC00)
    public var rightRippleColor = RGBA(hex: 0x0A84FF)
    public init() {}
}

public struct ToolbarSettings: Codable, Equatable {
    public var visible = true
    /// Each toolbar button shows its key, so new users needn't memorize them.
    public var showKeyHints = true
    /// Center of the toolbar as a fraction of its screen. Nil means top center.
    public var x: Double? = nil
    public var y: Double? = nil
    public var displayID: String? = nil
    public init() {}
}

public enum SpotlightShape: String, Codable, CaseIterable {
    case circle, roundedRect, squircle
    public var title: String {
        switch self {
        case .circle: return "Circle"
        case .roundedRect: return "Rounded rectangle"
        case .squircle: return "Squircle"
        }
    }
}

public enum ZoomMode: String, Codable, CaseIterable {
    case lens, fullScreen
    public var title: String { self == .lens ? "Magnifier" : "Whole screen" }
}

public enum ZoomShape: String, Codable, CaseIterable {
    case circle, roundedRect
    public var title: String { self == .circle ? "Circle" : "Rounded rectangle" }
}

public struct ExtrasSettings: Codable, Equatable {
    public var whiteboardColor = RGBA(hex: 0xFFFFFF)
    /// Rough hand-drawn lines on the whiteboard. Off draws clean lines.
    public var sketch = true
    public var boardFill: FillStyle = .none
    public var elbowArrows = false
    public var grid = false
    /// The Screen Recording explanation has been shown once.
    public var captureAsked = false
    public var spotlightShape: SpotlightShape = .circle
    public var spotlightSize = 220.0
    public var spotlightDim = 0.6
    /// Unused since the magnifier and zoom split. Kept so older saved settings still load.
    public var zoomMode: ZoomMode = .lens
    /// Whole-screen zoom level.
    public var zoomLevel = 2.0
    public var magnifierLevel = 2.0
    public var zoomSize = 320.0
    public var zoomShape: ZoomShape = .circle
    public var zoomBorder = true
    public var zoomDim = false
    public var screenshotFolder: String? = nil
    public init() {}
}

public struct ShortcutSettings: Codable, Equatable {
    /// Action raw value to combo. A missing key means "use the default". A `none` entry means cleared.
    public var global: [String: KeyCombo] = [:]
    public var drawing: [String: KeyCombo] = [:]
    public init() {}

    public static let cleared = KeyCombo(-1 & 0xFFFF)

    public func globalCombo(_ a: Action) -> KeyCombo? {
        if let c = global[a.rawValue] { return c == Self.cleared ? nil : c }
        return a.defaultGlobal
    }

    public func drawCombo(_ a: Action) -> KeyCombo? {
        if let c = drawing[a.rawValue] { return c == Self.cleared ? nil : c }
        return a.defaultDrawKey
    }

    public mutating func setGlobal(_ a: Action, _ c: KeyCombo?) { global[a.rawValue] = c ?? Self.cleared }
    public mutating func setDrawing(_ a: Action, _ c: KeyCombo?) { drawing[a.rawValue] = c ?? Self.cleared }

    public mutating func clearAll(_ section: ShortcutSection) {
        for a in Action.allCases {
            if section == .global { setGlobal(a, nil) } else if a.allowsDrawKey { setDrawing(a, nil) }
        }
    }

    public mutating func resetDefaults(_ section: ShortcutSection) {
        if section == .global { global = [:] } else { drawing = [:] }
    }
}

public struct Settings: Codable, Equatable {
    public var general = GeneralSettings()
    public var drawing = DrawingSettings()
    public var halo = HaloSettings()
    public var toolbar = ToolbarSettings()
    public var extras = ExtrasSettings()
    public var shortcuts = ShortcutSettings()
    public init() {}

    /// Decodes saved data on top of the defaults, so missing or unknown fields never lose settings.
    public static func decode(_ data: Data) -> Settings {
        var s = decodeRaw(data)
        // Older builds let both switch keys be off, which stranded click-through mode.
        if !s.general.fnEnabled && !s.general.capsLockToggle { s.general.fnEnabled = true }
        return s
    }

    static func decodeRaw(_ data: Data) -> Settings {
        guard let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defaultsData = try? JSONEncoder().encode(Settings()),
              let defaults = try? JSONSerialization.jsonObject(with: defaultsData) as? [String: Any]
        else { return Settings() }
        let merged = merge(defaults, saved)
        if let d = try? JSONSerialization.data(withJSONObject: merged),
           let s = try? JSONDecoder().decode(Settings.self, from: d) {
            return s
        }
        // A section with a bad value: fall back one section at a time.
        var result = Settings()
        func section<T: Decodable>(_ key: String, _ type: T.Type) -> T? {
            guard let obj = merged[key], let d = try? JSONSerialization.data(withJSONObject: obj) else { return nil }
            return try? JSONDecoder().decode(T.self, from: d)
        }
        if let v = section("general", GeneralSettings.self) { result.general = v }
        if let v = section("drawing", DrawingSettings.self) { result.drawing = v }
        if let v = section("halo", HaloSettings.self) { result.halo = v }
        if let v = section("toolbar", ToolbarSettings.self) { result.toolbar = v }
        if let v = section("extras", ExtrasSettings.self) { result.extras = v }
        if let v = section("shortcuts", ShortcutSettings.self) { result.shortcuts = v }
        return result
    }

    /// Saved values win. Nested objects merge so new fields keep their defaults.
    static func merge(_ base: [String: Any], _ over: [String: Any]) -> [String: Any] {
        var out = base
        for (k, v) in over {
            if let b = base[k] as? [String: Any], let o = v as? [String: Any] {
                out[k] = merge(b, o)
            } else {
                out[k] = v
            }
        }
        return out
    }
}
