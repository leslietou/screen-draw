import AppKit
import QuartzCore

/// Turns marks into Core Animation layers. Vector layers only, no screen-sized bitmaps.
@MainActor
public final class MarkRenderer {
    /// Top-left origin container. All mark layers live here.
    public let root = CALayer()
    private let highlightGroup = CALayer()
    private let markGroup = CALayer()
    private let overlayGroup = CALayer()
    private var layers: [UUID: CALayer] = [:]
    private var liveLayer: CALayer?
    private let selectionLayer = CAShapeLayer()
    private let bandLayer = CAShapeLayer()
    public var scale: CGFloat = 2

    public init() {
        root.isGeometryFlipped = true
        for g in [highlightGroup, markGroup, overlayGroup] { root.addSublayer(g) }
        selectionLayer.fillColor = nil
        selectionLayer.strokeColor = NSColor.controlAccentColor.cgColor
        selectionLayer.lineWidth = 1.5
        selectionLayer.lineDashPattern = [5, 4]
        bandLayer.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.08).cgColor
        bandLayer.strokeColor = NSColor.controlAccentColor.cgColor
        bandLayer.lineWidth = 1
        overlayGroup.addSublayer(selectionLayer)
        overlayGroup.addSublayer(bandLayer)
    }

    public func layout(_ bounds: CGRect) {
        Motion.instant {
            for l in [root, highlightGroup, markGroup, overlayGroup, selectionLayer, bandLayer] { l.frame = bounds }
        }
    }

    // MARK: marks

    public func reset(_ marks: [Mark]) {
        Motion.instant {
            layers.values.forEach { $0.removeFromSuperlayer() }
            layers.removeAll()
            for m in marks { insert(m) }
        }
    }

    public func add(_ marks: [Mark]) {
        Motion.instant { marks.forEach(insert) }
    }

    public func update(_ marks: [Mark]) {
        Motion.instant {
            for m in marks {
                guard let old = layers[m.id] else { continue }
                let new = makeLayer(m)
                old.superlayer?.replaceSublayer(old, with: new)
                layers[m.id] = new
            }
        }
    }

    public func remove(_ ids: [UUID]) {
        Motion.instant {
            for id in ids { layers.removeValue(forKey: id)?.removeFromSuperlayer() }
        }
    }

    /// Fades marks on the GPU. The caller removes them from the document afterwards.
    public func fade(_ ids: [UUID]) {
        for id in ids {
            guard let l = layers[id] else { continue }
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = l.presentation()?.opacity ?? 1
            a.toValue = 0
            a.duration = Motion.fadeOut
            a.timingFunction = Motion.easeInOut
            l.opacity = 0
            l.add(a, forKey: "fade")
        }
    }

    public func setLive(_ mark: Mark?) {
        Motion.instant {
            liveLayer?.removeFromSuperlayer()
            liveLayer = nil
            guard let mark else { return }
            let l = makeLayer(mark)
            (mark.tool == .highlighter ? highlightGroup : markGroup).addSublayer(l)
            liveLayer = l
        }
    }

    public func setHidden(_ ids: Set<UUID>, _ hidden: Bool) {
        Motion.instant { for id in ids { layers[id]?.isHidden = hidden } }
    }

    // MARK: selection

    public func showSelection(_ marks: [Mark]) {
        let p = CGMutablePath()
        for m in marks { p.addRect(MarkGeometry.bounds(of: m).insetBy(dx: -4, dy: -4)) }
        Motion.instant { selectionLayer.path = p }
    }

    public func showBand(_ r: CGRect?) {
        Motion.instant { bandLayer.path = r.map { CGPath(rect: $0, transform: nil) } }
    }

    // MARK: building

    private func insert(_ m: Mark) {
        let l = makeLayer(m)
        (m.tool == .highlighter ? highlightGroup : markGroup).addSublayer(l)
        layers[m.id] = l
    }

    func makeLayer(_ m: Mark) -> CALayer {
        if m.tool == .text { return makeText(m) }
        let path = MarkGeometry.path(for: m)
        let shape = CAShapeLayer()
        shape.contentsScale = scale
        shape.lineCap = .round
        shape.lineJoin = .round
        let color = m.style.paint.primary
        let alpha = m.tool == .highlighter ? 0.35 : 1.0
        let isGradient: Bool
        if case .gradient = m.style.paint { isGradient = true } else { isGradient = false }

        switch MarkGeometry.kind(of: m) {
        case .filledOutline:
            shape.fillColor = (isGradient ? RGBA(0, 0, 0) : color).withAlpha(alpha).cgColor
            shape.strokeColor = nil
        default:
            shape.lineWidth = CGFloat(MarkGeometry.strokeWidth(of: m))
            shape.strokeColor = (isGradient ? RGBA(0, 0, 0) : color).withAlpha(alpha).cgColor
            if m.style.fillOpacity > 0 {
                shape.fillColor = (isGradient ? RGBA(0, 0, 0) : color).withAlpha(m.style.fillOpacity).cgColor
            } else {
                shape.fillColor = nil
            }
        }

        guard case .gradient(let a, let b) = m.style.paint else {
            shape.frame = root.bounds
            shape.path = path
            return shape
        }
        // Gradient: a gradient layer sized to the mark, masked by the shape.
        let w = CGFloat(MarkGeometry.strokeWidth(of: m))
        let box = path.boundingBoxOfPath.insetBy(dx: -w, dy: -w)
        var t = CGAffineTransform(translationX: -box.minX, y: -box.minY)
        shape.path = path.copy(using: &t)
        shape.frame = CGRect(origin: .zero, size: box.size)
        let g = CAGradientLayer()
        g.frame = box
        g.colors = [a.withAlpha(a.a * alpha).cgColor, b.withAlpha(b.a * alpha).cgColor]
        g.startPoint = CGPoint(x: 0, y: 0)
        g.endPoint = CGPoint(x: 1, y: 1)
        g.mask = shape
        return g
    }

    private func makeText(_ m: Mark) -> CALayer {
        let font = TextMetrics.font(m.style)
        let t = CATextLayer()
        t.contentsScale = scale
        t.string = m.text
        t.font = font
        t.fontSize = font.pointSize
        t.alignmentMode = .left
        t.isWrapped = false
        let size = m.textSize == .zero ? TextMetrics.size(m.text, style: m.style) : m.textSize
        let origin = m.points.first?.cg ?? .zero
        t.frame = CGRect(origin: origin, size: size)
        guard case .gradient(let a, let b) = m.style.paint else {
            t.foregroundColor = m.style.paint.primary.cgColor
            return t
        }
        t.foregroundColor = NSColor.black.cgColor
        t.frame = CGRect(origin: .zero, size: size)
        let g = CAGradientLayer()
        g.frame = CGRect(origin: origin, size: size)
        g.colors = [a.cgColor, b.cgColor]
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
        g.mask = t
        return g
    }
}

/// Font and size for text marks. Shared by the editor and the renderer so they line up.
public enum TextMetrics {
    public static func font(_ style: MarkStyle) -> NSFont {
        NSFont(name: style.fontName, size: CGFloat(style.fontSize)) ?? .systemFont(ofSize: CGFloat(style.fontSize), weight: .semibold)
    }

    public static func size(_ text: String, style: MarkStyle) -> CGSize {
        let s = (text as NSString).size(withAttributes: [.font: font(style)])
        return CGSize(width: ceil(s.width) + 2, height: ceil(s.height))
    }
}
