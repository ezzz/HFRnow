import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Synchronization

/// What a release was asked to do.
struct ReleaseCall: Equatable, Sendable {
    let release: QuoteRelease
    let postedText: String
}

/// The reader's quoting seam with a scripted prefill and a selection kept in memory, in toggle order like the cookie.
final class ScriptedQuoter: QuoteOpening {
    private struct State {
        var selected: [Int] = []
        var quote: Result<String, QuoteError> = .success("")
        var selection: Result<String, QuoteError> = .success("")
        var answer: Result<String, QuoteError> = .success("")
        var answerLinks: [URL] = []
        var quoteLinks: [URL?] = []
        var servedPages: [URL?] = []
        var selectionLinks: [URL] = []
        var releases: [ReleaseCall] = []
    }

    private let state = Mutex(State())
    /// Suspends every single quote until opened, when set.
    let gate: ReaderGate?
    /// Suspends every read of the selection until opened, when set.
    let numbersGate: ReaderGate?

    init(selected: [Int] = [], gate: ReaderGate? = nil, numbersGate: ReaderGate? = nil) {
        self.gate = gate
        self.numbersGate = numbersGate
        state.withLock { $0.selected = selected }
    }

    /// Scripts the answer of `quote`.
    func scriptQuote(_ result: Result<String, QuoteError>) { state.withLock { $0.quote = result } }
    /// Scripts the answer of `selectionQuote` (its text; the release names the selection as it is at the call).
    func scriptSelection(_ result: Result<String, QuoteError>) { state.withLock { $0.selection = result } }

    /// Scripts what the answer form holds without a selection (`answerPrefill`).
    func scriptAnswer(_ result: Result<String, QuoteError>) { state.withLock { $0.answer = result } }
    /// Answer links `answerPrefill` was asked for, in order.
    var answerLinks: [URL] { state.withLock { $0.answerLinks } }

    /// Quote links `quote` was asked for, in order.
    var quoteLinks: [URL?] { state.withLock { $0.quoteLinks } }
    /// Page URLs `quote` was given, in order (#1661: the rewritten quote link is checked against the page it was served at).
    var servedPages: [URL?] { state.withLock { $0.servedPages } }
    /// Answer links `selectionQuote` was asked for, in order.
    var selectionLinks: [URL] { state.withLock { $0.selectionLinks } }
    /// Releases asked for, in order.
    var releases: [ReleaseCall] { state.withLock { $0.releases } }
    /// The selection now.
    var selected: [Int] { state.withLock { $0.selected } }

    func selectedNumbers(for token: QuoteSelectionToken) async -> [Int] {
        await numbersGate?.wait()
        return selected
    }

    func toggle(_ token: QuoteSelectionToken) async -> Bool {
        state.withLock { state in
            if let index = state.selected.firstIndex(of: token.numreponse) {
                state.selected.remove(at: index)
                return false
            }
            state.selected.append(token.numreponse)
            return true
        }
    }

    func quote(_ message: MessageActions, servedAt pageURL: URL?) async throws(QuoteError) -> String {
        state.withLock {
            $0.quoteLinks.append(message.quoteURL)
            $0.servedPages.append(pageURL)
        }
        await gate?.wait()
        return try state.withLock { $0.quote }.get()
    }

    func selectionQuote(_ token: QuoteSelectionToken, answerFormURL: URL) async throws(QuoteError) -> ReplyQuote {
        let answer = state.withLock { state -> (text: Result<String, QuoteError>, numbers: [Int]) in
            state.selectionLinks.append(answerFormURL)
            return (state.selection, state.selected)
        }
        await gate?.wait()
        return ReplyQuote(
            text: try answer.text.get(), source: .forumReply, release: QuoteRelease(token: token, numbers: answer.numbers)
        )
    }

    func answerPrefill(formURL: URL) async throws(QuoteError) -> String {
        let answer = state.withLock { state in
            state.answerLinks.append(formURL)
            return state.answer
        }
        await gate?.wait()
        return try answer.get()
    }

    func release(_ release: QuoteRelease, postedText: String) async {
        state.withLock { $0.releases.append(ReleaseCall(release: release, postedText: postedText)) }
    }
}

/// The quote link of message `number` of `readerTopic`, as LOT-031 reads it (`R41a`'s shape).
func quoteLink(_ number: Int) -> URL {
    url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=28563&numrep=\(number)&page=1&p=1&subcat=0&sondage=0&new=0")
}

/// The multi-quote token of message `number` of `readerTopic`.
func quoteToken(_ number: Int) -> QuoteSelectionToken {
    QuoteSelectionToken(forum: "hardwarefr", topic: readerTopic, numreponse: number)
}

/// A page of `readerTopic` whose messages `numbers` carry their quote link and multi-quote token, with the answer link of `R61d`.
func quotablePage(
    numbers: [Int] = [100, 101], continuation: Int? = nil, answerURL: URL? = replyFormURL, quotable: Bool = true
) -> ReaderPage {
    let messages = (numbers + (continuation.map { [$0] } ?? [])).map { number in
        ReaderMessage(
            numreponse: number, author: "auteur", isDeleted: false, isContinuation: number == continuation, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>x</p>"),
            actions: quotable ? MessageActions(quoteURL: quoteLink(number), quoteSelection: quoteToken(number)) : MessageActions()
        )
    }
    var page = ReaderPage(topicID: readerTopic, title: "Sujet", currentPage: 1, maxPage: 1, messages: messages)
    page.answerURL = answerURL
    return page
}
