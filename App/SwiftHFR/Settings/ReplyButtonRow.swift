import HFRModels
import SwiftUI

/// The « Bouton + » row of Réglages: the picker and an ⓘ that shows the three choices under the row (#1062; inline since #1495).
struct ReplyButtonRow: View {
    /// The info button's accessibility label.
    static let infoLabel = "À propos du bouton +"

    @Bindable var topics: TopicsSettingsModel
    /// Starts the row with its explanation shown (hosted tests cannot tap).
    var showsExplanation = false

    var body: some View {
        SettingsInfoRow(infoLabel: Self.infoLabel, isExplained: showsExplanation) {
            Picker("Bouton +", selection: $topics.replyButton) {
                ForEach(ReplyButtonBehavior.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        } explanation: {
            ReplyButtonInfoView()
        }
    }
}
