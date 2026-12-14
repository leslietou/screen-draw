import AppKit
import QuartzCore

/// The ring around the pointer.
final class HaloLayer: CAShapeLayer {
    private var applied: HaloSettings?

    override init() {
        super.init()
        fillColor = nil
        actions = ["position": NSNull(), "bounds": NSNull(), "path": NSNull(), "opacity": NSNull()]
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    func apply(_ s: HaloSettings, scale: CGFloat) {
        guard s != applied else { return }
        applied = s
        let size = CGFloat(s.size)
        bounds = CGRect(x: 0, y: 0, width: size, height: size)
        contentsScale = scale
        path = HaloLayer.path(s.shape, in: bounds.insetBy(dx: CGFloat(s.thickness) / 2, dy: CGFloat(s.thickness) / 2))
        strokeColor = s.color.cgColor
        lineWidth = CGFloat(s.thickness)
        opacity = Float(s.opacity)
        lineDashPattern = s.dashed ? [NSNumber(value: s.thickness * 2.2), NSNumber(value: s.thickness * 1.8)] : nil
        if s.glow {
            shadowColor = s.color.cgColor
            shadowOpacity = 1
            shadowRadius = 8
            shadowOffset = .zero
            shadowPath = path?.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 4)
        } else {
            shadowOpacity = 0
            shadowPath = nil
        }
        removeAnimation(forKey: "pulse")
        if s.animationStyle == .pulse && !Motion.reduced {
            let a = CABasicAnimation(keyPath: "transform.scale")
            a.fromValue = 1
            a.toValue = 1.12
            a.duration = Motion.pulse
            a.autoreverses = true
            a.repeatCount = .infinity
            a.timingFunction = Motion.easeInOut
            add(a, forKey: "pulse")
        }
    }

    static func path(_ shape: HaloShape, in r: CGRect) -> CGPath {
        switch shape {
        case .circle:
            return CGPath(ellipseIn: r, transform: nil)
        case .squircle:
            return superellipse(r, n: 4)
        case .rhombus:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.closeSubpath()
            return p
        }
    }

    static func superellipse(_ r: CGRect, n: Double) -> CGPath {
        let p = CGMutablePath()
        let a = Double(r.width / 2), b = Double(r.height / 2)
        let steps = 96
        for i in 0...steps {
            let t = Double(i) / Double(steps) * 2 * .pi
            let c = cos(t), s = sin(t)
            let x = Double(r.midX) + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
            let y = Double(r.midY) + b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
        }
        p.closeSubpath()
        return p
    }
}
