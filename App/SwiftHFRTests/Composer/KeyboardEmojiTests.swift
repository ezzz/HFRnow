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

    /// Whether the model refused `text`, the caret at the end of what it holds.
    private func refuses(_ text: String, _ model: ReplyComposerModel) -> Bool {
        model.type(text, selection: NSRange(location: model.text.utf16.count, length: 0))
        defer { _ = model.takeRefusedInsertion() }
        return model.refused != nil
    }

    /// Inside the BMP too (✅, ⚡), a skin tone base alone (☝, ✌) or with its tone, a flag, a joined sequence, one emoji in a paste.
    @Test(arguments: ["😀", "✅", "⚡", "☝", "✌️", "👍🏽", "🇫🇷", "👨‍👩‍👧", "Bravo 😀 à tous", "ligne\n✅ faite"])
    func anInsertionWithAKeyboardEmojiIsRefusedWhole(insertion: String) async {
        let model = await composer()
        #expect(!refuses("Bonjour ", model))
        #expect(refuses("Bonjour " + insertion, model))
        #expect(model.text == "Bonjour ")
        #expect(model.history.undoCount == 1, "a refused insertion is no step")
        #expect(model.errorMessage == nil, "refused silently")
    }

    /// 🌶 and 𝒜 are outside the BMP but not shown as emoji by default: legacy lets them in, the send-time check refuses them.
    @Test(arguments: ["é", "Où ça ? À l’œuvre… « déjà » 10 €", "❤", "★", "©", "1", "🌶", "𝒜", "\n"])
    func anythingElseIsTyped(insertion: String) async {
        let model = await composer()
        #expect(!refuses("Bonjour " + insertion, model))
        #expect(model.text == "Bonjour " + insertion)
        #expect(model.editorText == model.text)
    }

    @Test func whatTheRuleLetsThroughIsStillRefusedAtSend() async {
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let model = await composer(poster: poster)
        #expect(!refuses("Piment 🌶", model))
        await model.send()
        #expect(poster.calls.isEmpty)
        #expect(model.errorMessage == ComposerMessages.unsupported(["🌶"]))
    }

    /// An emoji already in the text (a quote, a draft) stops neither a deletion nor typing around it.
    @Test func deletingAndTypingAroundAnEmojiAlreadyThereAreAccepted() async {
        let model = await composer()
        model.update(text: "a ✅ b")
        #expect(!refuses("a ✅ bc", model))
        #expect(!refuses("xa ✅ bc", model))
        #expect(!refuses("xa ✅", model))
        #expect(!refuses("xa ", model))
        #expect(!refuses("", model))
        #expect(model.text.isEmpty)
    }

    @Test func undoBringsAnEmojiBack() async {
        let model = await composer()
        model.update(text: "a ✅")
        #expect(!refuses("", model))
        model.undo()
        #expect(model.text == "a ✅")
        #expect(model.refused == nil)
    }

    /// The system's undo (shake, three fingers, ⌘Z) reaches the composer as any change of the text.
    @Test func theSystemUndoOfADeletionBringsAnEmojiBack() async {
        let model = await composer()
        model.update(text: "citation ✅ fin")
        #expect(!refuses("citation  fin", model))
        #expect(!refuses("citation", model))
        #expect(!refuses("citation  fin", model))
        #expect(!refuses("citation ✅ fin", model))
        #expect(model.text == "citation ✅ fin")
        #expect(refuses("citation ✅ fin ✅", model), "one more is an insertion")
    }

    /// One change touching two places around an emoji already there (a rewrite, a passage moved) adds none.
    @Test func aChangeAroundAnEmojiAlreadyThereIsAccepted() async {
        let model = await composer()
        model.update(text: "un ✅ deux")
        #expect(!refuses("Un ✅ trois", model))
        #expect(!refuses("trois Un ✅", model))
        #expect(refuses("trois Un 😀", model), "another emoji in its place is an insertion")
    }

    /// The editor goes to the refused text and back: a value that never moved would leave the emoji on screen.
    @Test func theEditorIsGivenTheRealTextAndSelectionBack() async {
        let model = await composer()
        let formatting = ComposerFormattingModel(composer: model, clipboard: SystemClipboard())
        model.update(text: "Bonjour toi")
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

    /// The texts decide where the insertion was; a selection the view has not reported yet does not move the caret.
    @Test(arguments: [
        ("Bonjour toi", "Bonjour✅ toi", NSRange(location: 11, length: 0), NSRange(location: 7, length: 0)),
        ("Bonjour toi", "Bonjour✅ toi", NSRange(location: 7, length: 0), NSRange(location: 7, length: 0)),
        ("Bonjour toi", "Bonjour ✅", NSRange(location: 0, length: 0), NSRange(location: 8, length: 3)),
        ("", "✅", NSRange(location: 4, length: 2), NSRange(location: 0, length: 0)),
        ("é😀 ok", "é😀✅ ok", NSRange(location: 0, length: 0), NSRange(location: 3, length: 0)),
        // « b✅ » pasted before the b: the texts alone would say after it.
        ("ab", "ab✅b", NSRange(location: 1, length: 0), NSRange(location: 1, length: 0))
    ])
    func theReplacedRangeComesFromTheTexts(old: String, new: String, selection: NSRange, expected: NSRange) {
        #expect(KeyboardEmoji.replacedRange(from: old, to: new, selection: selection) == expected)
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
        #expect(!refuses("Bonjour", model))
        #expect(refuses("Bonjour 😀", model))
        await model.flushDraft()
        #expect(await drafts.draft(for: replyTarget.draftContext, account: ComposerFixture.account)?.text == "Bonjour")
    }
}
