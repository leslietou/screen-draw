import Foundation

/// Saves marks per display to Application Support when "keep drawings" is on.
public final class DrawingStore {
    public struct Snapshot: Codable {
        public var screens: [String: [Mark]] = [:]
        public var sizes: [String: [Double]] = [:]
        public var boards: [String: [Mark]] = [:]
        public init() {}
    }

    private let url: URL
    private var pending: DispatchWorkItem?

    public init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ScreenDraw", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appendingPathComponent("drawings.json")
    }

    /// Reads saved marks. A file that fails to decode is moved aside and treated as empty.
    public func load() -> (Snapshot, failed: Bool) {
        guard let data = try? Data(contentsOf: url) else { return (Snapshot(), false) }
        if let snap = try? JSONDecoder().decode(Snapshot.self, from: data) { return (snap, false) }
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable.json")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: url, to: aside)
        return (Snapshot(), true)
    }

    public func save(_ snap: Snapshot, debounce: TimeInterval = 1) {
        pending?.cancel()
        let url = self.url
        let work = DispatchWorkItem {
            if let data = try? JSONEncoder().encode(snap) { try? data.write(to: url, options: .atomic) }
        }
        pending = work
        if debounce <= 0 { work.perform() } else { DispatchQueue.main.asyncAfter(deadline: .now() + debounce, execute: work) }
    }

    public func erase() {
        pending?.cancel()
        try? FileManager.default.removeItem(at: url)
    }
}
