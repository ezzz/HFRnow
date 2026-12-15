import HFRStorage
@testable import SwiftHFR
import Testing

/// LOT-140: Réglages › Notifications MP, legacy's one switch (`AppSettingsView.swift:114, 527-531` @ 87fe0d1c).
@MainActor
struct MPNotificationSettingsModelTests {
    @Test("The badge switch reads its stored value, on when absent, and writes it under mp_badge_enabled")
    func readsAndWrites() {
        let store = InMemorySettingsStore()
        let model = MPNotificationSettingsModel(store: store)
        #expect(model.badgeEnabled)
        #expect(store.rawValue(forKey: "mp_badge_enabled") == nil, "creating writes nothing")
        model.badgeEnabled = false
        #expect(store.rawValue(forKey: "mp_badge_enabled") == .bool(false))
        #expect(!MPNotificationSettingsModel(store: store).badgeEnabled)
    }
}
