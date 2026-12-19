import Foundation
import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// The reply draft: per topic and account, restored, saved while typing (debounced) and when the app leaves the
/// foreground, kept or discarded on close as the user chooses, never written before it was read.
@MainActor
struct ReplyComposerDraftTests {
    @Test func theTopicDraftOfTheCurrentAccountIsRestored() async throws {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        try await drafts.save("Brouillon de user1", for: replyTarget.draftContext, account: "user1")
        try await drafts.save("Brouillon de user2", for: replyTarget.draftContext, account: "user2")
        let other = TopicID(category: .forum(13), topic: 6510)
        try await drafts.save("Autre sujet", for: .reply(topic: other, page: 1), account: "user1")
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        #expect(!composer.canEdit)
        await composer.start()
        #expect(composer.text == "Brouillon de user1")
        #expect(composer.canEdit)
    }

    @Test func typingSavesTheDraftOnceAfterAPause() async {
        let persistence = CountingDraftPersistence()
        let drafts = DraftStore(persistence: persistence)
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts, autosaveDelay: .milliseconds(50))
        await composer.start()
        composer.update(text: "a")
        composer.update(text: "ab")
        composer.update(text: "abc")
        #expect(persistence.saves == 0)
        await composer.waitForAutosave()
        #expect(persistence.saves == 1)
        #expect(await ComposerFixture.storedText(drafts) == "abc")
    }

    @Test func theDraftSurvivesAKillOfTheApp() async throws {
        let directory = URL.temporaryDirectory.appending(path: "LOT-084-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "drafts.json")
        let before = ComposerFixture.model(
            poster: ScriptedPoster([]), drafts: DraftStore(persistence: FileDraftPersistence(fileURL: file)),
            autosaveDelay: .milliseconds(10)
        )
        await before.start()
        before.update(text: "Écrit avant le kill")
        await before.waitForAutosave()
        // A new process: a new store over the same file, a new sheet.
        let after = ComposerFixture.model(
            poster: ScriptedPoster([]), drafts: DraftStore(persistence: FileDraftPersistence(fileURL: file))
        )
        await after.start()
        #expect(after.text == "Écrit avant le kill")
    }

    @Test func goingToTheBackgroundWritesThePendingDraftNow() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        await composer.start()
        composer.update(text: "Avant l’appel")
        await composer.flushDraft()
        #expect(await ComposerFixture.storedText(drafts) == "Avant l’appel")
    }

    @Test func nothingIsWrittenBeforeTheDraftWasRead() async throws {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        try await drafts.save("Ancien brouillon", for: replyTarget.draftContext, account: ComposerFixture.account)
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        composer.update(text: "")
        await composer.flushDraft()
        await composer.requestClose()
        #expect(composer.closeReason == .keptDraft)
        #expect(await ComposerFixture.storedText(drafts) == "Ancien brouillon")
    }

    /// #1943: « Fermer » asks nothing and keeps the text, as legacy's dismiss (`AnswerView.swift:603-619` @ 87fe0d1c).
    @Test func closingWithTextKeepsTheDraftWithoutAsking() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        await composer.start()
        composer.update(text: "À garder")
        await composer.requestClose()
        #expect(composer.closeReason == .keptDraft)
        #expect(await ComposerFixture.storedText(drafts) == "À garder")
    }

    @Test func closingRightAfterTypingKeepsTheLastTextAndNoLateWriteFollows() async throws {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        try await drafts.save("Ancien", for: replyTarget.draftContext, account: ComposerFixture.account)
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts, autosaveDelay: .milliseconds(20))
        await composer.start()
        composer.update(text: "Nouveau")
        await composer.requestClose()
        // Returns at once when the close settled the autosave; waits for the pending write, so a late one shows below.
        await composer.waitForAutosave()
        #expect(composer.closeReason == .keptDraft)
        #expect(await ComposerFixture.storedText(drafts) == "Nouveau")
    }

    @Test func closingAnEmptiedTextRemovesTheDraft() async throws {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        try await drafts.save("Ancien", for: replyTarget.draftContext, account: ComposerFixture.account)
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        await composer.start()
        composer.update(text: "")
        await composer.requestClose()
        #expect(composer.closeReason == .discardedDraft)
        #expect(await ComposerFixture.storedText(drafts) == nil)
    }

    /// #1182: an undecodable drafts file is set aside by the store; the first composer says so, the next ones do not.
    @Test func draftsSetAsideAreAnnouncedOnce() async throws {
        let directory = URL.temporaryDirectory.appending(path: "Drafts-1182-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "drafts.json")
        try Data("not json".utf8).write(to: file)
        let drafts = DraftStore(persistence: FileDraftPersistence(fileURL: file))
        let first = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts, autosaveDelay: .milliseconds(10))
        await first.start()
        #expect(first.draftsNotice == ReplyComposerModel.draftsSetAsideNotice)
        // Not a failure, and a working save keeps it on screen.
        #expect(first.draftWarning == nil)
        first.update(text: "Bonjour")
        await first.waitForAutosave()
        #expect(first.draftsNotice == ReplyComposerModel.draftsSetAsideNotice && first.draftWarning == nil)
        let second = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        await second.start()
        #expect(second.draftsNotice == nil)
    }

    @Test func aFailedDraftWriteIsReportedAndTheTextStays() async {
        let persistence = CountingDraftPersistence()
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: DraftStore(persistence: persistence))
        await composer.start()
        persistence.failSaves(true)
        composer.update(text: "Disque plein")
        await composer.flushDraft()
        #expect(composer.draftWarning != nil)
        #expect(composer.text == "Disque plein")
        persistence.failSaves(false)
        await composer.flushDraft()
        #expect(composer.draftWarning == nil)
    }

    @Test func checkingTheTopicWithADraftThatCannotBeWrittenLeavesTheSheetOpen() async {
        let persistence = CountingDraftPersistence()
        let poster = ScriptedPoster([.failure(.unconfirmed(.transport(.timedOut)))])
        let composer = ComposerFixture.model(poster: poster, drafts: DraftStore(persistence: persistence))
        await composer.start()
        composer.update(text: "Peut-être postée")
        persistence.failSaves(true)
        await composer.send()
        #expect(poster.calls.count == 1)
        await composer.checkTopic()
        #expect(composer.closeReason == nil)
        #expect(composer.mayHavePosted)
        persistence.failSaves(false)
        await composer.checkTopic()
        #expect(composer.closeReason == .checkTopic)
    }

    /// A store that refuses the write does not hold the sheet open (#1943: no « Fermer sans enregistrer » exit, legacy closes):
    /// « Fermer » closes without keeping the text, the stored draft stays as it was and no write lands afterwards.
    @Test func closingWithADraftThatCannotBeWrittenClosesAndWritesNothingAfterwards() async throws {
        let persistence = CountingDraftPersistence()
        let drafts = DraftStore(persistence: persistence)
        try await drafts.save("Ancien", for: replyTarget.draftContext, account: ComposerFixture.account)
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts, autosaveDelay: .milliseconds(20))
        await composer.start()
        persistence.failSaves(true)
        composer.update(text: "Nouveau")
        await composer.requestClose()
        #expect(composer.closeReason == .closedWithoutSaving)
        #expect(!composer.canEdit)
        // The store works again: the autosave scheduled by the last keystroke must not land after the close.
        persistence.failSaves(false)
        await composer.waitForAutosave()
        await composer.flushDraft()
        #expect(await ComposerFixture.storedText(drafts) == "Ancien")
    }

    @Test func aStoreThatRefusesEveryWriteStillLetsTheSheetClose() async {
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: DraftStore(persistence: UnreadableDraftPersistence()))
        await composer.start()
        composer.update(text: "Sans brouillon")
        await composer.requestClose()
        #expect(composer.closeReason == .closedWithoutSaving)
    }

    @Test func aWhitespaceOnlyTextLeavesNoDraft() async throws {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        try await drafts.save("Ancien", for: replyTarget.draftContext, account: ComposerFixture.account)
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        await composer.start()
        composer.update(text: " \n\t ")
        await composer.flushDraft()
        #expect(await ComposerFixture.storedText(drafts) == nil)
    }

    @Test func anUnreadableDraftFileIsReportedAndTheEditorStillWorks() async {
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: DraftStore(persistence: UnreadableDraftPersistence()))
        await composer.start()
        #expect(composer.draftWarning != nil)
        #expect(composer.canEdit)
        composer.update(text: "Quand même")
        #expect(composer.canSend)
    }
}

