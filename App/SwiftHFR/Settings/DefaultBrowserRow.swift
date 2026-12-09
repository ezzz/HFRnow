import SwiftUI

/// The « Navigateur par défaut » row of Réglages: the switch and an ⓘ that shows, under the row, where links open in each position
/// (#1071; inline since #1495).
struct DefaultBrowserRow: View {
    @Bindable var general: GeneralSettingsModel
    /// Starts the row with its explanation shown (hosted tests cannot tap).
    var showsExplanation = false

    var body: some View {
        SettingsInfoRow(infoLabel: DefaultBrowserMessages.infoLabel, isExplained: showsExplanation) {
            Toggle(DefaultBrowserMessages.title, isOn: $general.opensLinksInDefaultBrowser)
        } explanation: {
            SettingsInfoText(DefaultBrowserMessages.explanation)
        }
    }
}
