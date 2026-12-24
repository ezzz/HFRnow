import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1541: every short notice is cleared by a model-owned `ConfirmationAutoDismiss`, never by a view's `.task`, so VoiceOver
/// (which gives no reading time) keeps it until a tap or « Fermer », and a covered view cannot cut it short.
@MainActor
struct TransientNoticeTests {
    // MARK: The shared state

    @Test func aRepeatedTextIsANewNoticeAndAnOldSerialClearsNothing() {
        var state = MenuFeedbackState()
        state.show(ResultToastState(sentence: "Lien copié"))
        let first = state.serial
        state.show(ResultToastState(sentence: "Lien copié"))
        #expect(state.serial == first + 1)
        // `clear` mutates: `#expect` would call it on an immutable copy, so each result is read first.
        let oldSerialCleared = state.clear(serial: first)
        #expect(!oldSerialCleared)
        #expect(state.text == "Lien copié")
        let newSerialCleared = state.clear(serial: first + 1)
        #expect(newSerialCleared)
        #expect(state.text == nil)
        let hiddenCleared = state.clear(serial: first + 1)
        #expect(!hiddenCleared, "an already hidden notice reports no change")
    }

    /// Legacy's rule (`PostSuccessToastBanner.isError`, `MessagesView.swift:7527-7530` @ 87fe0d1c, #2051), on legacy's sentences.
    @Test func theSymbolFollowsLegacysWords() {
        for sentence in ["Erreur réseau", "Création d'AQ impossible", "Impossible d'enregistrer cette image.", "Erreur :/"] {
            #expect(!ResultToastState(sentence: sentence).isSuccess, "\(sentence)")
        }
        for sentence in ["Favori ajouté", "Bookmark créé", "Post déjà signalé", "Aucun autre post trouvé",
                         "Autorisez l'accès aux Photos pour enregistrer l'image.", "L'enregistrement dans Photos a échoué."] {
            #expect(ResultToastState(sentence: sentence).isSuccess, "\(sentence)")
        }
    }

    // MARK: The reader's one toast

    /// One toast at a time: the newest message takes the place of the other, whichever kind it is.
    @Test func theReadersNewestMessageReplacesTheOther() {
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), source: FakeTopicPages())
        #expect(reader.toast == nil)
        reader.showMenuFeedback("Favori ajouté")
        #expect(reader.toast == ResultToastState(text: "Favori ajouté", isSuccess: true))
        reader.showConfirmation("Hooray")
        #expect(reader.toast == ResultToastState(text: "Hooray", isSuccess: true) && reader.menuFeedback == nil)
        reader.showFailure(TopicReaderModel.replyDropped)
        #expect(reader.toast == ResultToastState(text: TopicReaderModel.replyDropped, isSuccess: false))
        #expect(reader.replyConfirmation == nil)
        reader.dismissToast()
        #expect(reader.toast == nil)
    }

    @Test func theReadersToastGoesAfterLegacysDelay() async {
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), source: FakeTopicPages())
        let sleeper = ManualSleeper()
        reader.menuFeedbackTimer.sleep = { try await sleeper.sleep($0) }
        reader.menuFeedbackTimer.isVoiceOverRunning = { false }
        reader.showMenuFeedback("Lien copié")
        await sleeper.waitUntilAsked(1)
        #expect(sleeper.asked == [.milliseconds(1_600)])
        await sleeper.finish(0)
        #expect(reader.toast == nil)
    }

    // MARK: The smiley picker

    private func picker(_ sleeper: ManualSleeper, voiceOver: Bool) -> SmileyPickerModel {
        let model = SmileyPickerModel(
            catalogue: [], store: AppSmileyFavoritesStore(persistence: InMemorySmallStorePersistence()), account: "user1",
            forumLoader: nil, ownLoader: nil
        )
        model.noticeTimer.sleep = { try await sleeper.sleep($0) }
        model.noticeTimer.isVoiceOverRunning = { voiceOver }
        return model
    }

    private func smiley() -> PickerSmiley {
        PickerSmiley(code: "[:fav]", imageURL: url("https://forum-images.hardware.fr/icones/fav.gif"))
    }

    @Test func aSmileyNoticeGoesByItselfAfterTheToastDelay() async {
        let sleeper = ManualSleeper()
        let model = picker(sleeper, voiceOver: false)
        await model.setFavorite(smiley(), true)
        await sleeper.waitUntilAsked(1)
        #expect(sleeper.asked == [ResultToastState.delay])
        #expect(model.notice == "Smiley ajouté aux favoris")
        await sleeper.finish(0)
        #expect(model.notice == nil)
    }

    @Test func aSmileyNoticeStaysWhileVoiceOverRuns() async {
        let sleeper = ManualSleeper()
        let model = picker(sleeper, voiceOver: true)
        await model.setFavorite(smiley(), true)
        for _ in 0..<20 { await Task.yield() }
        #expect(sleeper.asked.isEmpty, "no timer under VoiceOver")
        #expect(model.notice == "Smiley ajouté aux favoris")
        let serial = model.noticeSerial
        await model.setFavorite(smiley(), true)
        #expect(model.noticeSerial == serial + 1, "the same text twice is a new notice, announced again")
        model.clearNotice() // the tap on the capsule, or « Fermer »
        #expect(model.notice == nil)
    }

    // MARK: The title prompt sheet

    @Test func createIsOffWhileTheProblemSaysSomethingOrIsEmpty() {
        let problem = BookmarkActionModel.titleProblem
        #expect(TitlePromptSheet.isCreateDisabled("", problem: problem))
        #expect(TitlePromptSheet.isCreateDisabled("  \n", problem: problem))
        #expect(TitlePromptSheet.isCreateDisabled("Un titre 😀", problem: problem), "an emoji the storage cannot keep")
        #expect(!TitlePromptSheet.isCreateDisabled("Un titre", problem: problem))
    }
}
