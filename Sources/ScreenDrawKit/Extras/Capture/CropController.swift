import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Pure crop geometry. Points have a bottom-left origin, like the view.
enum CropMath {
    struct Edges: OptionSet {
        let rawValue: Int
        static let left = Edges(rawValue: 1), right = Edges(rawValue: 2), bottom = Edges(rawValue: 4), top = Edges(rawValue: 8)
    }

    /// Smaller than this is a stray click, not a crop.
    static let minSide: CGFloat = 8

    static func rect(_ a: CGPoint, _ b: CGPoint, in bounds: CGRect) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)).intersection(bounds)
    }

    /// The edges within reach of the pointer. Two edges mean a corner; none means the inside or outside.
    static func edges(at p: CGPoint, of r: CGRect, reach: CGFloat = 8) -> Edges {
        guard r.insetBy(dx: -reach, dy: -reach).contains(p) else { return [] }
        var e: Edges = []
        if abs(p.x - r.minX) <= reach { e.insert(.left) } else if abs(p.x - r.maxX) <= reach { e.insert(.right) }
        if abs(p.y - r.minY) <= reach { e.insert(.bottom) } else if abs(p.y - r.maxY) <= reach { e.insert(.top) }
        return e
    }

    static func resize(_ r: CGRect, _ e: Edges, by d: CGVector, in bounds: CGRect) -> CGRect {
        var x0 = r.minX, x1 = r.maxX, y0 = r.minY, y1 = r.maxY
        if e.contains(.left) { x0 = min(max(x0 + d.dx, bounds.minX), x1 - minSide) }
        if e.contains(.right) { x1 = max(min(x1 + d.dx, bounds.maxX), x0 + minSide) }
        if e.contains(.bottom) { y0 = min(max(y0 + d.dy, bounds.minY), y1 - minSide) }
        if e.contains(.top) { y1 = max(min(y1 + d.dy, bounds.maxY), y0 + minSide) }
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    static func move(_ r: CGRect, by d: CGVector, in bounds: CGRect) -> CGRect {
        CGRect(x: min(max(r.minX + d.dx, bounds.minX), bounds.maxX - r.width),
               y: min(max(r.minY + d.dy, bounds.minY), bounds.maxY - r.height), width: r.width, height: r.height)
    }

    /// The selection in image pixels, whose origin is the top left.
    static func pixels(_ r: CGRect, view: CGSize, image: CGSize) -> CGRect {
        let kx = image.width / view.width, ky = image.height / view.height
        return CGRect(x: r.minX * kx, y: (view.height - r.maxY) * ky, width: r.width * kx, height: r.height * ky)
            .integral.intersection(CGRect(origin: .zero, size: image))
    }

    /// Under the selection, else above it, else inside its bottom edge. Always on screen.
    static func barOrigin(_ size: CGSize, for r: CGRect, in bounds: CGRect) -> CGPoint {
        let gap: CGFloat = 12
        var y = r.minY - gap - size.height
        if y < bounds.minY + gap { y = r.maxY + gap }
        if y + size.height > bounds.maxY - gap { y = r.minY + gap }
        let x = min(max(r.midX - size.width / 2, bounds.minX + gap), bounds.maxX - size.width - gap)
        return CGPoint(x: x, y: max(y, bounds.minY + gap))
    }
}

/// Shows the screenshot over the whole display. Drag over the part you want, then copy it.
@MainActor
final class CropController {
    private var window: CropWindow?
    var isOpen: Bool { window != nil }

    /// `done` gets the cropped picture. Closing without one leaves the clipboard alone.
    func open(_ img: CGImage, on screen: NSScreen, done: @escaping (CGImage) -> Void) {
        close()
        let w = CropWindow(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let view = CropView(frame: CGRect(origin: .zero, size: screen.frame.size), image: img)
        view.onFinish = { [weak self] rect in
            self?.close()
            guard let rect, let cropped = img.cropping(to: rect) else { return }
            done(cropped)
        }
        w.level = WindowLevels.screenshot
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        w.hasShadow = false
        w.hidesOnDeactivate = false
        w.isReleasedWhenClosed = false
        w.animationBehavior = .none
        w.acceptsMouseMovedEvents = true
        w.contentView = view
        w.setFrame(screen.frame, display: true)
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(view)
        window = w
    }

    func close() {
        guard let w = window else { return }
        window = nil
        w.orderOut(nil)
        // Back to drawing: the canvas takes the keyboard again.
        let app = AppController.shared
        if app.state.annotating, app.state.catchingMouse { app.overlay.setCatching(true) }
    }
}

final class CropWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class CropView: NSView {
    /// Image pixels to keep, or nil to leave the full screenshot on the clipboard.
    var onFinish: ((CGRect?) -> Void)?
    private(set) var selection: CGRect?

    private enum Drag { case new, move, resize(CropMath.Edges) }
    private var drag: Drag?
    /// Where the drag began, and the selection then. Measuring from there keeps the edge under the pointer.
    private var start = (point: CGPoint.zero, rect: CGRect.zero)
    private let imageSize: CGSize
    private let picture = CALayer()
    private let dim = CAShapeLayer()
    private let outline = CAShapeLayer()
    private let handles = CAShapeLayer()
    private var bar: NSView?

