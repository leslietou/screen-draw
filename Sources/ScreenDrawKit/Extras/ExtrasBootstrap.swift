import Foundation

/// Wires Part 2 features into the core. Part 1 leaves this empty.
@MainActor
enum ExtrasBootstrap {
    static func install() {}
}

import SwiftUI

/// The Extras settings tab. Empty until Part 2.
enum ExtrasTab {
    @ViewBuilder @MainActor
    static func view(store: SettingsStore) -> some View {
        EmptyView()
    }
}
