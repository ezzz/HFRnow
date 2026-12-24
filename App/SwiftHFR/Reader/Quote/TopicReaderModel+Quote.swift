import Foundation
import HFRClient
import HFRModels
import HFRParsing
import HFRStorage

/// A request to open the reply composer, with what to put in it.
struct ReplyRequest: Equatable, Identifiable, Sendable {
    /// Unique per request, so two quotes of the same text are two requests.
    let id = UUID()
    /// What takes the topic's draft's place; nil opens the draft as it is.
    var quote: ReplyQuote?
    /// The form it is posted through; nil for the answer form of the page on screen.
    var target: ReplyTarget?
}

// Port of HFRswift/Swift/MessagesView.swift (`openQuoteComposer`, `openTextQuoteComposer`, `openReplyComposer`, `toggleQuoteSelection`)
// @ 21173e7 (`master`; the "+" modes and the selection menu are newer than 2440d79) and HFRswift/Swift/ReplyService.swift:767-841
// @ 2440d79. Differences: docs/lots/LOT-086-quote-composer.md.
/// Quoting from the reader (LOT-086): "Citer", the multi-quote toggle, a quote of the text selection, and what the reply
/// button carries. The reader only asks its screen to open the composer (`pendingReply`); the draft, its replacement and the
/// release of the selection after a confirmed send are the composer's.
extension TopicReaderModel {
    /// The reply button and the « … » menu's « Répondre », each as legacy:
    /// - `quick` opens the composer on the topic's draft as it is, with nothing fetched (`openQuickReplyComposer`,
    ///   `MessagesView.swift:4657-4669` @ 87fe0d1c): the messages selected for a multi-quote are not added;
    /// - `forum` fetches HFR's form first (`openForumReplyComposer`, `:4252-4262`): what it holds, the selected messages' quotes or
    ///   nothing, takes the draft's place (#2032). A failed fetch opens nothing and offers « Réessayer » (#1722).
    func requestReply(_ behavior: ReplyButtonBehavior = .quick) async {
        guard composerSlotIsFree, replyTarget != nil else { return }
        // Busy before the first await: a second tap meanwhile must not start a second fetch, nor "Editer" a second composer.
        isLoadingQuote = true
        defer { isLoadingQuote = false }
        guard behavior == .forum, let quoting, let page, let answerURL = page.answerURL else {
            // The draft may quote messages that are still selected: they are released once it is posted.
            let release = await currentRelease()
            hand(ReplyRequest(quote: release.map { ReplyQuote(text: "", source: .quickReply, release: $0) }))
            return
        }
        composerLoading = .forumReply
        do throws(QuoteError) {
            if let token = selectionToken(on: page), !(await quoting.selectedNumbers(for: token)).isEmpty {
                hand(ReplyRequest(quote: try await quoting.selectionQuote(token, answerFormURL: answerURL)))
            } else {
                hand(ReplyRequest(quote: ReplyQuote(text: try await quoting.answerPrefill(formURL: answerURL), source: .forumReply)))
            }
        } catch {
            show(error, retry: .reply(behavior))
        }
    }

    /// Hands `request` to the screen, unless a composer opened while it was prepared (the author menu's MP): one composer at a
    /// time (#1190); the member is told.
    private func hand(_ request: ReplyRequest) {
        guard !suspendsPageInteractions else {
            showFailure(Self.replyDropped)
            return
        }
        pendingReply = request
    }

    /// The alert of a failed quote or reply; under a composer that opened meanwhile, where no alert shows, the short message (#1190).
    private func show(_ error: QuoteError, retry: QuoteFailure.Retry) {
        let message = if case .reply = retry { ComposerMessages.reply(error) } else { ComposerMessages.quote(error) }
        guard !suspendsPageInteractions else {
            showFailure(message)
            return
        }
        quoteFailure = QuoteFailure(message: message, retry: retry)
    }

    /// « Réessayer »: the same quote again, whatever page of the topic is shown now, as legacy retries its link. When it cannot run,
    /// the member is told: a composer is open or being prepared, or the reader shows another topic or no longer has an answer form.
    func retryQuote(_ retry: QuoteFailure.Retry) async {
        guard composerSlotIsFree else {
            showFailure(Self.replyDropped)
            return
        }
        switch retry {
        case .quote(let request):
            // A filtered post's quote has its own form, whatever is on screen now.
            guard let quoting, (request.target ?? replyTarget)?.topic == request.topic else {
                showFailure(Self.retryUnavailable)
                return
            }
            await fetch(request, with: quoting)
        case .reply(let behavior):
            guard quoting != nil, replyTarget != nil else {
                showFailure(Self.retryUnavailable)
                return
            }
            await requestReply(behavior)
        }
    }

