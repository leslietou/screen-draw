import AppKit

/// Remembers the app in front when annotation starts and gives it focus back when it ends.
/// Tracks the last other app that was active, because a URL or menu click can bring Screen Draw forward first.
@MainActor
public final class FocusKeeper {
    private var lastOther: NSRunningApplication?
    private var previous: NSRunningApplication?
    private var observer: Any?
    private let me = ProcessInfo.processInfo.processIdentifier

    public init() {
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != me { lastOther = front }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, let app, app.processIdentifier != self.me else { return }
                self.lastOther = app
            }
        }
    }

    public func remember() {
        previous = lastOther
    }

    public func restore() {
        guard let app = previous, !app.isTerminated else { return }
        // Activating the app that is already in front hands the keyboard back to its window.
        if #available(macOS 14.0, *) {
            app.activate()
        } else {
            app.activate(options: [])
        }
    }
}
