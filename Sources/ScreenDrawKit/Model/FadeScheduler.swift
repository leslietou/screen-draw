import Foundation

/// One timer for the next fade. Marks fade together a set time after the last drawing.
@MainActor
public final class FadeScheduler {
    public var onFire: (() -> Void)?
    private var timer: Timer?
    public private(set) var paused = false

    public init() {}

    public func schedule(at date: Date) {
        timer?.invalidate()
        guard !paused else { return }
        let t = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.onFire?() }
        }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func cancel() {
        timer?.invalidate()
        timer = nil
    }

    /// While a stroke is in progress nothing fades.
    public func pause(_ on: Bool) {
        paused = on
        if on { cancel() }
    }
}
