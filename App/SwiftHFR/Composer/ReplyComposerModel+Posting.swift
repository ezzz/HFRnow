import Foundation
import HFRClient

extension ReplyComposerModel {
    /// A new private message: the sheet shows the recipient and subject fields.
    var isNewMessage: Bool {
        if case .newPrivateMessage = target { true } else { false }
    }

    /// A new topic: the sheet shows the subject field and the sub-category picker.
    var isNewTopic: Bool {
        if case .newTopic = target { true } else { false }
    }

    /// The sheet may show the sub-category picker: a new topic, or a first post whose edit form serves the select.
    var offersSubcategories: Bool { isNewTopic || prefill?.subcategories != nil }

    /// The edit of an own message.
    var isEdit: Bool {
        if case .edit = target { true } else { false }
    }

    /// The header's title, legacy's wording @ 87fe0d1c: « Répondre » and « Édition » (`MessagesView.swift:3043-3050`), « MP à <pseudo> »
    /// or « Nouv. MP » (`:4313-4318`), « Nouv. Sujet » (`MainWindow.swift:908`). The pseudo is the one the composer was opened
    /// for, trimmed: legacy's is fixed at opening, and its recipient is not editable.
    var title: String {
        switch target {
        case .reply: return "Répondre"
        case .edit: return "Édition"
        case .newTopic: return "Nouv. Sujet"
        case .newPrivateMessage(let message):
            let pseudo = message.recipient.trimmingCharacters(in: .whitespacesAndNewlines)
            return pseudo.isEmpty ? "Nouv. MP" : "MP à \(pseudo)"
        }
    }

    /// The sheet shows a subject (a new private message, a new topic, a first post's edit) and keeps it in the draft.
    var hasSubjectField: Bool { isNewMessage || isNewTopic || prefill?.subject != nil }

    /// The text holds something to send.
    var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Send is offered (a new topic waits for its sub-category list, so HFR's default never overrides a choice):
    /// some text (and a subject for a new topic, a recipient and a subject for a new private message), the
    /// draft read, nothing running, not closed. HFR refuses an empty text (`W17a`); a blank recipient or subject is refused here
    /// and by the engine
    /// (HFR's answer to one is not captured).
    var canSend: Bool {
        guard hasText, canEdit, !picker.isLoading, poll.isSendable else { return false }
        if isNewMessage { return !Self.isBlank(recipient) && !Self.isBlank(subject) }
        // An edit changing nothing would mark the message edited and lose a leading line break HFR does not serve (`R130b`).
        if let prefill, !differsFromPrefill, picker.selected == prefill.subcategories?.preselected, poll.draft == nil { return false }
        return !hasSubjectField || !Self.isBlank(subject)
    }

    /// The fields differ from what the edit form served; always true for the other composers, which start empty.
    var differsFromPrefill: Bool {
        guard let prefill else { return true }
        return text != prefill.text || subject != Self.withinSubjectLimit(prefill.subject ?? "")
    }

    /// What `persist()` keeps as the draft: some text or subject that differs from what an edit form served.
    var keepsDraft: Bool { (hasText || !Self.isBlank(subject)) && differsFromPrefill }

    /// What the smiley picker needs: the favourites store, the account key and a fresh search (LOT-105).
    var smileyServices: SmileyPanelServices {
        services.smileyPanel(formURL: target.formURL)
    }

    /// What the image panel needs (LOT-102).
    var imageUploadServices: ImageUploadServices { services.imageUpload }
    /// The GIF panel's services (LOT-155); `isAvailable` is false in a build without a Giphy key.
    var gifServices: GifServices { services.gif }

    /// The editor accepts typing.
    var canEdit: Bool { hasRestored && !isSending && !isClosing && !isMovingDrafts && closeReason == nil }

    /// Legacy `triggerPostHaptic(success:)` (`AnswerView.swift:1530-1534` @ 87fe0d1c): a success notification and a light impact,
    /// or an error notification and a rigid impact, under « Retours haptiques » (#1705).
    private func playSendResult(success: Bool) {
        haptics.notification(success ? .success : .error)
        haptics.impact(success ? .light : .rigid)
    }

    /// One write through the poster, with the fields as they are now, and the haptics of its result (#1705).
    func post() async throws(PostingError) -> PostingResult {
        do throws(PostingError) {
            let result = try await write()
            playSendResult(success: true)
            return result
        } catch {
            playSendResult(success: false)
            throw error
        }
    }

    /// The write itself, with the fields as they are now. Recipient and subject are trimmed, as legacy Swift did
    /// (`AnswerView.swift:1474`, `MessagesView.swift:4213` @ 21173e77); a line break inside one is refused by the engine.
    private func write() async throws(PostingError) -> PostingResult {
        switch target {
        case .reply(let reply):
            return try await services.poster.reply(text, formURL: reply.formURL)
        case .newPrivateMessage(let message):
            return try await services.poster.newPrivateMessage(
                to: recipient.trimmingCharacters(in: .whitespacesAndNewlines),
                subject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
                text: text, formURL: message.formURL
            )
        case .newTopic(let topic):
            return try await services.poster.newTopic(
                subject: subject.trimmingCharacters(in: .whitespacesAndNewlines), subcategory: picker.selected,
                text: text, formURL: topic.formURL
            )
        case .edit(let edit):
            return try await services.poster.edit(
                text, subject: hasSubjectField ? subject.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                subcategory: picker.selected, poll: poll.draft, target: edit
            )
        }
    }
}
