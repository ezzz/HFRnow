import HFRStorage
import Observation

// Port of HFRswift/Swift/AppSettingsView.swift (AppSettingsView.notificationsSection, `:114, 527-531`) @ 87fe0d1c. Differences:
// none; the interval, the last check, the « Notifications » switch and the alerts against iOS's settings went with #1903.
/// Réglages › Notifications MP (LOT-140): legacy's one switch, « Badge messages non lus ».
@MainActor
@Observable
final class MPNotificationSettingsModel {
    /// "Badge messages non lus" (`mp_badge_enabled`, legacy default on).
    var badgeEnabled: Bool {
        didSet { if badgeEnabled != oldValue { store.set(badgeEnabled, for: SettingKey.privateMessageBadge) } }
    }

    @ObservationIgnored private let store: any SettingsStore

    /// Reads the value from `store`; nothing is written until it changes.
    init(store: any SettingsStore) {
        self.store = store
        badgeEnabled = store.value(for: SettingKey.privateMessageBadge)
    }
}
