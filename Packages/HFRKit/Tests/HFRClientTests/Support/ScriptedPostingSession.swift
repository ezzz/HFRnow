// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
@testable import HFRClient

/// A posting session with scripted answers: records every request and every token the flow stores.
actor ScriptedPostingSession: PostingSession {
    private let transport: MockTransport
    /// Tokens passed to `updateHashCheck`, in order.
    private(set) var hashChecks: [String?] = []
    /// The last token recorded, like `HFRSession.hashCheck`.
    private(set) var hashCheck: String?
    /// Moves on every login installed, like `HFRSession.loginGeneration`.
    private(set) var loginGeneration = 0
    /// The `md_user` value the session reports.
    private(set) var identity: String? = "user1"
    /// A login installed while the next request is in flight, as `adoptLogin` would do from another task.
    private var loginDuringNextRequest: ConcurrentLogin?

    init(_ replies: [Result<HTTPResponse, NetworkError>]) {
        transport = MockTransport(replies: replies)
    }

    init(handler: @escaping MockTransport.Handler) {
        transport = MockTransport(handler: handler)
    }

    func perform(_ request: HTTPRequest) async throws(NetworkError) -> HTTPResponse {
        let response = try await transport.perform(request)
        if let login = loginDuringNextRequest {
            loginDuringNextRequest = nil
            adoptLogin(login)
        }
        return response
    }

    /// How many times a flow dropped the confirmed check of the gated writes (#1424).
    private(set) var clearedChecks = 0

    func clearConfirmedCheck() {
        clearedChecks += 1
    }

    func updateHashCheck(_ value: String?) {
        hashChecks.append(value)
        if let value, !value.isEmpty { hashCheck = value }
    }

    func userKey(now: Date) -> String? {
        if cancelOnIdentityRead { withUnsafeCurrentTask { $0?.cancel() } }
        return identity
    }

    /// When set, reading the identity cancels the calling task, as a cancellation landing during that suspension would.
    private(set) var cancelOnIdentityRead = false

    /// Makes the next identity reads cancel the caller (see `cancelOnIdentityRead`).
    func cancelCallerOnIdentityRead() {
        cancelOnIdentityRead = true
    }

    /// Installs `login` now, as `adoptLogin` (or a logout, with a nil identity) would between two requests.
    func adoptLogin(_ login: ConcurrentLogin) {
        identity = login.identity
        // Like `HFRSession`: a logout keeps the token, and an empty one is never recorded.
        if !login.hashCheck.isEmpty { hashCheck = login.hashCheck }
        // A login advances the generation (`advanceLoginGeneration`); a logout only empties the jar.
        if login.identity != nil { loginGeneration += 1 }
    }

    /// Installs `login` while the next request is suspended, after it was sent.
    func adoptLoginDuringNextRequest(_ login: ConcurrentLogin) {
        loginDuringNextRequest = login
    }

    /// Every request received, in order.
    var requests: [HTTPRequest] {
        get async { await transport.requests }
    }
}