    init(frame: CGRect, image: CGImage) {
        imageSize = CGSize(width: image.width, height: image.height)
        super.init(frame: frame)
        wantsLayer = true
        picture.contents = image
        picture.frame = bounds
        dim.fillRule = .evenOdd
        dim.fillColor = NSColor.black.withAlphaComponent(0.5).cgColor
        outline.fillColor = nil
        outline.strokeColor = NSColor.white.cgColor
        outline.lineWidth = 1.5
        handles.fillColor = NSColor.white.cgColor
        handles.shadowOpacity = 0.4
        handles.shadowRadius = 1.5
        handles.shadowOffset = .zero
        for l in [picture, dim, outline, handles] { layer?.addSublayer(l) }
        setAccessibilityLabel("Crop screenshot")
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func refresh() {
        let all = CGMutablePath()
        all.addRect(bounds)
        let knobs = CGMutablePath()
        if let r = selection {
            all.addRect(r)
            for x in [r.minX, r.midX, r.maxX] {
                for y in [r.minY, r.midY, r.maxY] where !(x == r.midX && y == r.midY) {
                    knobs.addEllipse(in: CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
                }
            }
        }
        Motion.instant {
            dim.path = all
            outline.path = selection.map { CGPath(rect: $0, transform: nil) }
            handles.path = knobs
        }
        // The bar stays out of the way while you drag.
        if drag == nil { showBar() } else { bar?.isHidden = true }
        window?.invalidateCursorRects(for: self)
    }

    private func showBar() {
        bar?.removeFromSuperview()
        let host = FirstClickHostingView(rootView: CropBar(hasSelection: selection != nil,
                                                          copy: { [weak self] in self?.finish() },
                                                          cancel: { [weak self] in self?.onFinish?(nil) }))
        let size = host.fittingSize
        let origin = selection.map { CropMath.barOrigin(size, for: $0, in: bounds) }
            ?? CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
        host.frame = CGRect(origin: CGPoint(x: origin.x.rounded(), y: origin.y.rounded()), size: size)
        addSubview(host)
        bar = host
    }

    private func finish() {
        onFinish?(selection.map { CropMath.pixels($0, view: bounds.size, image: imageSize) })
    }

    // MARK: mouse

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
        guard let r = selection else { return }
        addCursorRect(r, cursor: .openHand)
        let k: CGFloat = 16
        addCursorRect(CGRect(x: r.minX - k / 2, y: r.minY, width: k, height: r.height), cursor: .resizeLeftRight)
        addCursorRect(CGRect(x: r.maxX - k / 2, y: r.minY, width: k, height: r.height), cursor: .resizeLeftRight)
        addCursorRect(CGRect(x: r.minX, y: r.minY - k / 2, width: r.width, height: k), cursor: .resizeUpDown)
        addCursorRect(CGRect(x: r.minX, y: r.maxY - k / 2, width: r.width, height: k), cursor: .resizeUpDown)
        if let bar { addCursorRect(bar.frame, cursor: .arrow) }
    }

    override func mouseDown(with event: NSEvent) {
        if window?.isKeyWindow == false { window?.makeKey() }
        let p = convert(event.locationInWindow, from: nil)
        start = (p, selection ?? .zero)
        if let r = selection {
            let e = CropMath.edges(at: p, of: r)
            if !e.isEmpty { drag = .resize(e) }
            else if r.contains(p) { drag = .move }
            else { drag = .new; selection = nil }
        } else {
            drag = .new
        }
        refresh()
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let d = CGVector(dx: p.x - start.point.x, dy: p.y - start.point.y)
        switch drag {
        case .new: selection = CropMath.rect(start.point, p, in: bounds)
        case .move: selection = CropMath.move(start.rect, by: d, in: bounds)
        case .resize(let e): selection = CropMath.resize(start.rect, e, by: d, in: bounds)
        case nil: return
        }
        refresh()
    }

    override func mouseUp(with event: NSEvent) {
        drag = nil
        if let r = selection, r.width < CropMath.minSide || r.height < CropMath.minSide { selection = nil }
        refresh()
    }

    // MARK: keys

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Return, kVK_ANSI_KeypadEnter: finish()
        case kVK_Escape: onFinish?(nil)
        default: break
        }
    }

    /// ⌘C copies too, since that's what your hands expect.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), Int(event.keyCode) == kVK_ANSI_C else { return false }
        finish()
        return true
    }
}

/// What to do next: a hint before you drag, then the two ways out.
struct CropBar: View {
    let hasSelection: Bool
    let copy: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            if hasSelection {
                CropBarButton(title: "Copy", key: "↩", filled: true, action: copy)
            } else {
                Text("Drag over the part you want")
                    .foregroundStyle(.white)
                    .padding(.leading, 8)
                    .padding(.trailing, 6)
            }
            CropBarButton(title: "Cancel", key: "Esc", filled: false, action: cancel)
        }
        .font(.system(size: 13, weight: .medium))
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.12)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
        .fixedSize()
    }
}

private struct CropBarButton: View {
    let title: String
    let key: String
    let filled: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                Text(key).opacity(0.6)
            }
            .foregroundStyle(filled ? Color.black : Color.white)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(filled ? (hover ? 1 : 0.9) : (hover ? 0.2 : 0.1))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(title)
    }
}