    /// Said when « Réessayer » has no reply to put the quote in any more.
    static let retryUnavailable = "Citation abandonnée : impossible de répondre à ce sujet depuis cette page."

    /// Said when a composer opened while the reply was being prepared (#1190).
    static let replyDropped = "Réponse abandonnée : un autre message est en cours d’écriture."

    /// "Citer": the message's own quote, in the draft's place. A failure opens nothing, says why and offers « Réessayer ».
    func quoteMessage(post: Int) async {
        guard composerSlotIsFree, let quoting, let request = quoteRequest(of: post) else { return }
        await fetch(request, with: quoting)
    }

    /// "Citer extrait" / "Citer gras": the selection `text` of message `post`, narrowed or bolded by LOT-049's formatter. A
    /// selection from another document (a page loaded since) is dropped, like every message of the page.
    func quoteSelection(post: Int, text: String, bold: Bool, token: Int) async {
        guard composerSlotIsFree, token == document?.token, let quoting,
              let request = quoteRequest(of: post, passage: QuoteRequest.Passage(text: text, bold: bold)) else { return }
        await fetch(request, with: quoting)
    }

    /// The quote of message `post` of the page on screen, into the page's reply; into the message's own on a filtered post, whose page
    /// has no answer form. Nil for a continuation copy, a message the page lacks, or without a reply to put it in.
    private func quoteRequest(of post: Int, passage: QuoteRequest.Passage? = nil) -> QuoteRequest? {
        guard let message = page?.messages.first(where: { !$0.isContinuation && $0.numreponse == post }) else { return nil }
        let own = ownReplyTarget(of: message)
        guard let target = replyTarget ?? own else { return nil }
        return QuoteRequest(
            actions: message.actions, pageURL: message.servedAt ?? page?.pageURL, topic: target.topic, passage: passage,
            target: replyTarget == nil ? own : nil
        )
    }

    /// The reply form behind a filtered post's quote link (legacy `submitURL: topicAnswerURL ?? url`, `MessagesView.swift:4279-4283` @
    /// 87fe0d1c, #2031): HFR serves there the topic's ordinary reply form, with the account's session. Nil unless the link is the
    /// forum's and names the topic filtered, in either shape HFR writes it.
    private func ownReplyTarget(of message: ReaderMessage) -> ReplyTarget? {
        guard showsFilteredBatch, let topic = page?.topicID, let link = message.actions.quoteURL,
              link.host() == HFRURL.forumHost, link.port == nil || link.port == 443 else { return nil }
        let named = HFRURL.topicID(in: link.absoluteString) == topic
            || HFRURL.rewrittenQuoteLink(link.absoluteString, numreponse: message.numreponse, servedAt: message.servedAt?.absoluteString)
        return named ? ReplyTarget(formURL: link, topic: topic) : nil
    }

    /// Fetches `request`'s quote and hands it to the composer; a failure offers to run the same request again.
    private func fetch(_ request: QuoteRequest, with quoting: any QuoteOpening) async {
        isLoadingQuote = true
        composerLoading = .quote
        defer { isLoadingQuote = false }
        do throws(QuoteError) {
            var text = try await quoting.quote(request.actions, servedAt: request.pageURL)
            if let passage = request.passage { text = QuoteSelectionFormatter.format(text, selection: passage.text, bold: passage.bold) }
            hand(ReplyRequest(quote: ReplyQuote(text: text, release: await currentRelease()), target: request.target))
        } catch {
            show(error, retry: .quote(request))
        }
    }

    /// The message menu a tap asks for: the selection is read from the session first, so the "Citer ☐/☑" entry shows the
    /// state as it is now (a reply sent since has released its messages).
    func openMenu(post: Int, source: MessageMenuSource, anchor: CGRect? = nil, token: Int) async {
        guard !suspendsPageInteractions else { return }
        if let quoting, let selection = selectionToken(on: page) { quoteSelected = Set(await quoting.selectedNumbers(for: selection)) }
        // The author's profile opens at once when the message links to it (#652); the author menu otherwise.
        if let profileMenu = requestMenu(post: post, source: source, anchor: anchor, token: token) {
            await perform(.profile, in: profileMenu)
        }
    }

