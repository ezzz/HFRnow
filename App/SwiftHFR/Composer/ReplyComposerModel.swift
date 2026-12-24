import Foundation
import HFRClient
import HFRModels
import HFRStorage
import Observation

// Port of HFRswift/Swift/AnswerView.swift (AnswerView.postMessage, ComposerDraftPersistence) and HFRswift/Swift/ReplyService.swift
// (ForumReplyPostingService) @ 2440d79; the send's result and `replaceComposerDraft` are `AnswerView.swift:1463-1526` and
// `MessagesView.swift:4365-4381` @ 87fe0d1c (#2032). Differences: draft per topic and account, autosaved, instead of one global draft
// (GAP-092, UXD).
/// State of the composer sheet: a reply (LOT-084), a new private message (LOT-128, with a recipient and a subject), a new topic
/// (LOT-089, with a subject and a sub-category read from the form) or the edit of an own message (LOT-088, opened on what its
/// edit form serves); the text, its draft, sending and the outcome.
///
/// The draft is the target's (`ComposerTarget.draftContext`) for the current account. It is restored when the sheet opens,
/// saved while typing (debounced, through the same `persist` as every other save, LESSONS 48), kept or discarded on
/// close as the user chooses, and discarded only after HFR confirmed the reply. Any other outcome keeps the text and
/// shows legacy's sentence in a toast; the app never sends it again by itself.
@MainActor
@Observable
final class ReplyComposerModel: Identifiable {
    /// Why the sheet closes; the reader reacts to it.
    enum CloseReason: Equatable, Sendable {
        /// HFR confirmed the reply; the draft is gone.
        case sent(PostingResult)
        /// Closed with the text kept as the topic's draft.
        case keptDraft
        /// Closed on an emptied text: the draft was removed; or a new private message, which keeps none (#2034).
        case discardedDraft
        /// Closed while the draft store refused the write: the text was not kept.
        case closedWithoutSaving
    }

    /// What is written: a reply to a topic, a new private message, a new topic or an edit.
    let target: ComposerTarget
    /// The text being written.
    private(set) var text = ""
    /// The editor's text with an insertion the composer refused, until the editor takes the real one back (`editorText`, #437).
    var refused: RefusedInsertion?
    /// Recipient of a new private message: the link's `dest`, trimmed, read-only as legacy's (`AnswerView.swift:826-831` @ 87fe0d1c,
    /// #2034); empty for a reply.
    let recipient: String
    /// Subject of a new private message, a new topic or a first post; empty for a reply.
    private(set) var subject = ""
    /// The stored draft is being read; the editor waits for it, so typing never races the restore.
    private(set) var isRestoring = false
    /// A reply is being sent.
    private(set) var isSending = false
    /// Legacy's toast over the composer: « Hooray » or why the send failed; nil when none is shown.
    private(set) var toast: ResultToastState?
    /// Hides the toast after legacy's 1.6 s, never under VoiceOver.
    let toastTimer = ConfirmationAutoDismiss()
    /// The draft could not be read or written; the text on screen is still there.
    private(set) var draftWarning: String?
    /// Undecodable drafts were set aside by the store (#1182): said in the first sheet that opens, for as long as it is open.
    /// Not a failure: a working save does not clear it.
    private(set) var draftsNotice: String?
    /// Replies set aside in this topic (LOT-101), newest first; empty for every other composer. Read when the sheet opens and
    /// after each change made here.
    var archivedDrafts: [ArchivedDraft] = []
    /// Where the text on screen came from, which labels it when it is set aside (LOT-101).
    var draftSource = ArchivedDraftSource.quickReply
    /// The archived draft now in the editor: removed from the archive once HFR confirms the reply (legacy `selectedDraft`).
    var pickedArchivedID: UUID?
    /// An archive operation is writing: the text must not change under it.
    var isMovingDrafts = false
    /// Set once the sheet must close.
    private(set) var closeReason: CloseReason?
    /// What "Annuler" and "Rétablir" go back to (#653); the text the sheet opened with is no step.
    private(set) var history = ComposerHistory()

