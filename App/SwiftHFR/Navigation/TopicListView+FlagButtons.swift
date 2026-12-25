import HFRModels
import SwiftUI

/// What a row's flag swipe and VoiceOver actions show, read from the list's model when the list builds its rows (#1510): a row
/// holds values, not the model's sets, so a change to another row (a « Lu », a removal in flight) leaves its body alone.
struct TopicRowFlagState: Equatable {
    var canRemove = false
    var isRemoving = false
    var canToggleSuper = false
    var isSuper = false

    /// The super-favourite entry's label and icon, which follow the row's state (`Favorites.swift:1154-1157` @ 87fe0d1c).
    var superTitle: String { isSuper ? "Retirer super favori" : "Super favori" }
    var superSymbol: String { isSuper ? "star.slash" : "star" }
}

extension TopicListModel {
    /// The flag state of `topic`'s swipe, menu and VoiceOver actions.
    func flagState(_ topic: TopicSummary) -> TopicRowFlagState {
        TopicRowFlagState(
            canRemove: canRemoveFlag(topic), isRemoving: isRemovingFlag(topic), canToggleSuper: canToggleSuperFavorite(topic),
            isSuper: isSuperFavorite(topic)
        )
    }
}

/// The flag buttons of a row (#869): its trailing swipe, VoiceOver actions and menu entries; apart so the views stay under their
/// length limit. The buttons draw from a `TopicRowFlagState`; every action goes to the model.
@MainActor
struct TopicFlagButtons {
    let model: TopicListModel

    /// The name of the removal, in the swipe, the menu and VoiceOver (`Favorites.swift:1164, 1206`, `MainWindow.swift:654, 766` @
    /// 87fe0d1c).
    nonisolated static let removeTitle = "Supprimer"

    /// The trailing swipe's one button, legacy's: « Supprimer », « Suppression... » and disabled while it runs, shown only when the
    /// row has a flag to remove (`MainWindow.swift:761-770`, `Favorites.swift:1198-1211` @ 87fe0d1c). No « Ajouter aux favoris », no
    /// super favourite: legacy has neither in a swipe (the super favourite is in the Favoris row menu, `Favorites.swift:1150-1158`).
    nonisolated static func swipeTitle(_ state: TopicRowFlagState) -> String {
        state.isRemoving ? "Suppression..." : removeTitle
    }

    /// The trailing swipe: the removal button when the row can be removed, nothing else.
    @ViewBuilder
    func swipe(_ topic: TopicSummary, _ state: TopicRowFlagState) -> some View {
        if state.canRemove {
            Button(role: .destructive) {
                Task { await model.removeFlag(topic) }
            } label: {
                Label(Self.swipeTitle(state), systemImage: state.isRemoving ? "hourglass" : "trash")
            }
            .destructiveMenuItem()
            .disabled(state.isRemoving)
        }
    }

    /// The swipes for VoiceOver (a swipe is not reachable there; HIG › Context menus, #866 note on #869).
    @ViewBuilder
    func voiceOver(_ topic: TopicSummary, _ state: TopicRowFlagState) -> some View {
        if state.canRemove, !state.isRemoving {
            Button(Self.removeTitle) { Task { await model.removeFlag(topic) } }
        }
        if state.canToggleSuper {
            Button(state.superTitle) { Task { await model.toggleSuperFavorite(topic) } }
        }
    }

    /// The context menu entries, legacy's (`Favorites.swift:1150-1167`, `MainWindow.swift:651-656` @ 87fe0d1c): the super favourite in
    /// Favoris only, then « Supprimer », disabled while it runs. Read when the menu is built, which is when it opens
    /// (`TopicListRowMenu`).
    @ViewBuilder
    func menu(_ topic: TopicSummary) -> some View {
        let state = model.flagState(topic)
        if state.canToggleSuper {
            Button(state.superTitle, systemImage: state.superSymbol) { Task { await model.toggleSuperFavorite(topic) } }
        }
        if state.canRemove {
            Button(Self.removeTitle, systemImage: "trash", role: .destructive) { Task { await model.removeFlag(topic) } }
                // Red icon as well as label, in the row menu (#897).
                .destructiveMenuItem()
                .disabled(state.isRemoving)
        }
    }
}

/// The alert of a failed row action, legacy's: « Action impossible », why, « OK » (`Favorites.swift:906-920`,
/// `MainWindow.swift:939-953` @ 87fe0d1c, #2033).
struct RowActionFailureAlert: ViewModifier {
    let model: TopicListModel

    func body(content: Content) -> some View {
        content.alert(
            AlertTitles.actionFailed,
            isPresented: Binding(get: { model.actionFailure != nil }, set: { if !$0 { model.actionFailure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionFailure ?? "")
        }
    }
}
