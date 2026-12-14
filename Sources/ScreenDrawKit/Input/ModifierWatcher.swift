import AppKit

/// Watches Fn, Caps Lock and the other modifiers without any permission.
/// Reads the hardware modifier state on a timer that runs only while annotation is on.
@MainActor
public final class ModifierWatcher {
    public private(set) var flags: NSEvent.ModifierFlags = []
    public var onChange: ((NSEvent.ModifierFlags) -> Void)?
    private var timer: Timer?

    public init() {}

    public var fn: Bool { flags.contains(.function) }
    public var capsLock: Bool { flags.contains(.capsLock) }
    public var control: Bool { flags.contains(.control) }

    public func start() {
        guard timer == nil else { return }
        poll()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        t.tolerance = 0.005
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Also fed by `flagsChanged` events when the canvas has the keyboard, for zero lag.
    public func update(_ new: NSEvent.ModifierFlags) {
        let relevant: NSEvent.ModifierFlags = [.function, .capsLock, .control, .shift, .option, .command]
        let f = new.intersection(relevant)
        guard f != flags else { return }
        flags = f
        onChange?(f)
    }

    private func poll() { update(NSEvent.modifierFlags) }
}
