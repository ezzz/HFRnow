import Foundation
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// Keyboard emoji refused while typing, legacy's rule @ 87fe0d1c (`AnswerView.swift:3292-3297`, `:3367-3373`, #437).
@MainActor
struct KeyboardEmojiTests {
    private func composer(
        drafts: DraftStore = DraftStore(persistence: InMemoryDraftPersistence()), poster: ScriptedPoster = ScriptedPoster([])
    ) async -> ReplyComposerModel {
        let model = ReplyComposerModel(
            composing: .reply(replyTarget), services: ComposerFixture.services(poster: poster, drafts: drafts), autosaveDelay: .seconds(60)
        )
        await model.start()
        return model
    }

    /// Inside the BMP too (✅, ⚡), a skin tone base alone (☝, ✌) or with its tone, a flag, a joined sequence, one emoji in a paste.
    @Test(arguments: ["😀", "✅", "⚡", "☝", "✌️", "👍🏽", "🇫🇷", "👨‍👩‍👧", "Bravo 😀 à tous", "ligne\n✅ faite"])
    func anInsertionWithAKeyboardEmojiIsRefusedWhole(insertion: String) async {
        let model = await composer()
        model.type("Bonjour ")
        #expect(model.type("Bonjour " + insertion))
        #expect(model.text == "Bonjour ")
        #expect(model.history.undoCount == 1, "a refused insertion is no step")
        #expect(model.errorMessage == nil, "refused silently")
    }

    /// 🌶 and 𝒜 are outside the BMP but not shown as emoji by default: legacy lets them in, the send-time check refuses them.
    @Test(arguments: ["é", "Où ça ? À l’œuvre… « déjà » 10 €", "❤", "★", "©", "1", "🌶", "𝒜", "\n"])
    func anythingElseIsTyped(insertion: String) async {
        let model = await composer()
        #expect(!model.type("Bonjour " + insertion))
        #expect(model.text == "Bonjour " + insertion)
        #expect(model.editorText == model.text)
    }

    @Test func whatTheRuleLetsThroughIsStillRefusedAtSend() async {
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let model = await composer(poster: poster)
        model.type("Piment 🌶")
        await model.send()
        #expect(poster.calls.isEmpty)
        #expect(model.errorMessage == ComposerMessages.unsupported(["🌶"]))
    }

    /// An emoji already in the text (a quote, a draft) stops neither a deletion nor typing around it.
    @Test func deletingAndTypingAroundAnEmojiAlreadyThereAreAccepted() async {
        let model = await composer()
        model.update(text: "a ✅ b")
        #expect(!model.type("a ✅ bc"))
        #expect(!model.type("xa ✅ bc"))
        #expect(!model.type("xa ✅"))
        #expect(!model.type("xa "))
        #expect(!model.type(""))
        #expect(model.text.isEmpty)
    }

    @Test func undoBringsAnEmojiBack() async {
        let model = await composer()
        model.update(text: "a ✅")
        model.type("")
        model.undo()
        #expect(model.text == "a ✅")
        #expect(model.refusedText == nil)
    }

    /// The editor goes to the refused text and back: a value that never moved would leave the emoji on screen.
    @Test func theEditorIsGivenTheRealTextAndSelectionBack() async {
        let model = await composer()
        let formatting = ComposerFormattingModel(composer: model, clipboard: SystemClipboard())
        model.type("Bonjour toi")
        formatting.selectedRange = NSRange(location: 8, length: 3)
        let revision = formatting.cursorRevision
        formatting.type("Bonjour ✅")
        #expect(model.editorText == "Bonjour ✅")
        #expect(model.text == "Bonjour toi")
        // The editor reports its caret after what it inserted, before it takes the text back.
        formatting.selectedRange = NSRange(location: 9, length: 0)
        formatting.dropRefusedInsertion()
        #expect(model.editorText == "Bonjour toi")
        #expect(formatting.selectedRange == NSRange(location: 8, length: 3))
        #expect(formatting.cursorRevision == revision + 1)
        formatting.dropRefusedInsertion()
        #expect(formatting.cursorRevision == revision + 1, "nothing refused, nothing moves")
    }

    @Test func theSelectionGivenToTheEditorIsTheRange() {
        let text = "é😀 ok"
        let range = NSRange(location: 4, length: 2)
        let given = ComposerEditorCard.selection(range, in: text)
        #expect(ComposerEditorCard.syncedRange(given, current: NSRange(), in: text) == range)
        let past = ComposerEditorCard.selection(NSRange(location: 5, length: 9), in: text)
        #expect(ComposerEditorCard.syncedRange(past, current: NSRange(), in: text) == NSRange(location: 5, length: 1))
    }

    @Test func aRefusedInsertionIsNotInTheDraft() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let model = await composer(drafts: drafts)
        model.type("Bonjour")
        model.type("Bonjour 😀")
        await model.flushDraft()
        #expect(await drafts.draft(for: replyTarget.draftContext, account: ComposerFixture.account)?.text == "Bonjour")
    }
}
