import AppKit
import QuartzCore

/// A small chip near the cursor showing the current tool and color.
final class ToolIndicatorLayer: CALayer {
    private let dot = CALayer()
    private let icon = CALayer()
    private var key: String = ""

    override init() {
        super.init()
        actions = ["position": NSNull(), "contents": NSNull(), "hidden": NSNull(), "backgroundColor": NSNull()]
        bounds = CGRect(x: 0, y: 0, width: 40, height: 22)
        cornerRadius = 11
        backgroundColor = NSColor(white: 0.1, alpha: 0.78).cgColor
        borderColor = NSColor(white: 1, alpha: 0.18).cgColor
        borderWidth = 0.5
        dot.frame = CGRect(x: 6, y: 5, width: 12, height: 12)
        dot.cornerRadius = 6
        dot.borderColor = NSColor(white: 1, alpha: 0.6).cgColor
        dot.borderWidth = 1
        dot.actions = ["backgroundColor": NSNull()]
        icon.frame = CGRect(x: 21, y: 4, width: 14, height: 14)
        icon.contentsGravity = .resizeAspect
        icon.actions = ["contents": NSNull()]
        addSublayer(dot)
        addSublayer(icon)
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    func update(tool: Tool, paint: Paint, scale: CGFloat) {
        let k = "\(tool.rawValue)-\(paint)"
        guard k != key else { return }
        key = k
        contentsScale = scale
        icon.contentsScale = scale
        dot.backgroundColor = paint.primary.cgColor
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        if let img = NSImage(systemSymbolName: tool.symbol, accessibilityDescription: tool.title)?
            .withSymbolConfiguration(config) {
            let tinted = NSImage(size: img.size, flipped: false) { r in
                img.draw(in: r)
                NSColor.white.set()
                r.fill(using: .sourceAtop)
                return true
            }
            icon.contents = tinted
        }
    }
}
