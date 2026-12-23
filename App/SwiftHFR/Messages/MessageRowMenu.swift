import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MPListView.swift (MPRowView `extraContextMenu`, :795-827) and Common.swift (:3692-3698) @ 87fe0d1c.
/// The menu of a conversation row, in legacy order: the quick actions, a divider, "Marquer non lu" on a read row, "Supprimer". A view
/// of its own, so the model is read when the menu opens and not for every row the list draws (#1510).
struct MessageRowMenu: View {
    let thread: PrivateMessageThread
    let model: MessageListModel
    let actions: TopicListRowActions

    var body: some View {
        TopicRowMenu(topic: thread.summary, context: .privateMessages, open: { [model, thread] _, opening in
            model.open(thread, at: opening)
        }, askPage: { [actions] topic in actions.askPage(topic) })
        if model.offersDelete(thread) {
            Divider()
            if model.offersMarkUnread(thread) {
                Button("Marquer non lu", systemImage: "envelope.badge") { Task { await model.markUnread(thread) } }
                    .disabled(model.isProcessing(thread))
            }
            Button(AlertVerbs.deleteConversation, systemImage: "trash", role: .destructive) { model.askToDelete(thread) }
                .destructiveMenuItem()
                .disabled(model.isProcessing(thread))
        }
    }
}

/// The question before a conversation is deleted and the failure of a row's action (legacy `MPListView.swift:713-731` @ 87fe0d1c).
struct MessageRowActionAlerts: ViewModifier {
    let model: MessageListModel

    func body(content: Content) -> some View {
        content
            // The item is handed to the button: the pending one is cleared before the action runs.
            .alert(
                AlertTitles.deleteConversationQuestion,
                isPresented: Binding(get: { model.pendingDeletion != nil }, set: { if !$0 { model.pendingDeletion = nil } }),
                presenting: model.pendingDeletion
            ) { thread in
                Button(AlertVerbs.cancel, role: .cancel) {}
                Button(AlertVerbs.deleteConversation, role: .destructive) { Task { await model.delete(thread) } }
            } message: { _ in
                Text("La conversation sera effacée du forum.")
            }
            .alert(
                AlertTitles.messageActionFailed,
                isPresented: Binding(get: { model.rowActionFailure != nil }, set: { if !$0 { model.rowActionFailure = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.rowActionFailure ?? "")
            }
    }
}
