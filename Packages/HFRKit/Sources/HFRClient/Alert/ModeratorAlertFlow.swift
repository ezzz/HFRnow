// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import HFRParsing

/// Reports a message to the moderators with HFR's own page and form, through the selected account's session (LOT-050,
/// audit D5).
///
/// `prepare` reads the message's alert link (LOT-031): HFR either says the message was already reported or serves the
/// form (`R46`). `submit` posts the form like a browser, once, never retried, and reports a success only on HFR's own
/// confirmation sentence (`W46`, LOT-037 `.alertSubmit`, #395). The mailto fallback is the app's (LOT-135).
public struct ModeratorAlertFlow: Sendable {
    private typealias Exchange = WriteExchange<ModeratorAlertError>

    /// Creates the flow.
    public init() {}

    /// Fetches the alert page at `link` (`MessageActions.alertURL`) through `session`.
    ///
    /// A session without a usable identity (logged out, or its `md_user` expired) is `notLoggedIn` before any request.
    ///
    /// LOT-037's `.alertPrepare` classification comes first: HFR's sentence for a missing session (`R89`, `W17c`) is
    /// `notLoggedIn`; any other `.hop` with a link or an input is "already alerted" (legacy rule,
    /// `AlerteModoViewController.m:154-160`, `R88`). Otherwise the page must hold the alert form (LOT-036) with a
    /// `raison` textarea, a non-empty `hash_check`, which is recorded in the session, and an action naming the same
    /// message.
    /// - Throws: `invalidLink`, `notLoggedIn`, `formUnavailable`, `network`.
    public func prepare(link: URL, in session: HFRSession) async throws(ModeratorAlertError) -> ModeratorAlertPage {
        try await prepare(link: link, through: session)
    }

    /// Posts `form` with `reason` in `raison`, line breaks as CRLF like a browser (legacy: `\n` → `\r\n`,
    /// `AlerteModoViewController.m:210`).
    ///
    /// HFR's answer is read by LOT-037 `.alertSubmit`: its confirmation sentence (`W46`, back link, no refresh) is the
    /// only success; its logged-out sentences (`W47`, `W17c`) are `notLoggedIn`; any other `.hop` with a link or an input,
    /// or the plain-text token refusal, is `rejected`; anything else is `unconfirmed`.
    /// - Throws: `emptyReason`, `unsupportedCharacters`, `unsupportedForm`, `sessionChanged` before sending; `network` when the request
    ///   could not be sent; `notLoggedIn`, `rejected`; `unconfirmed` when the request may have left and HFR's answer was
    ///   neither its confirmation nor a refusal.
    public func submit(reason: String, with form: ModeratorAlertForm) async throws(ModeratorAlertError) -> ModeratorAlertAnswer {
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw .emptyReason }
        let refused = PostCharacterCheck.truncatingCharacters(in: reason)
        guard refused.isEmpty else { throw .unsupportedCharacters(refused) }
        let body: FormBody
        do throws(PostingError) {
            // `prepare` already refuses a form without a token; requiring it here again is defence in depth for a form
            // built by another path.
            body = try PostingBody.make(
                form: form.form, layout: form.layout, text: reason, textField: Self.reasonField, requiredFields: [Self.tokenField]
            )
        } catch .unsupportedForm(let cause) {
            throw .unsupportedForm(reason: cause)
        } catch {
            // Not reached: `PostingBody.make` throws only `unsupportedForm`; the typed catch must still be exhaustive.
            throw .unsupportedForm(reason: "body")
        }
        // The form's token belongs to the account it was read with (#342), as for posts.
        try await Exchange.checkIdentity(of: form.seed, in: form.session)
        let request = HTTPRequest.post(form.submitURL, form: body, timeout: PostingFlow.postTimeout, redirectPolicy: .doNotFollow)
        let response = try await Exchange.send(request, through: form.session)
        let answer = await WriteAnswer.read(response, context: .alertSubmit, requestURL: form.submitURL, in: form.session)
        return ModeratorAlertAnswer(message: try Exchange.confirmation(answer).message)
    }

    // MARK: - Steps

    func prepare(link: URL, through session: any PostingSession) async throws(ModeratorAlertError) -> ModeratorAlertPage {
        guard let target = ModeratorAlertTarget(link) else { throw .invalidLink }
        if Task.isCancelled { throw .network(.cancelled) }
        let seed = await session.hashCheckSeed()
        // The form would be refused at submit anyway (`WriteExchange.checkIdentity` needs the seed's identity).
        guard seed.identity != nil else { throw .notLoggedIn }
        let response: HTTPResponse
        do {
            // Legacy's SwiftUI reader prepared the alert with a plain `URLRequest` (`ReplyService.swift:1463-1470` @ 87fe0d1c).
            response = try await session.send(.get(link, timeout: PostingFlow.formTimeout))
        } catch {
            throw .network(error)
        }
        // Redirects may end on another `hardware.fr` host: its token must not be posted to the forum.
        guard ForumOrigin.isForumPage(response.url) else { throw .invalidLink }
        let html = response.decodedText().text
        let page = try? HopResponseParser.classify(html: html, context: .alertPrepare, requestURL: response.url)
        switch page?.kind {
        case .alreadyAlerted?: return .alreadyAlerted(message: page?.message)
        case .loggedOut?:
            await session.clearConfirmedCheck()
            throw .notLoggedIn
        default: break
        }
        let parsed = try Self.alertForm(in: html, pageURL: response.url, target: target, notice: page?.message)
        let alert = ModeratorAlertForm(
            form: parsed.form, target: target, submitURL: parsed.submitURL, layout: parsed.layout, session: session, seed: seed
        )
        guard let token = alert.form.field(named: Self.tokenField)?.value, !token.isEmpty else {
            await session.clearConfirmedCheck()
            throw .notLoggedIn
        }
        // A login adopted meanwhile holds the fresher token (#308): never overwrite it with this page's.
        await session.updateHashCheck(token, since: seed)
        return .form(alert)
    }

    /// The parts of the alert page's form that `prepare` checks before keeping it.
    private struct ParsedAlertForm {
        let form: ForumForm
        let layout: HopFormLayout
        let submitURL: URL
    }

    /// The alert form of `html`; `notice` is the page's `.hop` text, reported when there is no form.
    private static func alertForm(
        in html: String,
        pageURL: URL,
        target: ModeratorAlertTarget,
        notice: String?
    ) throws(ModeratorAlertError) -> ParsedAlertForm {
        let form: ForumForm
        let layout: HopFormLayout
        do {
            form = try HopFormParser.parseModerationForm(html, pageURL: pageURL)
            layout = try HopFormParser.moderationLayout(html)
        } catch {
            throw .formUnavailable(message: notice)
        }
        guard layout.controls.contains(.textarea(name: reasonField, isDisabled: false)) else {
            throw .formUnavailable(message: notice)
        }
        // The action is posted with the account's cookies and token: it must be the alert page of this very message.
        guard
            let action = form.action,
            let submitURL = URL(string: action, relativeTo: HFRURL.base)?.absoluteURL,
            ModeratorAlertTarget(submitURL) == target
        else { throw .invalidLink }
        return ParsedAlertForm(form: form, layout: layout, submitURL: submitURL)
    }

    /// The textarea holding the user's reason (`R46`).
    static let reasonField = "raison"
    /// The form's token, sent back with the reason and recorded in the session when the form is read.
    static let tokenField = "hash_check"
}
