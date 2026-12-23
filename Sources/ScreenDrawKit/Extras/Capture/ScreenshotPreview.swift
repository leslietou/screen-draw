import AppKit
import SwiftUI

/// After a copy: a small picture of the screenshot in the corner. Click it to crop, or ignore it and it goes away.
@MainActor
final class ScreenshotPreview {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(_ img: CGImage, on screen: NSScreen, crop: @escaping () -> Void) {
        let p = panel ?? make()
        panel = p
        let card = ScreenshotPreviewCard(image: img, onHover: { [weak self] inside in
            // Reaching for it stops the clock.
            if inside { self?.hideWork?.cancel() } else { self?.scheduleHide() }
        }, crop: { [weak self] in
            self?.hide(animated: false)
            crop()
        })
        let host = FirstClickHostingView(rootView: card)
        p.contentView = host
        let size = host.fittingSize
        let area = screen.visibleFrame
        let end = CGRect(x: area.maxX - size.width - 20, y: area.minY + 20, width: size.width, height: size.height)
        p.setFrame(Motion.reduced ? end : end.offsetBy(dx: 0, dy: -12), display: true)
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { c in
            c.duration = Motion.previewIn
            c.timingFunction = Motion.easeOut
            p.animator().alphaValue = 1
            p.animator().setFrame(end, display: true)
        }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: "Screenshot copied", .priority: NSAccessibilityPriorityLevel.high.rawValue])
        scheduleHide()
    }

    private func scheduleHide() {
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.hide(animated: true) } }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Motion.previewHold, execute: w)
    }

    private func hide(animated: Bool) {
        hideWork?.cancel()
        hideWork = nil
        guard let p = panel else { return }
        // Each preview gets its own panel, so a new one is never hidden by the last one's fade.
        panel = nil
        guard animated else { p.orderOut(nil); return }
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = Motion.toastOut
            p.animator().alphaValue = 0
        }, completionHandler: { MainActor.assumeIsolated { p.orderOut(nil) } })
    }

    private func make() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = WindowLevels.screenshot
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        p.animationBehavior = .none
        return p
    }
}

struct ScreenshotPreviewCard: View {
    let image: CGImage
    var onHover: (Bool) -> Void = { _ in }
    let crop: () -> Void
    @State var hover = false

    /// The picture fits this box, so a wide or tall display still gives a small card.
    private var size: CGSize {
        let k = min(224 / CGFloat(image.width), 160 / CGFloat(image.height))
        return CGSize(width: CGFloat(image.width) * k, height: CGFloat(image.height) * k)
    }

    var body: some View {
        Button(action: crop) {
            VStack(spacing: 8) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
                HStack {
                    Text("Copied").foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    HStack(spacing: 5) { Image(systemName: "crop"); Text("Crop") }
                        .fixedSize()
                        .foregroundStyle(hover ? Color.black : Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(hover ? 1 : 0.16)))
                }
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 4)
                .frame(width: max(size.width, 150))
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.12)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hover = $0; onHover($0) }
        .accessibilityLabel("Screenshot copied. Crop it")
    }
}
