import Foundation

/// Parses `screendraw://name?param=value` into an action.
public enum URLRouter {
    public struct Request: Equatable {
        public var action: Action
        public var value: Double?
    }

    public static let scheme = "screendraw"

    public static func parse(_ url: URL) -> Request? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        var name = url.host ?? ""
        if name.isEmpty { name = url.pathComponents.first { $0 != "/" } ?? "" }
        name = name.lowercased()
        let aliases: [String: Action] = ["annotate": .toggle, "draw": .toggle, "cursor": .halo, "highlight": .halo,
                                         "color": .color1, "on": .start, "off": .stop, "board": .whiteboard,
                                         "click-through": .interactive, "clickthrough": .interactive]
        guard let action = Action(rawValue: name) ?? aliases[name] else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let raw = items.first { ["value", "index", "width", "level", "size"].contains($0.name) }?.value
        let value = raw.flatMap(Double.init)
        if name == "color", let v = value {
            let idx = Int(v) - 1
            let colors: [Action] = [.color1, .color2, .color3, .color4, .color5]
            guard colors.indices.contains(idx) else { return nil }
            return Request(action: colors[idx], value: nil)
        }
        return Request(action: action, value: value)
    }
}
