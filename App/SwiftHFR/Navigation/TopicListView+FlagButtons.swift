import HFRModels
import SwiftUI

/// What a row's flag swipes and VoiceOver actions show, read from the list's model when the list builds its rows (#1510): a row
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
    /// The flag state of `topic`'s swipes and VoiceOver actions.
    func flagState(_ topic: TopicSummary) -> TopicRowFlagState {
        TopicRowFlagState(
            canAdd: canAddFavorite(topic), isAdding: isAddingFavorite(topic), canRemove: canRemoveFlag(topic),
            isRemoving: isRemovingFlag(topic), isFavorite: isFavorite(topic), canToggleSuper: canToggleSuperFavorite(topic),
            isMarkedSuper: isMarkedSuperFavorite(topic)
        )
    }
}

/// The flag buttons of a row (#869): its trailing swipe, VoiceOver actions and menu entries, shared by the topic lists and the
/// search results (`ForumSearchModel.rowFlags`); apart so the views stay under their length limit. The swipe and VoiceOver
/// buttons draw from a `TopicRowFlagState`; every action goes to the model.
@MainActor
struct TopicFlagButtons {
    let model: TopicListModel

    /// "Supprimer", « Retirer des favoris » on a favourite (legacy trailing swipe and menu entry, #869): "Suppression…" and
    /// disabled while the removal is in flight.
    func remove(_ topic: TopicSummary, _ state: TopicRowFlagState) -> some View {
        let removing = state.isRemoving
        // Not the super favourite's `star.circle`: this one is an HFR write the list cannot undo (#869 review).
        let icon = state.isFavorite ? "star.slash" : "trash"
        return Button(role: SwipeEntry.remove.role) {
            Task { await model.removeFlag(topic) }
        } label: {
            Label(removing ? "Suppression…" : state.removeTitle, systemImage: removing ? "hourglass" : icon)
        }
        // Red icon as well as label, in the row menu (#897); the swipe is red already.
        .destructiveMenuItem()
        .disabled(removing)
    }

    /// « Ajouter aux favoris » (#869, option A): « Ajout… » and disabled while it is in flight.
    func add(_ topic: TopicSummary, _ state: TopicRowFlagState) -> some View {
        let adding = state.isAdding
        return Button {
            Task { await model.addFavorite(topic) }
        } label: {
            Label(adding ? "Ajout…" : "Ajouter aux favoris", systemImage: adding ? "hourglass" : "star")
        }
        .tint(.yellow)
        .disabled(adding)
    }

    /// A button of the trailing swipe. The super favourite is not one: it stays in the menu and the VoiceOver actions (legacy had
    /// it in the Favoris row menu only, `Favorites.swift:1150-1158` @ 87fe0d1c; operator, 2026-12-06, #1691).
    enum SwipeEntry: Hashable {
        case add, remove

        /// The removal is red: it is an HFR write the list cannot undo.
        var role: ButtonRole? { self == .remove ? .destructive : nil }
    }

    /// The trailing swipe's buttons, edge first: « Ajouter aux favoris » or the removal (« Retirer des favoris » on a favourite,
    /// legacy « Supprimer » on another flag), and a followed or read row that is no favourite keeps « Supprimer » last.
    nonisolated static func swipeEntries(_ state: TopicRowFlagState) -> [SwipeEntry] {
        var entries: [SwipeEntry] = []
        if state.canAdd { entries.append(.add) } else if state.canRemove { entries.append(.remove) }
        if state.canAdd, state.canRemove { entries.append(.remove) }
        return entries
    }

    /// The trailing swipe: `swipeEntries`, drawn.
    @ViewBuilder
    func swipe(_ topic: TopicSummary, _ state: TopicRowFlagState) -> some View {
        ForEach(Self.swipeEntries(state), id: \.self) { entry in
            switch entry {
            case .add: add(topic, state)
            case .remove: remove(topic, state)
            }
        }
    }

    /// The trailing swipe, its state read from the model now (the search results).
    func swipe(_ topic: TopicSummary) -> some View { swipe(topic, model.flagState(topic)) }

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