/// A smiley chosen in the picker goes into the text like typing (LOT-104): draft saved, refused while the editor is not ready.
@MainActor
struct ReplyComposerSmileyTests {
    @Test func aSmileyIsInsertedOverTheSelectionAndSavedAsDraft() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let composer = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts, autosaveDelay: .milliseconds(1))
        await composer.start()
        composer.update(text: "Salut toi")
        let formatting = ComposerFormattingModel(composer: composer, clipboard: EmptyClipboard())
        formatting.selectedRange = NSRange(location: 5, length: 0)
        formatting.beginPick()
        #expect(formatting.insert(smiley: ":)"))
        #expect(composer.text == "Salut :)  toi")
        #expect(formatting.selectedRange == NSRange(location: 9, length: 0))
        await composer.waitForAutosave()
        #expect(await ComposerFixture.storedText(drafts) == "Salut :)  toi")
    }

    @Test func aSmileyIsNotInsertedBeforeTheDraftIsRead() {
        let composer = ComposerFixture.model(poster: ScriptedPoster([]))
        let formatting = ComposerFormattingModel(composer: composer, clipboard: EmptyClipboard())
        formatting.selectedRange = NSRange(location: 0, length: 0)
        formatting.beginPick()
        #expect(!formatting.insert(smiley: ":)"))
        #expect(composer.text.isEmpty)
    }
}