    /// "Citer ☐/☑": adds the message to the topic's selection or removes it, and returns what VoiceOver says (nil when there is nothing
    /// to toggle). On screen nothing is said, as legacy (`MessagesView.swift:2126-2135` @ 87fe0d1c, #2051). The selection is the
    /// session's cookie (LOT-042): nothing is requested.
    func toggleQuoteSelection(_ context: MessageMenuContext) async -> String? {
        guard let quoting, let token = context.actions.quoteSelection else { return nil }
        let selected = await quoting.toggle(token)
        let numbers = await quoting.selectedNumbers(for: token)
        quoteSelected = Set(numbers)
        return selected ? "Ajouté aux citations (\(numbers.count))" : "Retiré des citations (\(numbers.count))"
    }

    /// The selection as it is now, to release once a reply that quotes some of it is posted: whichever way the composer was
    /// opened, the draft it restores may quote messages that are still selected. Nil when nothing is selected.
    private func currentRelease() async -> QuoteRelease? {
        guard let quoting, let token = selectionToken(on: page) else { return nil }
        let numbers = await quoting.selectedNumbers(for: token)
        return numbers.isEmpty ? nil : QuoteRelease(token: token, numbers: numbers)
    }

    /// The reply the screen has to open, handed over once.
    func takePendingReply() -> ReplyRequest? {
        defer { pendingReply = nil }
        return pendingReply
    }

    /// Any message's selection token names the topic's cookie, so the first one the page gives will do.
    private func selectionToken(on page: ReaderPage?) -> QuoteSelectionToken? {
        page?.messages.lazy.compactMap(\.actions.quoteSelection).first
    }

    /// The quote entries of the message menu, for the registry: "Citer" and "Citer ☐/☑" (LOT-086). `announce` speaks the
    /// toggle's result to VoiceOver only.
    func quoteHandlers(
        announce: @escaping @MainActor (String) -> Void = { ReaderAccessibility.announce($0) }
    ) -> [any MessageActionHandler] {
        [
            QuoteActionHandler(canQuote: { [weak self] in self?.canQuote(post: $0) ?? false }, quote: { [weak self] post in
                await self?.quoteMessage(post: post)
            }),
            QuoteSelectionHandler(canSelect: { [weak self] in self?.canSelectQuotes ?? false }, toggle: { [weak self] context in
                if let text = await self?.toggleQuoteSelection(context) { announce(text) }
            })
        ]
    }

    /// Quoting needs an account (the engine's session) and an answer form to put the quote in: the page's, or a filtered post's own.
    var canQuote: Bool {
        guard quoting != nil else { return false }
        return replyTarget != nil || page?.messages.contains { ownReplyTarget(of: $0) != nil } == true
    }

    /// The multi-quote goes into the page's own answer form alone.
    private var canSelectQuotes: Bool { quoting != nil && replyTarget != nil }

    /// Whether message `post` can be quoted now.
    private func canQuote(post: Int) -> Bool { quoting != nil && (replyTarget != nil || quoteRequest(of: post) != nil) }
}

/// "Citer": the message's quote into the reply.
@MainActor
struct QuoteActionHandler: MessageActionHandler {
    /// Whether the reader can quote message `post` now.
    let canQuote: @MainActor (Int) -> Bool
    /// Quotes message `post`.
    let quote: @MainActor (Int) async -> Void

    var kind: MessageMenuAction.Kind { .quote }

    func isAvailable(for context: MessageMenuContext) -> Bool { canQuote(context.numreponse) }

    func perform(with context: MessageMenuContext) async { await quote(context.numreponse) }
}

/// "Citer ☐/☑": the multi-quote toggle.
@MainActor
struct QuoteSelectionHandler: MessageActionHandler {
    /// Whether the reader can quote now.
    let canSelect: @MainActor () -> Bool
    /// Toggles the message of the context.
    let toggle: @MainActor (MessageMenuContext) async -> Void

    var kind: MessageMenuAction.Kind { .quoteSelection }

    func isAvailable(for context: MessageMenuContext) -> Bool { canSelect() }

    func perform(with context: MessageMenuContext) async { await toggle(context) }
}
