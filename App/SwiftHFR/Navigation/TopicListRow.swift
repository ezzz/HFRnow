import HFRModels
import SwiftUI
import UIKit

/// The values one row of a topic list draws from (#1510), read from the list's model when the list builds: « Lu » on one row,
/// a selection or an addition in flight changes the values of the rows it concerns only. Whether SwiftUI then keeps the other
/// rows' bodies is its choice: a settled hosted `List` was seen rebuilding every visible row on any update.
struct TopicListRowState: Equatable {
    var isSuperFavorite = false
    var markedRead = false
    var showsFlag = true
    /// The flag colour is a row pill (`TopicListView.flagPills`).
    var flagPills = true
    var isSelected = false
    /// Every other row, for the table look (LOT-193).
    var isAlternate = false
    var canMarkRead = false
    var flags = TopicRowFlagState()
    /// The time the row's relative date (« il y a 3 min ») is told against: the list's load, its appearance, the window's return
    /// or the minute (`RelativeDateClock`, #1510). Part of the value, so a kept row never shows an older age than a rebuilt one.
    var now: Date?
}

extension TopicListModel {
    /// The values of the rows of `groups`, by topic id, read at once by the list's body: a row's own build then reads nothing
    /// of the model, so a change of the model reaches the rows only through these values (#1510).
    func rowStates(of groups: [TopicGroup], selection: TopicSummary?, now: Date) -> [TopicSummary.ID: TopicListRowState] {
        var states: [TopicSummary.ID: TopicListRowState] = [:]
        for group in groups where !group.isCollapsed {
            for (index, topic) in group.topics.enumerated() {
                states[topic.id] = rowState(
                    topic, isSelected: selection == topic, isAlternate: index.isMultiple(of: 2) == false, now: now
                )
            }
        }
        return states
    }

    /// The values `topic`'s row draws from.
    func rowState(_ topic: TopicSummary, isSelected: Bool, isAlternate: Bool, now: Date) -> TopicListRowState {
        TopicListRowState(
            isSuperFavorite: isSuperFavorite(topic), markedRead: isMarkedRead(topic), showsFlag: hasFlag(topic),
            flagPills: TopicListView.flagPills(for: source), isSelected: isSelected, isAlternate: isAlternate,
            canMarkRead: canMarkRead(topic), flags: flagState(topic), now: now
        )
    }
}

/// What a row menu does that the list owns: opening a page, asking for a page number (#1510). One object per list, so a row
/// holds no closure: SwiftUI cannot compare closures, so a row holding one is never equal to its last build. The list sets
/// both at each build; the menu reads them when it opens.
@MainActor
final class TopicListRowActions {
    /// Opens the topic at a page the menu names (LOT-125); nil hides those entries.
    var open: ((TopicSummary, TopicOpening) -> Void)?
    /// « Page numéro… »: asks the list for a page of this row.
    var askPage: (TopicSummary) -> Void = { _ in }
}

/// One row of a topic list with its swipes, VoiceOver actions and menu (#1510): a view of its own whose inputs are values and
/// stable references, equal while what it shows is the same. The body reads nothing of the model; its actions call it. The
/// menu is a view too, built when it opens, so no link is routed while the list draws.
struct TopicListRow: View {
    let topic: TopicSummary
    let state: TopicListRowState
    let model: TopicListModel
    /// The post filter of a favourite's menu (LOT-114); nil hides the entry.
    let filtering: FilteredPostsModel?
    let actions: TopicListRowActions

    var body: some View {
        let state = TopicListView.count(.row(topic.id), for: model, state)
        TopicRowView(
            topic: topic, isSuperFavorite: state.isSuperFavorite, markedRead: state.markedRead, showsFlag: state.showsFlag,
            flagIsTinted: state.flagPills, now: state.now
        )
        .themedRowText().listLookRow(isSelected: state.isSelected, isAlternate: state.isAlternate)
        .rowPill(
            TopicListView.rowTint(
                topic: topic, showsFlag: state.showsFlag, isSuperFavorite: state.isSuperFavorite, flagPills: state.flagPills
            ),
            isSuperFavorite: state.isSuperFavorite
        )
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if state.canMarkRead {
                Button { model.markRead(topic) } label: { Label("Lu", systemImage: "checkmark") }
            }
        }
        // #869: the favourite, then the super favourite, then legacy « Supprimer » (`TopicFlagButtons.swipe`).
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { TopicFlagButtons(model: model).swipe(topic, state.flags) }
        .accessibilityActions {
            // The swipes, for VoiceOver (a swipe is not reachable there; HIG › Context menus, #866 note on #869).
            if state.canMarkRead { Button("Lu") { model.markRead(topic) } }
            TopicFlagButtons(model: model).voiceOver(topic, state.flags)
        }
        .contextMenu { TopicListRowMenu(topic: topic, model: model, filtering: filtering, actions: actions) }
    }
}

/// Equal inputs draw the same row (`.equatable()` at the call site).
extension TopicListRow: Equatable {
    nonisolated static func == (lhs: TopicListRow, rhs: TopicListRow) -> Bool {
        lhs.topic == rhs.topic && lhs.state == rhs.state && lhs.model === rhs.model && lhs.filtering === rhs.filtering
            && lhs.actions === rhs.actions
    }
}

/// The row menu, in legacy order: the quick actions, then Lu, super favourite, Supprimer and the post filter. What cannot run
/// now is left out, not dimmed (HIG › Context menus, #1162). A view of its own (#1510): SwiftUI builds its body when the menu
/// opens, so the row's links are routed then, not for every row the list shows (measured on device: about 45 % of the main
/// thread of a return to Favoris went to routing them).
struct TopicListRowMenu: View {
    let topic: TopicSummary
    let model: TopicListModel
    let filtering: FilteredPostsModel?
    let actions: TopicListRowActions

    var body: some View {
        if let open = actions.open {
            if let opening = TopicQuickActions.firstPage(of: topic) {
                Button("Première page", systemImage: "backward.end") { open(topic, opening) }
            }
            if let opening = TopicQuickActions.lastPage(of: topic) {
                Button("Dernière page", systemImage: "forward.end") { open(topic, opening) }
            }
            if let opening = TopicQuickActions.lastReply(of: topic, in: model.source) {
                Button("Dernière réponse", systemImage: "text.append") { open(topic, opening) }
            }
            Button("Page numéro…", systemImage: "number") { actions.askPage(topic) }
        }
        if let link = TopicQuickActions.link(of: topic) {
            Button("Copier le lien", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = link.absoluteString
                AccessibilityNotification.Announcement("Lien copié").post()
            }
        }
        Divider()
        if model.canMarkRead(topic) {
            Button("Lu", systemImage: "checkmark") { model.markRead(topic) }
        }
        TopicFlagButtons(model: model).menu(topic)
        if let filtering, model.menuOffersFilter(topic, filterIsBusy: filtering.isBusy) {
            Divider()
            Button { filtering.start(opening: topic) } label: {
                Label("Filtrer les posts", systemImage: "line.3.horizontal.decrease.circle")
            }
        }
    }
}
