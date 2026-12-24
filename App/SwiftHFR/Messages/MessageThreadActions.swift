import Foundation
import HFRClient
import HFRModels
import HFRNetwork

/// Sends the delete of a private conversation: a seam over `DeletePrivateMessageFlow`, so the list is tested without HFR.
protocol MessageThreadDeleting: Sendable {
    /// Deletes `thread` from the account's list, once (`DeletePrivateMessageFlow.delete`).
    func delete(_ thread: TopicID) async throws(MPThreadDeleteError) -> MPThreadDeletion
}

/// LOT-094's flow in one account session.
struct LiveMessageThreadDeleter: MessageThreadDeleting {
    /// The current account's session.
    let session: HFRSession

    func delete(_ thread: TopicID) async throws(MPThreadDeleteError) -> MPThreadDeletion {
        try await DeletePrivateMessageFlow().delete(thread, in: session)
    }
}

/// How the delete of a conversation ended.
enum MessageThreadDeletionOutcome: Equatable, Sendable {
    /// HFR confirmed it.
    case deleted
    /// Nothing was deleted; the text says why, in French.
    case failed(String)
    /// The request may have reached HFR and its confirmation was not read: the list is reloaded, the delete never sent again.
    case unconfirmed(String)
}

// Port of HFRswift/Swift/MPListView.swift (ForumMPTopicActionService, MPTopicActionError, :51-232) @ 87fe0d1c. Differences: both
// requests go through the engine's flows (LOT-058, LOT-094: a session check first, success only on HFR's own sentence where legacy
// took any 2xx answer, no second send), and a failure says why in French.
/// What a row of the Messages list sends for the current account (#676): « Marquer non lu » and « Supprimer ».
struct MessageThreadActions: Sendable {
    /// Sends the mark unread (the reader's entry uses the same).
    let flags: TopicFlagActions
    let deleter: any MessageThreadDeleting

    /// Marks unread the conversation of a row that carries no `nonlu.php` link: legacy's URL, built from the row.
    func markUnread(_ thread: PrivateMessageThread) async -> TopicFlagOutcome {
        guard let post = thread.summary.topicID?.topic,
              let request = try? HFREndpoint.markUnread(post: post, page: Self.page(of: thread.summary)) else {
            return .failed(TopicFlagActions.reason(for: .invalidTopic))
        }
        return await flags.markUnread(link: request.url)
    }

    /// Deletes the conversation from the account's list. The other members keep it (LOT-094).
    func delete(_ thread: PrivateMessageThread) async -> MessageThreadDeletionOutcome {
        guard let topic = thread.summary.topicID else { return .failed(Self.reason(for: .invalidThread)) }
        do throws(MPThreadDeleteError) {
            _ = try await deleter.delete(topic)
            return .deleted
        } catch {
            if case .unconfirmed = error { return .unconfirmed(Self.reason(for: error)) }
            return .failed(Self.reason(for: error))
        }
    }

    /// Legacy's `pageNumber(from:)` (`MPListView.swift:211-217`): the first `page=` of the row's links, the title's first (page 1 on
    /// every captured row, `R13u1`), else the row's page, 1 at least.
    static func page(of summary: TopicSummary) -> Int {
        let links = [summary.path, summary.lastPost?.path, summary.lastPagePath].compactMap(\.self)
        return links.compactMap { page(inLink: $0) }.first ?? max(summary.currentPage ?? 1, 1)
    }

    private static func page(inLink link: String) -> Int? {
        guard let value = URLComponents(string: link)?.queryItems?.first(where: { $0.name == "page" })?.value,
              let page = Int(value), page > 0 else { return nil }
        return page
    }

    /// What the user is told for `error`: whether anything left, and what to do.
    static func reason(for error: MPThreadDeleteError) -> String {
        switch error {
        case .invalidThread:
            "MP invalide : rien n’a été envoyé."
        case .sessionNotConfirmed(let health):
            TopicFlagActions.session(health)
        case .sessionChanged:
            TopicFlagActions.session(.unconfirmed(.sessionChanged))
        case .missingToken:
            TopicFlagActions.reason(for: .missingToken)
        case .notLoggedIn:
            TopicFlagActions.reason(for: .notLoggedIn)
        case .rejected(let message):
            TopicFlagActions.reason(for: .rejected(message: message))
        case .unconfirmed:
            "Le forum n’a pas confirmé la suppression, qui a pu être faite. Vérifiez dans la liste avant de recommencer."
        case .network(let failure):
            WriteFailureText.network(failure, cancelled: "Suppression annulée")
        }
    }
}
