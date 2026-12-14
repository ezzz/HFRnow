import HFRStorage
@testable import SwiftHFR

/// The haptics a model played, through `HapticFeedback` like the app's `.live`.
@MainActor
final class HapticRecorder {
    var played: [HapticFeedback.Kind] = []

    func feedback(store: InMemorySettingsStore = InMemorySettingsStore()) -> HapticFeedback {
        HapticFeedback(store: store) { self.played.append($0) }
    }
}
