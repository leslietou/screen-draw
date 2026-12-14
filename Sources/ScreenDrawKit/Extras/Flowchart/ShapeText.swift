import AppKit

/// Where text goes inside a shape: centered, wrapping to the shape's inner box.
public enum ShapeText {
    public static let padding: CGFloat = 8

    public static func innerRect(_ m: Mark) -> CGRect {
        let r = Connector.shapeRect(m)
        let w = CGFloat(m.style.width)
        switch m.tool {
        case .ellipse:
            let k = 1 / sqrt(2.0)
            let iw = r.width * k, ih = r.height * k
            return CGRect(x: r.midX - iw / 2, y: r.midY - ih / 2, width: iw, height: ih).insetBy(dx: padding / 2, dy: padding / 2)
        case .diamond:
            return CGRect(x: r.midX - r.width * 0.3, y: r.midY - r.height * 0.25, width: r.width * 0.6, height: r.height / 2)
        default:
            return r.insetBy(dx: w / 2 + padding, dy: w / 2 + padding)
        }
    }

    /// Font size for shape labels and arrow labels.
    public static func fontSize(_ m: Mark) -> Double { max(12, min(m.style.fontSize * 0.7, 28)) }

    public static let minFontSize = 9.0

    public static func font(_ m: Mark, size: Double) -> NSFont {
        NSFont(name: m.style.fontName, size: CGFloat(size)) ?? .systemFont(ofSize: CGFloat(size), weight: .medium)
    }

    /// Largest size, up to the normal one, at which a shape's label fits inside it without breaking words.
    public static func fittedFontSize(_ m: Mark) -> Double {
        var size = fontSize(m)
        guard m.tool.isShape, !m.label.isEmpty else { return size }
        let inner = innerRect(m)
        let words = m.label.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
        while size > minFontSize {
            let f = font(m, size: size)
            let widest = words.map { ($0 as NSString).size(withAttributes: [.font: f]).width }.max() ?? 0
            let h = NSAttributedString(string: m.label, attributes: [.font: f])
                .boundingRect(with: CGSize(width: inner.width, height: 10_000), options: [.usesLineFragmentOrigin]).height
            if widest <= inner.width && h <= inner.height { break }
            size -= 1
        }
        return size
    }
}
