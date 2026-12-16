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
        let alert = NSAlert()
        alert.messageText = "Allow screen recording"
        alert.informativeText = sentence + "\n\nScreen Draw will open the right page in System Settings and show you what to drag."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.level = NSWindow.Level(rawValue: WindowLevels.zoom.rawValue + 1)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        SettingsStore.shared.settings.extras.captureAsked = true
        NSWorkspace.shared.open(paneURL)
        PermissionCard.shared.show()
    }
}

/// A small floating card beside System Settings. Drag its icon into the Screen Recording list.
@MainActor
final class PermissionCard {
    static let shared = PermissionCard()
    private var panel: NSPanel?
    private var timer: Timer?

    func show() {
        let p = panel ?? make()
        panel = p
        let host = NSHostingView(rootView: PermissionCardView(granted: ScreenCapturePermission.granted))
        p.contentView = host
        let size = host.fittingSize
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? .zero
        // Bottom center, clear of the System Settings window, which opens near the top.
        p.setFrame(CGRect(x: area.midX - size.width / 2, y: area.minY + 40, width: size.width, height: size.height), display: true)
        p.orderFrontRegardless()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { PermissionCard.shared.check() }
        }
    }

    func close() {
        timer?.invalidate(); timer = nil
        panel?.orderOut(nil)
    }

    private func check() {
        guard ScreenCapturePermission.granted, let p = panel else { return }
        timer?.invalidate(); timer = nil
        p.contentView = NSHostingView(rootView: PermissionCardView(granted: true))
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
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.isMovableByWindowBackground = true
        return p
    }
}

struct PermissionCardView: View {
    let granted: Bool

    var body: some View {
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
        .fixedSize()
    }
}
