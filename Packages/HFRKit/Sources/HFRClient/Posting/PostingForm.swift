// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRParsing

/// A write form fetched through one account's session, ready to be filled and submitted through that same session.
///
/// It keeps the session that fetched it, so the form's `hash_check` and `pseudo` (the selected account's, echoed by
/// HFR) always travel with that account's cookies: a form cannot be submitted as another account (decision Q-8).
/// It also keeps the identity the session had when the form was fetched, so a form loaded before a logout or a login
/// of another account in that same session is refused locally (`PostingError.sessionChanged`, issue #342).
public struct PostingForm: Sendable {
    /// Which composer HFR served, read from the form itself.
    public enum Shape: String, Sendable, Hashable {
        /// Reply or quote composer of a topic or a private-message thread (`R40a`, `R41a`, `R47b`).
        case reply
        /// New-topic composer: visible `sujet`, usually a `subcat` select (`R45a`).
        case newTopic
        /// New private-message composer: visible `sujet` and a `dest` field (`R45b`).
        case newPrivateMessage
        /// Edit form of an existing message: a non-empty `numreponse` (`R43a`-`R44`).
        case edit
    }

    /// The parsed form: subject, recipient, sub-categories, prefilled text (quote or edit), favourite smileys.
    public let form: ForumForm
    /// The composer the form belongs to.
    public let shape: Shape
    /// The URL the form was served from, after redirects.
    public let pageURL: URL
    let layout: HopFormLayout
    let session: any PostingSession
    /// The session's identity and token as the form request left (`PostingFlow.loadForm`).
    let seed: HashCheckSeed

    init(form: ForumForm, layout: HopFormLayout, pageURL: URL, session: any PostingSession, seed: HashCheckSeed) {
        self.form = form
        self.layout = layout
        self.pageURL = pageURL
        self.session = session
        self.seed = seed
        self.shape = Self.shape(of: form)
    }

    /// True when the edit form offers to delete the message (its `delete` box; absent on another account's message, `R44`).
    public var canDelete: Bool {
        form.fields.contains { $0.name == Self.deleteField && $0.kind == .checkbox }
    }

    /// True when the form itself says that deleting through it deletes the whole thread: the first post of a thread
    /// has a visible subject and its box reads "Effacer l'intégralité du sujet" (`R43a`; a later post: hidden subject,
    /// "Effacer ce message", `R43b`). Either sign is enough. Verified on private messages and on a public first post
    /// (`R63b`); a public delete still goes through `requiresWholeTopicConfirmation(isFirstPost:)`, which fails closed.
    public var deletesWholeTopic: Bool {
        guard shape == .edit, canDelete else { return false }
        let label = layout.checkboxLabels[Self.deleteField]?.lowercased() ?? ""
        return form.isSubjectEditable || label.contains("intégralité")
    }

    /// True when the form belongs to a private-message thread (its hidden `cat` is `prive`, `R43a`-`R47u1`).
    public var isPrivateThread: Bool {
        form.field(named: "cat")?.value == "prive"
    }

    /// The other members of a group private thread, read from the form's `newdest` input, which HFR serves only on the
    /// group **owner**'s reply composer ("a, b", every member but the owner, `R123c`); nil when the form has none: a
    /// one-to-one thread (`R47b`, `R47u1`), a member who does not own the group (`R123e`), any public form. A member's
    /// roster is the MP list row's (`PrivateMessageThread.interlocutors`, `R123f`). Also nil on a `newdest` served empty,
    /// which no capture shows: no list of members can be told from it, and `GroupRosterFlow` treats the form as serving none.
    /// A reply sends `newdest` back as served, as legacy did (oracle of `R123c`); `GroupRosterFlow` changes it.
    public var groupMembers: [String]? {
        guard let roster = form.field(named: Self.groupMembersField) else { return nil }
        // The form joins the names with ", ", the list row of the same thread with "," (`R123a`): split on the comma alone.
        let members = roster.value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return members.isEmpty ? nil : members
    }

    /// True when a delete through this form must be confirmed as a whole-thread delete: the caller knows the message is
    /// the first post (`isFirstPost`, from the topic page), the form says so (`deletesWholeTopic`), or the thread is not
    /// a private one. The public first-post signs are captured (`R63b`), but trusting them is a decision not yet taken: every
    /// public delete is treated as possibly deleting the topic (fail closed).
    public func requiresWholeTopicConfirmation(isFirstPost: Bool = false) -> Bool {
        isFirstPost || deletesWholeTopic || !isPrivateThread
    }

    /// `numreponse` of the message an edit form belongs to.
    public var postNumber: Int? {
        form.field(named: "numreponse").flatMap { Int($0.value) }
    }

    static let deleteField = "delete"
    static let groupMembersField = "newdest"

    /// An edit form names its message (`numreponse`); a composer with a visible subject starts a thread, with a
    /// recipient field a private one. Reply, quote and multi-quote composers have none of these (`R40a`-`R47u1`).
    private static func shape(of form: ForumForm) -> Shape {
        if let number = form.field(named: "numreponse")?.value, !number.isEmpty { return .edit }
        guard form.isSubjectEditable else { return .reply }
        return form.field(named: "dest") == nil ? .newTopic : .newPrivateMessage
    }
}
