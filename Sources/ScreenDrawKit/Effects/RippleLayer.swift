import AppKit
import QuartzCore

/// A one-shot ring that grows and fades where the user clicked.
enum RippleLayer {
    static func play(in parent: CALayer, at p: CGPoint, color: RGBA, right: Bool, baseSize: CGFloat, scale: CGFloat) {
        let size = max(24, baseSize * 0.9)
        let l = CAShapeLayer()
        l.contentsScale = scale
        l.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        l.position = p
        l.fillColor = right ? nil : color.withAlpha(0.18).cgColor
        l.strokeColor = color.cgColor
        l.lineWidth = right ? 2 : 3
        // Right click: a dashed double ring so it reads differently even in grayscale.
        if right {
            l.lineDashPattern = [4, 3]
            let path = CGMutablePath()
            path.addEllipse(in: l.bounds.insetBy(dx: 2, dy: 2))
            path.addEllipse(in: l.bounds.insetBy(dx: size * 0.22, dy: size * 0.22))
            l.path = path
        } else {
            l.path = CGPath(ellipseIn: l.bounds.insetBy(dx: 2, dy: 2), transform: nil)
        }
        Motion.instant { parent.addSublayer(l) }

        let reduced = Motion.reduced
        CATransaction.begin()
        CATransaction.setCompletionBlock { l.removeFromSuperlayer() }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        let group = CAAnimationGroup()
        if reduced {
            group.animations = [fade]
        } else {
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.4
            grow.toValue = right ? 1.4 : 1.6
            group.animations = [grow, fade]
        }
        group.duration = Motion.ripple
        group.timingFunction = Motion.easeOut
        group.isRemovedOnCompletion = false
        group.fillMode = .forwards
        l.add(group, forKey: "ripple")
        CATransaction.commit()
    }
}
