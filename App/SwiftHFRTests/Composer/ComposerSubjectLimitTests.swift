import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// « N/70 » and the cut at 70 characters while typing, as legacy @ 87fe0d1c (`AnswerView.swift:837-841`, `:1381-1384`, #1720).
@MainActor
struct ComposerSubjectLimitTests {
    private func composer(_ target: ComposerTarget, drafts: DraftStore) async -> ReplyComposerModel {
        let model = ReplyComposerModel(
            composing: target, services: ComposerFixture.services(poster: ScriptedPoster([]), drafts: drafts), autosaveDelay: .seconds(60)
        )
        await model.start()
        return model
    }

    private func composer(_ target: ComposerTarget = .newTopic(newTopicTarget)) async -> ReplyComposerModel {
        await composer(target, drafts: DraftStore(persistence: InMemoryDraftPersistence()))
    }

    @Test func theCounterFollowsTheSubjectAndStopsAtTheLimit() async {
        let model = await composer()
        #expect(model.subjectCounter == "0/70")
        model.update(subject: "Fête")
        #expect(model.subjectCounter == "4/70")
        model.update(subject: String(repeating: "a", count: 70))
        #expect(model.subjectCounter == "70/70")
        // Between the keystroke and the cut, legacy's counter never shows more than the limit.
        model.update(subject: String(repeating: "a", count: 71))
        #expect(model.subjectCounter == "70/70")
    }

    @Test(arguments: [true, false])
    func aSubjectPastTheLimitIsCut(newTopic: Bool) async {
        let model = await composer(newTopic ? .newTopic(newTopicTarget) : .newPrivateMessage(newMessageTarget))
        let kept = String(repeating: "é", count: 70)
        model.update(subject: kept + "xyz")
        model.enforceSubjectLimit()
        #expect(model.subject == kept)
    }

    @Test func aSubjectAtTheLimitIsLeftAlone() async {
        let model = await composer()
        let subject = String(repeating: "a", count: 70)
        model.update(subject: subject)
        model.enforceSubjectLimit()
        #expect(model.subject == subject)
    }

    /// Characters, as legacy's `count`, not code units: the send-time check refuses what HFR counts otherwise.
    @Test func aCharacterOfSeveralScalarsCountsOnce() async {
        let model = await composer()
        model.update(subject: String(repeating: "e\u{301}", count: 70))
        model.enforceSubjectLimit()
        #expect(model.subjectCounter == "70/70")
        #expect(model.subject.unicodeScalars.count == 140)
    }

    @Test func aStoredDraftPastTheLimitOpensCut() async throws {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let long = String(repeating: "a", count: 80)
        try await drafts.save("texte", subject: long, for: newTopicTarget.draftContext, account: ComposerFixture.account)
        let model = await composer(.newTopic(newTopicTarget), drafts: drafts)
        #expect(model.subject == String(long.prefix(70)))
        #expect(model.text == "texte")
    }

    /// A first post whose title is already past the limit: cut on screen as legacy, but nothing the user did, so Send stays off and
    /// closing leaves no draft.
    @Test func aServedTitlePastTheLimitIsNoEdit() async throws {
        let link = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=6&post=9900001&numreponse=501&page=1&p=1")
        let target = try #require(EditTarget(link: link, post: 501, topic: TopicID(category: .forum(6), topic: 9_900_001)))
        let prefill = EditPrefill(text: "texte", subject: String(repeating: "a", count: 80), subcategories: nil, offersPoll: false)
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let model = ReplyComposerModel(
            editing: target, prefill: prefill, services: ComposerFixture.services(poster: ScriptedPoster([]), drafts: drafts),
            autosaveDelay: .seconds(60)
        )
        await model.start()
        model.enforceSubjectLimit()
        #expect(model.subject.count == 70)
        #expect(!model.canSend)
        await model.requestClose()
        #expect(await drafts.draft(for: model.target.draftContext, account: ComposerFixture.account) == nil)
        #expect(model.closeReason == .discardedDraft)
    }

    @Test func theEmptyFieldSaysWhatItIsFor() async {
        #expect(await composer().subjectPlaceholder == "Sujet du topic")
        #expect(await composer(.newPrivateMessage(newMessageTarget)).subjectPlaceholder == "Sujet du MP")
    }
}
