// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import HFRParsing

/// Deletes an MP thread from the selected account's list (LOT-094), the way the MP list does: one POST of
/// `valid_eff_prive` to `manageaction.php` with the session's `hash_check` (legacy `MPListView.swift:114-159` @ 03e5e22).
///
/// HFR removes the thread from the deleting account's list only: the other participants keep it until they delete it
/// too (`R95k`, `W65`). Success is reported only on HFR's own confirmation (`W64`, `W65`). The request is sent once and
/// never retried; a failure after sending is `unconfirmed`. The write leaves only once LOT-044 confirmed the session just
/// before it (#314) and no login landed in this session from before the check until the request was built (#340,
/// #342, #448); a login adopted after that, before `URLSession` attaches the cookies, is not fenced.
public struct DeletePrivateMessageFlow: Sendable {
    /// What the delete asks before it leaves: the health of the account session, from one GET of HFR (LOT-044).
    typealias SessionCheck = SessionRefreshFlow.WriteCheck
    private typealias Exchange = WriteExchange<MPThreadDeleteError>

    /// The session check of the public entry point.
    private let refresh: SessionRefreshFlow

    /// Creates the flow.
    public init() {
        self.init(refresh: SessionRefreshFlow())
    }

    /// A flow whose session check is `refresh` (tests: a refresh flow with scripted probes).
    init(refresh: SessionRefreshFlow) {
        self.refresh = refresh
    }

    /// Deletes the MP thread `thread` (category `.privateMessages`, its `post` number) from the account's MP list.
    ///
    /// The session is checked first (one GET of the profile page, unless one confirmed it less than 60 s ago, #1424),
    /// which also records a fresh token; the POST carries
    /// the token the session holds after that check.
    /// - Throws: `invalidThread`, `sessionNotConfirmed`, `sessionChanged`, `missingToken`, `notLoggedIn`, `rejected`,
    ///   `unconfirmed`, `network`.
    public func delete(_ thread: TopicID, in session: HFRSession) async throws(MPThreadDeleteError) -> MPThreadDeletion {
        try await refresh.gatedWrite(in: session) { check async throws(MPThreadDeleteError) -> MPThreadDeletion in
            try await delete(thread, through: session, after: check)
        }
    }

    // MARK: - Steps

    /// `delete`, sent only when `check` says the account session is valid and the session kept the account and the
    /// login it had before the check; an invalid thread asks nothing.
    func delete(
        _ thread: TopicID, through session: any PostingSession, after check: SessionCheck
    ) async throws(MPThreadDeleteError) -> MPThreadDeletion {
        guard Self.isThread(thread) else { throw .invalidThread }
        let before = try await Exchange.confirmSession(check, in: session)
        return try await send(thread, through: session, since: before)
    }

    /// The POST, sent only while `session` still holds `seed`'s login (identity and login generation), with the token
    /// it holds then: the seed comparison, the token read and the request are one turn of the session actor (#448,
    /// `PostingSession.send(since:)`): a login adopted after `seed` was taken and before the request is built sends nothing.
    /// The cookies are attached later, when `URLSession` starts the task: a login adopted in that window is not fenced.
    func send(_ thread: TopicID, through session: any PostingSession, since seed: HashCheckSeed)
        async throws(MPThreadDeleteError) -> MPThreadDeletion {
        guard Self.isThread(thread) else { throw .invalidThread }
        let response = try await Exchange.send(through: session, since: seed) { token in
            Self.request(thread: thread.topic, token: token)
        }
        let answer = await WriteAnswer.read(response, context: .write, requestURL: Self.manageActionURL, in: session)
        return try Self.confirmation(for: thread, answer)
    }

    // MARK: - Request

    /// The MP list's form action (`R95k` `form1`; legacy `MPListView.swift:127-140` @ 03e5e22).
    static let manageActionURL: URL = {
        guard
            let url = URL(string: "https://forum.hardware.fr/modo/manageaction.php?config=hfr.inc&cat=prive&type_page=forum1&moderation=0")
        else { preconditionFailure("The manageaction URL literal is valid") }
        return url
    }()

    /// The delete's POST: `body` to the list's form action, redirects not followed.
    static func request(thread: Int, token: String) -> HTTPRequest {
        HTTPRequest.post(manageActionURL, form: body(thread: thread, token: token), redirectPolicy: .doNotFollow)
    }

    /// Legacy's fields (`MPListView.swift:145-154` @ 03e5e22) in the order `W64` and `W65` sent them: one thread at
    /// index 0, the end marker at index 1. Legacy encoded a Swift dictionary, whose order is not fixed.
    static func body(thread: Int, token: String) -> FormBody {
        FormBody([
            ("hash_check", token),
            ("topic0", String(thread)),
            ("valuecat0", "prive"),
            ("valueforum0", "hardwarefr"),
            ("topic1", "-1"),
            ("topic_statusno1", "-1"),
            ("action_reaction", "valid_eff_prive"),
            ("type_page", "forum1")
        ])
    }

    /// An MP thread number: the private-messages category and a positive `post`.
    private static func isThread(_ thread: TopicID) -> Bool {
        thread.category == .privateMessages && thread.topic > 0
    }

    // MARK: - Answer

    /// HFR's sentence after a thread delete (`W64` by the owner, `W65` by the recipient).
    static let confirmationSentence = "Action effectuée avec succès"

    /// Success needs LOT-037's confirmation, this write's whole sentence (which names no action, so it is generic) and a
    /// refresh to the MP list (`/forum1.php` with `cat=prive`, `W64`, `W65`): another write's confirmation is not this one.
    /// The sentence names no action, so a refresh to another page is another write's confirmation (drift 3 of #1544:
    /// kept, `DeletePrivateMessageFlowTests` pins it).
    private static func confirmation(for thread: TopicID, _ answer: WriteAnswer) throws(MPThreadDeleteError) -> MPThreadDeletion {
        let confirmation = try Exchange.confirmation(answer)
        let refreshURL = try Exchange.refreshURL(of: confirmation)
        guard confirmation.message == confirmationSentence, isPrivateMessageList(refreshURL) else {
            throw .unconfirmed(.unexpectedConfirmation(message: confirmation.message))
        }
        return MPThreadDeletion(thread: thread, message: confirmation.message, refreshURL: refreshURL)
    }

    /// The MP list page HFR refreshes to after the delete: `/forum1.php` of the forum with exactly one `cat=prive`.
    static func isPrivateMessageList(_ url: URL) -> Bool {
        guard
            ForumOrigin.isForumPage(url), url.path == "/forum1.php",
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return false }
        return items.filter { $0.name == "cat" }.map(\.value) == ["prive"]
    }
}
