import HFRModels
import SwiftUI

// Port of HFRswift/Swift/Common.swift (TopicListRowView, :3608-3650) and MainWindow.swift (footerLeft/footerRight, :455-504) @ 87fe0d1c.
// Differences: the date is formatted from the parsed `Date` (`TopicRowInfoLine`), the tint is drawn by `rowPill` around this view
// (GAP-026, 027; #817, #857); the pin, lock and unread-pages capsule are legacy's own under Legacy (`LegacyRowCues`, #1848), a
// theme's tokens otherwise; the footer's two sides are stacked at accessibility
// sizes (#1439; legacy keeps them side by side at every size).
/// The default topic row, as legacy draws it: no flag or star before the title, no reply count, no starter.
struct LegacyTopicRowView: View {
    let topic: TopicSummary
    /// A super favourite of the account: its tint is drawn around the row; VoiceOver says it.
    var isSuperFavorite = false
    /// The row's flag colour is drawn as a tint around it (`TopicListView.rowTint`): VoiceOver says the flag.
    var flagIsTinted = false
    var markedRead = false
    var showsFlag = true
    /// The time the last post's date is told against (« il y a 3 min »); nil reads the clock when the row is drawn. A list passes
    /// its load's time, so a row kept by SwiftUI and one drawn again agree (#1510).
    var now: Date?
    @Environment(\.listDensity) private var density

    /// What the dense row's marks said and this row shows by weight or tint only (colour is never the only cue).
    private var spokenState: String {
        [
            TopicRowCues.announcesUnread(topic, markedRead: markedRead) ? "Non lu" : nil, isSuperFavorite ? "Super favori" : nil,
            flagIsTinted && showsFlag ? TopicRowCues.flagLabel(topic.flag) : nil
        ].compactMap { $0 }.joined(separator: ", ")
    }

    /// Bold means never visited, as legacy (`isVisited`, `Favorites.swift:1091-1094`, `titleWeight: isVisited ? .regular : .semibold`
    /// @ 87fe0d1c; operator, #1677): an unread row and a row whose read state the page does not give are bold, a read one or one
    /// marked read in the app is not, nor a favourite with no flag link (`Favorite.m:166-172`: `isViewed = YES`). It is the weight
    /// only: « Non lu » follows `TopicRowCues.announcesUnread`, which follows this rule too (#1827). An opened row is marked read
    /// (`markOpened`, #1711).
    nonisolated static func titleWeight(for topic: TopicSummary, markedRead: Bool) -> Font.Weight {
        let noFlagLink = topic.readState == .unknown && topic.flagPath == nil
        return topic.readState == .read || markedRead || noFlagLink ? .regular : .semibold
    }

    /// The row is drawn bold: what « Lu » and opening the row clear (#1711).
    nonisolated static func isBold(_ topic: TopicSummary, markedRead: Bool) -> Bool {
        titleWeight(for: topic, markedRead: markedRead) == .semibold
    }

    var body: some View {
        // The shared title + info line row (#1551). The pin and lock stay before the title at every size (`stacksLead: false`), the
        // title keeps its fixed two lines (`titleLines`: a density difference awaiting the operator, #1551).
        TitledInfoRow(
            title: topic.displayTitle, titleWeight: Self.titleWeight(for: topic, markedRead: markedRead), titleLines: 2,
            info: RowInfo(
                leading: TopicRowInfoLine.leading(topic, showsFlag: showsFlag),
                leadingSpoken: TopicRowInfoLine.spokenLeading(topic, showsFlag: showsFlag), leadingRole: .counter,
                trailing: TopicRowInfoLine.trailing(topic, now: now ?? .now)
            ),
            stacksLead: false,
            lead: {
                if topic.isSticky { PinnedTopicIcon() }
                if topic.isClosed {
                    Image(systemName: "lock.fill").legacyMarkFont().foregroundStyle(.secondary).accessibilityLabel("Fermé")
                }
            },
            badge: {
                if let pages = TopicRowCues.unreadBadge(topic, showsFlag: showsFlag, markedRead: markedRead) {
                    UnreadPagesCapsule(text: "\(pages)", isVisited: Self.titleWeight(for: topic, markedRead: markedRead) == .regular)
                        .accessibilityLabel(TopicRowCues.unreadPagesLabel(pages))
                }
            }
        )
        .accessibilityElement(children: .combine)
        .accessibilityValue(spokenState)
        // Kept for a row hosted without the list's `densityRowInsets()`; the list's call site overrides it.
        .listRowInsets(density.rowInsets)
    }
}
