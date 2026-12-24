import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Synchronization

/// The answer link of `readerTopic` as HFR prints it in `#repondre_form` (`R61d`, other topic numbers).
let replyFormURL = url(
    "https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=28563&page=5&p=1&subcat=0&sondage=0&owntopic=0&new=0"
)

let replyTarget = ReplyTarget(formURL: replyFormURL, topic: readerTopic)

/// HFR's confirmation of a reply (`W30`, HFR-PROTOCOL §7 E15).
let replyConfirmed = PostingResult(
    action: .reply, message: "Votre réponse a été postée avec succès !",
    refreshURL: url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm#bas"), refreshAnchor: "bas"
)

/// Answers each reply with the next scripted outcome and records what was sent.
final class ScriptedPoster: ReplyPosting {
    struct Call: Equatable, Sendable {
        let text: String
        let formURL: URL
        /// Recipient and subject of a new private message; nil for a reply.
        var recipient: String?
        var subject: String?
        /// Sub-category of a new topic (nil for the other writes, and for a topic sent without a choice).
        var subcategory: String?
        /// The message an edit or a delete names; nil for the other writes.
        var post: Int?
        /// The write was a delete.
        var isDelete = false
        /// The poll an edit adds (LOT-100); nil for the other writes.
        var poll: PollDraft?
    }

    private let state: Mutex<(outcomes: [Result<PostingResult, PostingError>], calls: [Call])>
    private let optionsState = Mutex<(answers: [Result<NewTopicOptions, PostingError>], requests: [URL])>(([], []))
    private let prefillState = Mutex<(answers: [Result<EditPrefill, PostingError>], requests: [EditTarget])>(([], []))
    /// Suspends every reply until opened, when set.
    let gate: ReaderGate?
    /// Suspends every `editPrefill` until opened, when set (#1190).
    let prefillGate: ReaderGate?

    init(_ outcomes: [Result<PostingResult, PostingError>], gate: ReaderGate? = nil, prefillGate: ReaderGate? = nil) {
        state = Mutex((outcomes, []))
        self.gate = gate
        self.prefillGate = prefillGate
    }

    var calls: [Call] { state.withLock { $0.calls } }

    /// Scripts the answers of `newTopicOptions` (the last one repeats); without any, the read fails like an unscripted request.
    func scriptOptions(_ answers: [Result<NewTopicOptions, PostingError>]) {
        optionsState.withLock { $0.answers = answers }
    }

    /// Scripts the answers of `editPrefill` (the last one repeats); without any, the read fails like an unscripted request.
    func scriptPrefill(_ answers: [Result<EditPrefill, PostingError>]) {
        prefillState.withLock { $0.answers = answers }
    }

    /// The messages `editPrefill` was asked for.
    var prefillRequests: [EditTarget] { prefillState.withLock { $0.requests } }

    func editPrefill(_ target: EditTarget) async throws(PostingError) -> EditPrefill {
        let answer = prefillState.withLock { state -> Result<EditPrefill, PostingError> in
            state.requests.append(target)
            if state.answers.count > 1 { return state.answers.removeFirst() }
            return state.answers.first ?? .failure(.network(.unscripted))
        }
        await prefillGate?.wait()
        return try answer.get()
    }

    func edit(_ text: String, subject: String?, subcategory: String?, poll: PollDraft?, target: EditTarget)
        async throws(PostingError) -> PostingResult {
        try await answer(
            Call(text: text, formURL: target.formURL, subject: subject, subcategory: subcategory, post: target.post, poll: poll)
        )
    }

    func delete(_ target: EditTarget) async throws(PostingError) -> PostingResult {
        try await answer(Call(text: "", formURL: target.formURL, post: target.post, isDelete: true))
    }

    /// The form URLs `newTopicOptions` was asked for.
    var optionRequests: [URL] { optionsState.withLock { $0.requests } }

    func newTopicOptions(formURL: URL) async throws(PostingError) -> NewTopicOptions {
        let answer = optionsState.withLock { state -> Result<NewTopicOptions, PostingError> in
            state.requests.append(formURL)
            if state.answers.count > 1 { return state.answers.removeFirst() }
            return state.answers.first ?? .failure(.network(.unscripted))
        }
        return try answer.get()
    }

    func newTopic(subject: String, subcategory: String?, text: String, formURL: URL) async throws(PostingError) -> PostingResult {
        try await answer(Call(text: text, formURL: formURL, subject: subject, subcategory: subcategory))
    }

    func reply(_ text: String, formURL: URL) async throws(PostingError) -> PostingResult {
        try await answer(Call(text: text, formURL: formURL))
    }

    func newPrivateMessage(to recipient: String, subject: String, text: String, formURL: URL)
        async throws(PostingError) -> PostingResult {
        try await answer(Call(text: text, formURL: formURL, recipient: recipient, subject: subject))
    }

    private func answer(_ call: Call) async throws(PostingError) -> PostingResult {
        let outcome = state.withLock { state in
            state.calls.append(call)
            return state.outcomes.isEmpty ? .failure(.network(.unscripted)) : state.outcomes.removeFirst()
        }
        await gate?.wait()
        return try outcome.get()
    }
}

/// In-memory draft file that counts writes and can be made to fail like a full disk.
final class CountingDraftPersistence: DraftPersistence {
    private struct State {
        var document: DraftDocument?
        var saves = 0
        var failSaves = false
    }

    private let state = Mutex(State())

    var saves: Int { state.withLock { $0.saves } }

    func failSaves(_ fail: Bool) { state.withLock { $0.failSaves = fail } }

    func load() throws -> DraftDocument? { state.withLock { $0.document } }

    func save(_ document: DraftDocument) throws {
        try state.withLock { state in
            if state.failSaves { throw CocoaError(.fileWriteOutOfSpace) }
            state.document = document
            state.saves += 1
        }
    }

    func quarantineUnreadableData() throws {}
}

/// A draft file that cannot be read (I/O failure, not a format problem): the store then refuses every write until
/// `reload()`, which the composer never calls.
struct UnreadableDraftPersistence: DraftPersistence {
    func load() throws -> DraftDocument? { throw CocoaError(.fileReadNoPermission) }
    func save(_ document: DraftDocument) throws {}
    func quarantineUnreadableData() throws {}
}

enum ComposerFixture {
    static let account = "user1"

    static func services(
        poster: any ReplyPosting, drafts: DraftStore = DraftStore(persistence: InMemoryDraftPersistence()), account: String = account
    ) -> ComposerServices {
        ComposerServices(poster: poster, drafts: drafts, account: account)
    }

    @MainActor
    static func model(
        poster: any ReplyPosting, drafts: DraftStore = DraftStore(persistence: InMemoryDraftPersistence()),
        autosaveDelay: Duration = .seconds(60)
    ) -> ReplyComposerModel {
        let services = services(poster: poster, drafts: drafts)
        let model = ReplyComposerModel(target: replyTarget, services: services, autosaveDelay: autosaveDelay)
        model.successWait = { _ in } // « Hooray » shows no real second in tests
        return model
    }

    /// The stored draft text of the reply context for `account`, nil when there is none.
    static func storedText(_ drafts: DraftStore, account: String = account) async -> String? {
        await drafts.draft(for: replyTarget.draftContext, account: account)?.text
    }
}
