import HFRModels
import SwiftUI

/// The flag buttons of a row (#869): its trailing swipe, VoiceOver actions and menu entries, shared by the topic lists and the
/// search results (`ForumSearchModel.rowFlags`); apart so the views stay under their length limit.
@MainActor
struct TopicFlagButtons {
    let model: TopicListModel

    /// "Supprimer", « Retirer des favoris » on a favourite (legacy trailing swipe and menu entry, #869): "Suppression…" and
    /// disabled while the removal is in flight.
    func remove(_ topic: TopicSummary) -> some View {
        let removing = model.isRemovingFlag(topic)
        // Not the super favourite's `star.circle`: this one is an HFR write the list cannot undo (#869 review).
        let icon = model.isFavorite(topic) ? "star.slash" : "trash"
        return Button(role: .destructive) {
            Task { await model.removeFlag(topic) }
        } label: {
            Label(removing ? "Suppression…" : model.removeFlagTitle(topic), systemImage: removing ? "hourglass" : icon)
        }
        .disabled(removing)
    }

    /// « Ajouter aux favoris » (#869, option A): « Ajout… » and disabled while it is in flight.
    func add(_ topic: TopicSummary) -> some View {
        let adding = model.isAddingFavorite(topic)
        return Button {
            Task { await model.addFavorite(topic) }
        } label: {
            Label(adding ? "Ajout…" : "Ajouter aux favoris", systemImage: adding ? "hourglass" : "star")
        }
        .tint(.yellow)
        .disabled(adding)
    }

    /// « Ajouter aux / Retirer des super favoris » (#869; legacy had it in the Favoris row menu only, `Favorites.swift:1150-1158`
    /// @ 87fe0d1c).
    func superFavorite(_ topic: TopicSummary) -> some View {
        Button {
            Task { await model.toggleSuperFavorite(topic) }
        } label: {
            Label(model.superFavoriteTitle(topic), systemImage: "star.circle")
        }
        .tint(.orange)
    }

    /// The trailing swipe: the first button (at the edge) is the favourite, then the super favourite, labelled by the row's state;
    /// a followed or read row that is no favourite keeps legacy « Supprimer » last.
    @ViewBuilder
    func swipe(_ topic: TopicSummary) -> some View {
        let adds = model.canAddFavorite(topic)
        if adds { add(topic) } else if model.canRemoveFlag(topic) { remove(topic) }
        if model.canToggleSuperFavorite(topic) { superFavorite(topic) }
        if adds, model.canRemoveFlag(topic) { remove(topic) }
    }

    /// The swipes for VoiceOver (a swipe is not reachable there; HIG › Context menus, #866 note on #869).
    @ViewBuilder
    func voiceOver(_ topic: TopicSummary) -> some View {
        if model.canAddFavorite(topic), !model.isAddingFavorite(topic) {
            Button("Ajouter aux favoris") { Task { await model.addFavorite(topic) } }
        }
        if model.canRemoveFlag(topic), !model.isRemovingFlag(topic) {
            Button(model.removeFlagTitle(topic)) { Task { await model.removeFlag(topic) } }
        }
        if model.canToggleSuperFavorite(topic) {
            Button(model.superFavoriteTitle(topic)) { Task { await model.toggleSuperFavorite(topic) } }
        }
    }

    /// The context menu entries: what cannot run now is left out, not dimmed (HIG › Context menus, #1162).
    @ViewBuilder
    func menu(_ topic: TopicSummary) -> some View {
        if model.canAddFavorite(topic), !model.isAddingFavorite(topic) {
            Button("Ajouter aux favoris", systemImage: "star") { Task { await model.addFavorite(topic) } }
        }
        if model.canToggleSuperFavorite(topic) {
            Button(model.superFavoriteTitle(topic), systemImage: "star.circle") { Task { await model.toggleSuperFavorite(topic) } }
        }
        if model.menuOffersRemove(topic) { remove(topic) }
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
