import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (AppSettingsView.notificationsSection, :527-531) @ 87fe0d1c. Differences: none.
/// Réglages › Notifications MP (LOT-140): the badge switch, as legacy.
struct MPNotificationSettingsSection: View {
    @Bindable var model: MPNotificationSettingsModel

    var body: some View {
        ThemedSection("Notifications MP") {
            Toggle("Badge messages non lus", isOn: $model.badgeEnabled)
        }
    }
}
