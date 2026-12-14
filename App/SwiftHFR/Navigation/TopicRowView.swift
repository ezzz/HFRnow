import HFRModels
import SwiftUI

/// One topic row: legacy's row (pin and lock before the title, unread-pages pill, "⚑ lue / total" and "dernier posteur - date").
/// Pure display.
struct TopicRowView: View {
    let topic: TopicSummary
    var isSuperFavorite = false
    var markedRead = false
    var showsFlag = true
    /// The flag colour is drawn as a row tint (`TopicListView.rowTint`).
    var flagIsTinted = false
    /// The time relative dates are told against; nil reads the clock when the row is drawn (`LegacyTopicRowView.now`, #1510).
    var now: Date?

    var body: some View {
        countingBuild(
            LegacyTopicRowView(
                topic: topic, isSuperFavorite: isSuperFavorite, flagIsTinted: flagIsTinted, markedRead: markedRead, showsFlag: showsFlag,
                now: now
            )
        )
    }
}