/// Form pages and write answers of the capture corpus, at the URLs they were captured from.
enum PostingCapture {
    /// File name of each form capture used by the posting tests; the page URL is its meta's `url` (equal to `final_url`).
    static let forms: [String: String] = [
        "R40a": "R40a-reply-form-logged-in", "R40b": "R40b-reply-form-anon", "R41a": "R41a-quote-form",
        "R41b": "R41b-quote-form-of-quoting-post", "R42": "R42-multiquote-form-cookie", "R43a": "R43a-mp-edit-form-first-post",
        "R43b": "R43b-mp-edit-form-lf-post", "R43c": "R43c-mp-edit-form-nonbmp-post", "R44": "R44-mp-edit-form-other-account-message",
        "R45a": "R45a-new-topic-form", "R45b": "R45b-new-mp-form", "R47a": "R47a-mp-quote-form", "R47b": "R47b-mp-reply-composer",
        "R47c": "R47c-mp-composer-multiquote-cookie", "R47u1": "R47u1-mp-reply-composer-recipient",
        "R61b": "R61b-public-reply-composer", "R1658b": "R1658b-rewritten-reply-composer", "R62a": "R62a-public-edit-form-later-post",
        "R63b": "R63b-public-edit-form-first-post", "R123c": "R123c-mp-reply-composer-group-owner-newdest",
        "R123e": "R123e-mp-reply-composer-group-member-no-roster",
        "R124": "R124-mp-reply-composer-after-removal-no-newdest", "R127": "R127-mp-reply-composer-group-owner-three-members",
        "R128": "R128-mp-reply-composer-group-owner-two-members", "R132": "R132-mp-reply-composer-group-owner-roster-restored",
        "R136": "R136-mp-reply-composer-group-owner-after-refusal", "R137": "R137-mp-reply-composer-group-owner-after-empty-newdest",
        "R138": "R138-mp-reply-composer-group-member-no-roster", "R139": "R139-mp-reply-composer-group-owner-after-member-newdest",
        "R440a": "R440a-mpstorage-edit-form-other-account", "R440b": "R440b-mpstorage-edit-form-deleted-owner",
        "R440c": "R440c-mpstorage-edit-form-deleted-other-account"
    ]

    /// The write answers, by capture id.
    static let answers: [String: String] = [
        "W10": "W10-mp-create-crlf-success", "W11": "W11-mp-reply-lf-legacy-success", "W11x": "W11x-mp-create-second-topic-flood",
        "W12": "W12-mp-reply-nonbmp-success", "W13b": "W13b-mp-reply-browser-semantics-success",
        "W13c": "W13c-mp-reply-recipient-success", "W13cx": "W13cx-mp-reply-flood-other-account",
        "W14": "W14-mp-reply-multiquote-success", "W14x": "W14x-mp-reply-flood-fourth-consecutive", "W15": "W15-mp-edit-success",
        "W16a": "W16a-mp-delete-post-success", "W16b": "W16b-mp-delete-post-again", "W17a": "W17a-mp-reply-empty-body-rejected",
        "W17b": "W17b-mp-reply-bad-token-rejected", "W17c": "W17c-mp-reply-logged-out-rejected",
        "W19": "W19-mp-delete-first-post-success", "W20a": "W20a-mp-reply-flood", "W20b": "W20b-mp-reply-flood-again",
        "W30": "W30-public-reply-success", "W31": "W31-public-edit-success",
        "W32": "W32-public-delete-post-success", "W34": "W34-public-first-post-edit-success",
        "W40": "W40-public-new-topic-success",
        "W71": "W71-mp-group-reply-roster-unchanged-old-thread", "W74": "W74-mp-group-reply-remove-member-success",
        "W75": "W75-mp-group-reply-add-member-success", "W76": "W76-mp-group-reply-unknown-pseudo-refused",
        "W41": "W41-public-first-post-edit-add-poll-success", "W49": "W49-public-first-post-delete-topic-success",
        "W440a": "W440a-mpstorage-create-success", "W440b": "W440b-mpstorage-write-unchanged-success",
        "W440c": "W440c-mp-edit-post-other-account-message-refused"
    ]

    static func url(_ raw: String) -> URL {
        URL(string: raw) ?? URL(fileURLWithPath: "/")
    }

    /// The form page `id` as HFR served it.
    static func form(_ id: String) throws -> Result<HTTPResponse, NetworkError> {
        guard let file = forms[id] else { throw Capture.Missing(name: id) }
        return .success(try Capture.response(file, url: try pageURL(id)))
    }

    /// The answer `id` as HFR served it, at its POST URL.
    static func answer(_ id: String) throws -> Result<HTTPResponse, NetworkError> {
        guard let file = answers[id] else { throw Capture.Missing(name: id) }
        return .success(try Capture.response(file, url: url(try Capture.meta(id).url)))
    }

    /// The form's page URL.
    static func pageURL(_ id: String) throws -> URL {
        url(try Capture.meta(id).url)
    }
}
