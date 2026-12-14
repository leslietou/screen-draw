import Combine
import Foundation

/// Loads and saves `Settings`. Publishes every change so windows update live.
@MainActor
public final class SettingsStore: ObservableObject {
    public static let shared = SettingsStore()

    @Published public var settings: Settings {
        didSet { if settings != oldValue { scheduleSave() } }
    }

    private let key = "settings.v1"
    private let defaults: UserDefaults
    private var saveWork: DispatchWorkItem?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key) {
            settings = Settings.decode(data)
        } else {
            settings = Settings()
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.saveNow() }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    public func saveNow() {
        saveWork?.cancel()
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
