import AppKit
import CoreGraphics
import SwiftUI

/// Asks for Screen Recording only when zoom or a screenshot first needs it.
/// Opens the exact System Settings pane and shows a card you drag into the list.
@MainActor
enum ScreenCapturePermission {
    static let sentence = "To magnify or capture your screen, macOS needs you to allow screen recording. Nothing is sent anywhere."
    static let paneURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!

    static var granted: Bool { CGPreflightScreenCaptureAccess() }

    /// Runs `then` when access is on. Otherwise explains, opens the setting, and returns without running.
    static func ensure(_ then: @escaping () -> Void) {
        if granted { then(); return }
        setup(true)
        let alert = NSAlert()
        alert.messageText = "Allow screen recording"
        alert.informativeText = sentence + "\n\nScreen Draw will open the right page in System Settings and show you what to drag."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.level = NSWindow.Level(rawValue: WindowLevels.zoom.rawValue + 1)
        guard alert.runModal() == .alertFirstButtonReturn else { setup(false); return }
        SettingsStore.shared.settings.extras.captureAsked = true
        NSWorkspace.shared.open(paneURL)
        PermissionCard.shared.show()
    }

    /// While setting up, clicks go to the dialog and System Settings, not the drawing layer.
    static func setup(_ on: Bool) {
        AppState.shared.permissionSetup = on
        AppController.shared.updateInputMode(force: true)
    }
}

/// A small floating card that docks beside System Settings, with an arrow at the list.
/// Drag its icon into the Screen Recording list.
@MainActor
final class PermissionCard {
    static let shared = PermissionCard()
    private var panel: NSPanel?
    private var timer: Timer?
    private var opened = Date()
    private var side: Side?
    private var lastTarget: CGRect?

    enum Side { case left, right }

    func show() {
        let p = panel ?? make()
        panel = p
        opened = Date()
        side = nil
        lastTarget = nil
        render()
        // Until System Settings is found: bottom center of the screen with the pointer.
        let size = p.contentView?.fittingSize ?? .zero
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? .zero
        p.setFrame(CGRect(x: area.midX - size.width / 2, y: area.minY + 40, width: size.width, height: size.height), display: true)
        p.alphaValue = 0
        p.orderFrontRegardless()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            MainActor.assumeIsolated { PermissionCard.shared.tick() }
        }
        tick()
    }

    func close() {
        timer?.invalidate(); timer = nil
        panel?.orderOut(nil)
        ScreenCapturePermission.setup(false)
    }

    private var granted = false

    private func render() {
        guard let p = panel else { return }
        let arrow: Side? = granted ? nil : side
        p.contentView = NSHostingView(rootView: PermissionCardView(granted: granted, arrow: arrow))
    }

    private func tick() {
        guard let p = panel else { return }
        if !granted, ScreenCapturePermission.granted { granted = true; render() }
        if let target = Self.settingsWindowFrame() {
            if target != lastTarget || p.alphaValue == 0 { dock(beside: target) }
        } else if p.alphaValue == 0, Date().timeIntervalSince(opened) > 3 {
            // System Settings never showed up where we can see it. Stay at the fallback spot.
            p.alphaValue = 1
        }
        if granted, side == nil { timer?.invalidate(); timer = nil }
    }

    /// Places the card beside the window: right if there's room, else left, else inside its bottom edge.
    private func dock(beside w: CGRect) {
        guard let p = panel else { return }
        lastTarget = w
        let screen = NSScreen.screens.max { $0.frame.intersection(w).area < $1.frame.intersection(w).area } ?? NSScreen.main
        let area = screen?.visibleFrame ?? w
        let gap: CGFloat = 10
        // Measure with the arrow showing, so both sides get the same size.
        let size = NSHostingView(rootView: PermissionCardView(granted: granted, arrow: granted ? nil : .right)).fittingSize
        let new: Side?
        if w.maxX + gap + size.width <= area.maxX { new = .right }
        else if w.minX - gap - size.width >= area.minX { new = .left }
        else { new = nil }
        if new != side || granted { side = new; render() }
        var x: CGFloat, y: CGFloat
        switch new {
        case .right: x = w.maxX + gap; y = w.midY + 40 - size.height / 2
        case .left: x = w.minX - gap - size.width; y = w.midY + 40 - size.height / 2
        case nil: x = w.midX - size.width / 2; y = w.minY + 24
        }
        x = min(max(x, area.minX + 8), area.maxX - size.width - 8)
        y = min(max(y, area.minY + 8), area.maxY - size.height - 8)
        let frame = CGRect(x: x, y: y, width: size.width, height: size.height)
        if p.alphaValue == 0 {
            p.setFrame(frame, display: true)
            NSAnimationContext.runAnimationGroup { c in c.duration = 0.2; p.animator().alphaValue = 1 }
        } else {
            p.setFrame(frame, display: true, animate: false)
        }
    }

    /// System Settings' main window in Cocoa screen coordinates. Window positions need no permission.
    static func settingsWindowFrame() -> CGRect? {
        let ids: Set<String> = ["com.apple.systempreferences", "com.apple.Settings"]
        let pids = Set(NSWorkspace.shared.runningApplications.filter { ids.contains($0.bundleIdentifier ?? "") }.map { $0.processIdentifier })
        guard !pids.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let frames: [CGRect] = list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let b = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let w = b["Width"], let h = b["Height"], w > 300, h > 200
            else { return nil }
            // Quartz puts the origin at the top left of the main screen; Cocoa at the bottom left.
            return CGRect(x: b["X"] ?? 0, y: primaryHeight - (b["Y"] ?? 0) - h, width: w, height: h)
        }
        return frames.max { $0.area < $1.area }
    }

    /// macOS often only applies Screen Recording after the app restarts.
    static func reopen() {
        let path = Bundle.main.bundleURL.path
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }

    private func make() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        // Above the drawing layer, so the icon can be dragged while you're annotating.
        p.level = WindowLevels.toolbar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.isMovableByWindowBackground = true
        return p
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }
}

/// Points at System Settings and nudges toward it.
struct PermissionArrow: View {
    let pointsLeft: Bool
    @State private var nudge = false

    var body: some View {
        Image(systemName: pointsLeft ? "arrow.left" : "arrow.right")
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(Color.accentColor)
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            .offset(x: nudge ? (pointsLeft ? -8 : 8) : 0)
            .frame(width: 44)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { nudge = true }
            }
            .accessibilityHidden(true)
    }
}

struct PermissionCardView: View {
    let granted: Bool
    var arrow: PermissionCard.Side? = nil

    var body: some View {
        HStack(spacing: 4) {
            if arrow == .right { PermissionArrow(pointsLeft: true) }
            card
            if arrow == .left { PermissionArrow(pointsLeft: false) }
        }
        .padding(12)
        .fixedSize()
    }

    private var card: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 56, height: 56)
                .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
                .help("Drag into the Screen Recording list")
            VStack(alignment: .leading, spacing: 4) {
                if granted {
                    Text("Screen recording is on").font(.system(size: 13, weight: .semibold))
                    Text("Reopen Screen Draw so macOS applies it.").font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    Text("Drag this icon into the list").font(.system(size: 13, weight: .semibold))
                    Text("Then turn Screen Draw on. If it's already listed, just turn it on.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Button("Reopen Screen Draw") { PermissionCard.reopen() }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                    Button("Close") { PermissionCard.shared.close() }
                        .controlSize(.small)
                }
                .padding(.top, 4)
            }
            .frame(width: 250, alignment: .leading)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
    }
}
