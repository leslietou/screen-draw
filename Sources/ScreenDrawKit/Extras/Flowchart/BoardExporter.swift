import AppKit
import QuartzCore

/// Saves the whiteboard as a PNG or SVG. Draws from the marks, not from the screen, so no permission is needed.
public enum BoardExporter {
    public static let margin: CGFloat = 40

    /// The area the export covers, or nil for an empty board.
    public static func frame(_ marks: [Mark]) -> CGRect? {
        let u = Arrange.union(marks)
        guard !u.isNull, !u.isEmpty || !marks.isEmpty else { return nil }
        return u.insetBy(dx: -margin, dy: -margin).integral
    }

    static func shifted(_ marks: [Mark], by origin: CGPoint) -> [Mark] {
        marks.map { m in
            var c = m.moved(by: CGVector(dx: -origin.x, dy: -origin.y))
            c.fadeAt = nil
            return c
        }
    }

    @MainActor
    public static func png(_ marks: [Mark], background: RGBA, sketch: Bool, scale: CGFloat = 2) -> Data? {
        guard let f = frame(marks) else { return nil }
        let r = MarkRenderer()
        r.scale = scale
        r.board = .init(sketch: sketch, background: background)
        let bounds = CGRect(origin: .zero, size: f.size)
        r.layout(bounds)
        r.reset(shifted(marks, by: f.origin))
        let host = CALayer()
        host.frame = bounds
        host.addSublayer(r.root)
        let w = Int(f.width * scale), h = Int(f.height * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(background.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: scale, y: scale)
        host.render(in: ctx)
        guard let img = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
    }

    public static func svg(_ marks: [Mark], background: RGBA, sketch: Bool) -> String? {
        guard let f = frame(marks) else { return nil }
        let ms = shifted(marks, by: f.origin)
        var defs: [String] = []
        var body: [String] = []
        let ordered = ms.filter { $0.tool == .highlighter } + ms.filter { $0.tool != .highlighter }
        for (i, m) in ordered.enumerated() {
            body.append(contentsOf: elements(m, index: i, sketch: sketch, background: background, defs: &defs))
        }
        let w = Int(f.width), h = Int(f.height)
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg xmlns="http://www.w3.org/2000/svg" width="\(w)" height="\(h)" viewBox="0 0 \(w) \(h)">
        <defs>\(defs.joined())</defs>
        <rect width="100%" height="100%" fill="\(background.hexString)"/>
        \(body.joined(separator: "\n"))
        </svg>
        """
    }

    private static func elements(_ m: Mark, index i: Int, sketch: Bool, background: RGBA, defs: inout [String]) -> [String] {
        var out: [String] = []
        let paintRef: String
        let color = m.style.paint.primary
        if case .gradient(let a, let b) = m.style.paint {
            defs.append("<linearGradient id=\"g\(i)\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"1\"><stop offset=\"0\" stop-color=\"\(a.hexString)\"/><stop offset=\"1\" stop-color=\"\(b.hexString)\"/></linearGradient>")
            paintRef = "url(#g\(i))"
        } else {
            paintRef = color.hexString
        }
        if m.tool == .text {
            let font = TextMetrics.font(m.style)
            let p = m.points.first?.cg ?? .zero
            out.append("<text x=\"\(n(p.x))\" y=\"\(n(p.y + font.ascender))\" font-family=\"\(esc(font.familyName ?? "Helvetica"))\" font-size=\"\(n(font.pointSize))\" font-weight=\"600\" fill=\"\(paintRef)\">\(esc(m.text))</text>")
            return out
        }
        let clean = MarkGeometry.path(for: m)
        let structured = m.tool.isShape || m.tool.isConnector
        let rough = sketch && structured
        if m.tool.isShape {
            switch m.fill {
            case .none: break
            case .solid:
                out.append("<path d=\"\(d(clean))\" fill=\"\(color.hexString)\" fill-opacity=\"0.22\"/>")
            case .hatch, .crossHatch:
                defs.append("<clipPath id=\"c\(i)\"><path d=\"\(d(clean))\"/></clipPath>")
                let hatch = SketchStyle.hatch(clean.boundingBoxOfPath, cross: m.fill == .crossHatch)
                out.append("<path d=\"\(d(hatch))\" clip-path=\"url(#c\(i))\" fill=\"none\" stroke=\"\(color.hexString)\" stroke-opacity=\"0.55\" stroke-width=\"\(n(max(1.2, CGFloat(m.style.width) * 0.4)))\"/>")
            }
        }
        if m.style.fillOpacity > 0, MarkGeometry.kind(of: m) != .filledOutline {
            out.append("<path d=\"\(d(clean))\" fill=\"\(paintRef)\" fill-opacity=\"\(n(CGFloat(m.style.fillOpacity)))\"/>")
        }
        let path = rough ? SketchStyle.rough(clean, seed: m.seed, width: m.style.width) : clean
        let opacity = m.tool == .highlighter ? " opacity=\"0.35\"" : ""
        if MarkGeometry.kind(of: m) == .filledOutline {
            out.append("<path d=\"\(d(path))\" fill=\"\(paintRef)\"\(opacity)/>")
        } else {
            out.append("<path d=\"\(d(path))\" fill=\"none\" stroke=\"\(paintRef)\" stroke-width=\"\(n(CGFloat(MarkGeometry.strokeWidth(of: m))))\" stroke-linecap=\"round\" stroke-linejoin=\"round\"\(opacity)/>")
        }
        if !m.label.isEmpty {
            let size = ShapeText.fittedFontSize(m)
            let c: CGPoint
            if m.tool.isShape {
                let r = ShapeText.innerRect(m)
                c = CGPoint(x: r.midX, y: r.midY)
            } else {
                c = Connector.labelPoint(m)
                let w = CGFloat(m.label.count) * CGFloat(size) * 0.6 + 12
                out.append("<rect x=\"\(n(c.x - w / 2))\" y=\"\(n(c.y - CGFloat(size) * 0.8))\" width=\"\(n(w))\" height=\"\(n(CGFloat(size) * 1.6))\" rx=\"6\" fill=\"\(background.hexString)\"/>")
            }
            let lines = m.label.components(separatedBy: "\n")
            let lh = CGFloat(size) * 1.2
            let top = c.y - lh * CGFloat(lines.count - 1) / 2 + CGFloat(size) * 0.35
            let spans = lines.enumerated().map { j, l in
                "<tspan x=\"\(n(c.x))\" y=\"\(n(top + lh * CGFloat(j)))\">\(esc(l))</tspan>"
            }.joined()
            out.append("<text text-anchor=\"middle\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"\(n(CGFloat(size)))\" font-weight=\"500\" fill=\"\(color.hexString)\">\(spans)</text>")
        }
        return out
    }

    static func d(_ path: CGPath) -> String {
        var s: [String] = []
        path.applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: s.append("M\(n(p[0].x)) \(n(p[0].y))")
            case .addLineToPoint: s.append("L\(n(p[0].x)) \(n(p[0].y))")
            case .addQuadCurveToPoint: s.append("Q\(n(p[0].x)) \(n(p[0].y)) \(n(p[1].x)) \(n(p[1].y))")
            case .addCurveToPoint: s.append("C\(n(p[0].x)) \(n(p[0].y)) \(n(p[1].x)) \(n(p[1].y)) \(n(p[2].x)) \(n(p[2].y))")
            case .closeSubpath: s.append("Z")
            @unknown default: break
            }
        }
        return s.joined(separator: " ")
    }

    static func n(_ v: CGFloat) -> String {
        let r = (Double(v) * 100).rounded() / 100
        return r == r.rounded() ? String(Int(r)) : String(r)
    }

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Asks where to save, then writes the file.
    @MainActor
    public static func export(svg asSVG: Bool) {
        let app = AppController.shared
        guard app.state.whiteboardOn, let doc = app.activeDocument else { return }
        guard !doc.marks.isEmpty else { app.toast("The board is empty"); return }
        let ex = SettingsStore.shared.settings.extras
        let panel = NSSavePanel()
        panel.nameFieldStringValue = asSVG ? "Whiteboard.svg" : "Whiteboard.png"
        panel.allowedContentTypes = [asSVG ? .svg : .png]
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        NSApp.activate(ignoringOtherApps: true)
        panel.level = NSWindow.Level(rawValue: WindowLevels.zoom.rawValue + 1)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data: Data?
        if asSVG {
            data = svg(doc.marks, background: ex.whiteboardColor, sketch: ex.sketch)?.data(using: .utf8)
        } else {
            data = png(doc.marks, background: ex.whiteboardColor, sketch: ex.sketch)
        }
        do {
            guard let data else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: url)
            app.toast("Board saved as \(url.lastPathComponent)")
        } catch {
            app.toast("Couldn't save the board")
        }
        app.updateInputMode(force: true)
    }
}