    /// Unique per sheet.
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }

    let services: ComposerServices
    private let autosaveDelay: Duration
    /// What the sheet opens with besides the draft (LOT-086); its text replaces the restored one (`replaceDraft`, #2032). Only a
    /// reply takes one.
    private let initialQuote: ReplyQuote?
    /// Where the draft on disk came from, which labels it when a quote or a forum reply takes its place.
    private let previousSource: ArchivedDraftSource
    /// What the edit form serves (LOT-088): the sheet opens on it when no draft is stored, and a text equal to it is no draft.
    let prefill: EditPrefill?
    private(set) var hasRestored = false
    /// A close was asked and is writing the draft; typing would schedule a save that outlives the choice.
    private(set) var isClosing = false
    private var autosave: Task<Void, Never>?

    /// A composer for `target`; nothing is read before `start()`. `autosaveDelay` debounces draft writes (LOT-063: every
    /// save rewrites the file).
    init(
        composing target: ComposerTarget, services: ComposerServices, autosaveDelay: Duration = .seconds(1), quote: ReplyQuote? = nil,
        previousSource: ArchivedDraftSource = .quickReply
    ) {
        self.target = target
        self.services = services.withFreshSmileyMemos()
        self.autosaveDelay = autosaveDelay
        if case .reply = target { initialQuote = quote } else { initialQuote = nil }
        self.previousSource = previousSource
        prefill = nil
        recipient = if case .newPrivateMessage(let message) = target {
            message.recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            ""
        }
        if let initialQuote { draftSource = initialQuote.source }
    }

    /// A reply composer for `target`.
    convenience init(
        target: ReplyTarget, services: ComposerServices, autosaveDelay: Duration = .seconds(1), quote: ReplyQuote? = nil
    ) {
        self.init(composing: .reply(target), services: services, autosaveDelay: autosaveDelay, quote: quote)
    }

    /// The composer of an own message, opened on what its edit form served.
    init(editing target: EditTarget, prefill: EditPrefill, services: ComposerServices, autosaveDelay: Duration = .seconds(1)) {
        self.target = .edit(target)
        self.services = services
        self.autosaveDelay = autosaveDelay
        self.prefill = prefill
        initialQuote = nil
        previousSource = .quickReply
        recipient = ""
        if let options = prefill.subcategories { picker.apply(options) }
        poll.apply(offers: prefill.offersPoll)
    }

    /// The form's sub-category select (LOT-089, a first post's edit form, LOT-088): options, choice, loading and warning.
    var picker = NewTopicSubcategories()
    /// The poll the message adds (LOT-100) and whether the form allows one.
    var poll = ComposerPoll()

    /// Reads the topic's draft once; the editor shows it.
    func start() async {
        guard !hasRestored, !isRestoring else { return }
        guard let context = target.draftContext else { return hasRestored = true } // a new private message starts empty
        isRestoring = true
        let drafts = services.drafts
        let account = services.account
        // A legacy draft the import left for this topic becomes its draft first (LOT-158): the reader's own call may not have
        // ended yet when the sheet opens.
        if case .reply(let reply) = target, let legacyDrafts = services.legacyDrafts { await legacyDrafts.resolve(reply.topic) }
        let draft = await drafts.draft(for: context, account: account)
        await refreshArchivedDrafts()
        if let failure = await drafts.loadFailure() {
            draftWarning = Self.draftWarning(for: failure)
        // The store set an undecodable file, or unreadable entries, aside (`.corrupt`): said once, by the first sheet (#1182, #1183).
        } else if await drafts.takeRecoveredCorruptDataNotice() { draftsNotice = Self.draftsSetAsideNotice }
        // A draft of an edit holding only a subject has no text: the message's own one still stands.
        text = draft.map(\.text).flatMap { $0.isEmpty ? nil : $0 } ?? prefill?.text ?? ""
        if hasSubjectField { subject = Self.withinSubjectLimit(draft?.subject ?? prefill?.subject ?? "") }
        // A quote and the forum's own reply take the draft's place; the quick reply opens the draft as it is (#2032).
        if let quote = initialQuote, quote.source != .quickReply { await replaceDraft(with: quote.text, labelled: previousSource) }
        isRestoring = false
        hasRestored = true
        history.reset()
    }

    /// The user chose a sub-category of the form's list.
    func select(subcategory value: String) {
        guard offersSubcategories, canEdit else { return }
        _ = picker.select(value)
    }

    /// The user typed, or an insertion edited the text: one step of the history (#653), the draft saved after a pause. Undo and
    /// redo pass the history they moved in (`steps`) instead of recording a step.
    func update(text newText: String, history steps: ComposerHistory? = nil) {
        guard canEdit, newText != text else { return }
        if let steps { history = steps } else { history.record(text) }
        text = newText
        didEdit()
    }

    /// Shows the draft warning for a failed archive write (LOT-101); the text on screen stays.
    func reportDraftFailure(_ error: any Error) {
        draftWarning = Self.draftWarning(for: error)
    }

    /// Puts `newText` in the editor without the typing rules (a picked archived draft, LOT-101); the caller saves it. The swap
    /// is one step of the history, as legacy's `useDraft` and `archiveAndClearCurrentDraft` (`AnswerView.swift:711-712`,
    /// `:734-735` @ 87fe0d1c): "Annuler" brings the whole replaced text back.
    func replaceText(with newText: String) {
        if newText != text { history.record(text) }
        text = newText
    }

    /// The user edited the subject of a new private message: saved with the text.
    func update(subject newSubject: String) {
        guard hasSubjectField, canEdit, newSubject != subject else { return }
        subject = newSubject
        didEdit()
    }

    private func didEdit() {
        scheduleAutosave()
    }

    /// The haptics of a send's result (#1705); a test records them through `HapticFeedback`'s `perform`.
    @ObservationIgnored var haptics = HapticFeedback.live

    /// Legacy's toast after a confirmed send (`AnswerView.swift:1495` @ 87fe0d1c).
    static let sentToast = "Hooray"
    /// How long it shows before the composer closes (`AnswerView.swift:1496`).
    static let successDelay: Duration = .milliseconds(800)
    /// That wait, replaceable in tests so no real second passes.
    @ObservationIgnored var successWait: @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }

    /// Shows legacy's toast (`presentToast`, `AnswerView.swift:1643-1651` @ 87fe0d1c); a tap or 1.6 s hide it.
    func showToast(_ text: String, isSuccess: Bool) {
        toast = ResultToastState(text: text, isSuccess: isSuccess)
        toastTimer.arm(delay: ResultToastState.delay) { [weak self] in self?.clearToast() }
    }

    /// Hides the toast.
    func clearToast() {
        toast = nil
        toastTimer.cancel()
    }

    /// Sends the reply or the new private message. Characters HFR would cut the message at are refused first (Q-3), in
    /// every field, with nothing requested.
    func send() async {
        guard canSend else { return }
        let refused = Self.unsupportedCharacters(in: hasSubjectField ? recipient + subject + text : text)
        guard refused.isEmpty else {
            showToast(ComposerMessages.unsupported(refused), isSuccess: false)
            return
        }
        isSending = true
        // The exact text sent is on disk before the request leaves: a crash or an unconfirmed answer never loses it. A
        // failed write does not stop the send; the warning stays on screen.
        _ = await saveNow()
        do throws(PostingError) {
            let sent = text
            let result = try await post()
            // The reply is posted: the selection it quotes is released, only on HFR's confirmation (LOT-086), and the sheet
            // closes even if the draft cannot be deleted (spec, edge cases).
            if let release = initialQuote?.release { await services.quoting?.release(release, postedText: sent) }
            _ = await discardDraft()
            await releasePickedArchivedDraft()
            showToast(Self.sentToast, isSuccess: true)
            // Still sending: nothing can be typed, sent or closed under « Hooray ».
            await successWait(Self.successDelay)
            isSending = false
            closeReason = .sent(result)
        } catch {
            isSending = false
            showToast(ComposerMessages.sendFailure(error), isSuccess: false)
            // The form no longer adds a poll: the draft stays on screen, to remove, and Send waits for that.
            if case .pollNotOffered = error { poll.apply(offers: false) }
            if case .unknownSubcategory = error, offersSubcategories {
                // The list changed since it was read: every retry would fail the same way, so read it again.
                picker.reset()
                await retrySubcategories()
            }
        }
    }

    /// « Fermer »: closes with no question and keeps the text as the draft, as legacy does on dismiss (`AnswerView.swift:603-619`,
    /// `ReplyDraftStore.saveActiveText` `:166-189` @ 87fe0d1c, #1943); an emptied text removes the draft, as legacy's blank one.
    /// Before the draft was read nothing is written, so a stored draft is never lost unseen. A store that refuses the write
    /// does not hold the sheet open (the warning already said the text would not be kept): it closes as `.closedWithoutSaving`.
    func requestClose() async {
        guard closeReason == nil, !isSending, !isClosing else { return }
        guard hasRestored else {
            closeReason = .keptDraft
            return
        }
        isClosing = true
        guard await saveNow() else {
            closeReason = .closedWithoutSaving
            return
        }
        closeReason = keepsDraft ? .keptDraft : .discardedDraft
    }

    /// Cancels the pending autosave and waits for a write already running, then deletes the draft (after a confirmed send).
    /// Waiting matters: a save landing after the discard would bring the draft back.
    private func discardDraft() async -> Bool {
        await settleAutosave()
        guard let context = target.draftContext else { return true }
        do {
            try await services.drafts.discard(for: context, account: services.account)
            return true
        } catch {
            draftWarning = Self.draftWarning(for: error)
            return false
        }
    }

    /// Writes the pending draft now (the app goes to the background, the sheet goes away without a choice). Does nothing
    /// before the draft was read, which would overwrite it, nor once the sheet closed, which already decided.
    func flushDraft() async {
        guard canEdit else { return }
        await settleAutosave()
        // A send or a close may have started while this flush waited: their own writes decide, this one must not land
        // after them.
        guard canEdit else { return }
        _ = await persist()
    }

    /// Waits for the scheduled autosave (tests).
    func waitForAutosave() async {
        await autosave?.value
    }

    /// The scheduled autosave (tests): kept before a call that should settle it, then awaited (#1194).
    var pendingAutosave: Task<Void, Never>? { autosave }

    // MARK: - Draft writes

    /// Each autosave waits for the one it replaces: a replaced save that already woke up still finishes first, so waiting
    /// for the latest one (`settleAutosave`) waits for every write in flight.
    private func scheduleAutosave() {
        let previous = autosave
        previous?.cancel()
        let delay = autosaveDelay
        autosave = Task { [weak self] in
            await previous?.value
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            // Only narrows the window: `settleAutosave` awaiting the chain is what orders this write before a discard.
            guard !Task.isCancelled else { return }
            _ = await self?.persist()
        }
    }

    /// Cancels the pending autosave and waits for a write already running, then saves the text. Returns whether it was
    /// written.
    private func saveNow() async -> Bool {
        await settleAutosave()
        return await persist()
    }

    func settleAutosave() async {
        let pending = autosave
        autosave = nil
        pending?.cancel()
        await pending?.value
    }

    /// The one write path of the draft. Blank text removes it (LOT-063 removes an empty one): a whitespace-only draft
    /// would come back in an editor that looks empty. Returns whether the write succeeded.
    /// A new private message has no draft: nothing is written, and nothing failed.
    func persist() async -> Bool {
        guard let context = target.draftContext else { return true }
        do {
            // An edit back to what the form served leaves no draft, so the next opening shows the message as HFR holds it.
            let keeps = differsFromPrefill
            let kept = keeps && hasSubjectField && !Self.isBlank(subject) ? subject : nil
            try await services.drafts.save(hasText && keeps ? text : "", subject: kept, for: context, account: services.account)
            draftWarning = nil
            return true
        } catch {
            draftWarning = Self.draftWarning(for: error)
            return false
        }
    }
}
