import AppKit

/// Follows the pointer and clicks everywhere. Mouse monitors need no permission.
/// Event driven: a still pointer costs nothing.
@MainActor
public final class PointerTracker {
    public static let shared = PointerTracker()

    public var onMove: ((NSPoint) -> Void)?
    public var onClick: ((NSPoint, _ right: Bool) -> Void)?

    private var monitors: [Any] = []
    public private(set) var isRunning = false

    private init() {}

    public var location: NSPoint { NSEvent.mouseLocation }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: moves.union(clicks), handler: { [weak self] e in
            let type = e.type
            MainActor.assumeIsolated { self?.handle(type) }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: moves.union(clicks), handler: { [weak self] e in
            let type = e.type
            MainActor.assumeIsolated { self?.handle(type) }
            return e
        }) { monitors.append(m) }
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    private func handle(_ type: NSEvent.EventType) {
        let p = NSEvent.mouseLocation
        switch type {
        case .leftMouseDown: onClick?(p, false)
        case .rightMouseDown: onClick?(p, true)
        default: onMove?(p)
        }
    }
}
