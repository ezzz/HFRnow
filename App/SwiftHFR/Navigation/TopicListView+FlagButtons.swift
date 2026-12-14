import HFRModels
import SwiftUI

/// What a row's flag swipe and VoiceOver actions show, read from the list's model when the list builds its rows (#1510): a row
/// holds values, not the model's sets, so a change to another row (a « Lu », an addition in flight) leaves its body alone.
struct TopicRowFlagState: Equatable {
    var canAdd = false
    var isAdding = false
    var canRemove = false
    var isRemoving = false
    var isFavorite = false
    var canToggleSuper = false
    var isMarkedSuper = false

    /// « Retirer des favoris » on a favourite, legacy « Supprimer » on another flag (`TopicListModel.removeFlagTitle`).
    var removeTitle: String { isFavorite ? "Retirer des favoris" : "Supprimer" }
    /// The super-favourite label that follows the row's state (`TopicListModel.superFavoriteTitle`).
    var superTitle: String { isMarkedSuper ? "Retirer des super favoris" : "Ajouter aux super favoris" }
}

extension TopicListModel {
    /// The flag state of `topic`'s swipe and VoiceOver actions.
    func flagState(_ topic: TopicSummary) -> TopicRowFlagState {
        TopicRowFlagState(
            canAdd: canAddFavorite(topic), isAdding: isAddingFavorite(topic), canRemove: canRemoveFlag(topic),
            isRemoving: isRemovingFlag(topic), isFavorite: isFavorite(topic), canToggleSuper: canToggleSuperFavorite(topic),
            isMarkedSuper: isMarkedSuperFavorite(topic)
        )
    }
}

/// The flag buttons of a row (#869): its trailing swipe, VoiceOver actions and menu entries, shared by the topic lists and the
/// search results (`ForumSearchModel.rowFlags`; no swipe there); apart so the views stay under their length limit. The swipe and VoiceOver
/// buttons draw from a `TopicRowFlagState`; every action goes to the model.
@MainActor
struct TopicFlagButtons {
    let model: TopicListModel

    /// The row menu's removal: "Supprimer", « Retirer des favoris » on a favourite (#869): "Suppression…" and disabled while the
    /// removal is in flight.
    func remove(_ topic: TopicSummary, _ state: TopicRowFlagState) -> some View {
        let removing = state.isRemoving
        // Not the super favourite's `star.circle`: this one is an HFR write the list cannot undo (#869 review).
        let icon = state.isFavorite ? "star.slash" : "trash"
        return Button(role: .destructive) {
            Task { await model.removeFlag(topic) }
        } label: {
            Label(removing ? "Suppression…" : state.removeTitle, systemImage: removing ? "hourglass" : icon)
        }
        // Red icon as well as label, in the row menu (#897).
        .destructiveMenuItem()
        .disabled(removing)
    }

    /// The trailing swipe's one button, legacy's: « Supprimer », « Suppression... » and disabled while it runs, shown only when the
    /// row has a flag to remove (`MainWindow.swift:761-770`, `Favorites.swift:1198-1211` @ 87fe0d1c). No « Ajouter aux favoris », no
    /// super favourite: legacy has neither in a swipe (the super favourite is in the Favoris row menu, `Favorites.swift:1150-1158`).
    nonisolated static func swipeTitle(_ state: TopicRowFlagState) -> String { state.isRemoving ? "Suppression..." : "Supprimer" }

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
        if state.canAdd, !state.isAdding {
            Button("Ajouter aux favoris") { Task { await model.addFavorite(topic) } }
        }
        if state.canRemove, !state.isRemoving {
            Button(state.removeTitle) { Task { await model.removeFlag(topic) } }
        }
        if state.canToggleSuper {
            Button(state.superTitle) { Task { await model.toggleSuperFavorite(topic) } }
        }
    }

    /// The VoiceOver actions, their state read from the model now (the search results).
    func voiceOver(_ topic: TopicSummary) -> some View { voiceOver(topic, model.flagState(topic)) }

    /// The context menu entries: what cannot run now is left out, not dimmed (HIG › Context menus, #1162). Read when the menu is
    /// built, which is when it opens (`TopicListRowMenu`).
    @ViewBuilder
    func menu(_ topic: TopicSummary) -> some View {
        if model.canAddFavorite(topic), !model.isAddingFavorite(topic) {
            Button("Ajouter aux favoris", systemImage: "star") { Task { await model.addFavorite(topic) } }
        }
        if model.canToggleSuperFavorite(topic) {
            Button(model.superFavoriteTitle(topic), systemImage: "star.circle") { Task { await model.toggleSuperFavorite(topic) } }
        }
        if model.menuOffersRemove(topic) { remove(topic, model.flagState(topic)) }
    }
}

/// The alert of a failed row action (removal, addition, super-favourite save), with « Réessayer » when nothing was sent.
struct RowActionFailureAlert: ViewModifier {
    let model: TopicListModel

    func body(content: Content) -> some View {
        content.alert(
            model.actionFailureTitle,
            isPresented: Binding(get: { model.actionFailure != nil }, set: { if !$0 { model.clearActionFailure() } })
        ) {
            // The row is captured here: the alert clears the model's state before a button's action runs (LOT-087).
            if let topic = model.retryableRemoval {
                Button("Réessayer") { Task { await model.removeFlag(topic) } }
                Button("Annuler", role: .cancel) {}
            } else if let topic = model.retryableAddition {
                Button("Réessayer") { Task { await model.addFavorite(topic) } }
                Button("Annuler", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: {
            Text(model.actionFailure ?? "")
        }
    }
}
