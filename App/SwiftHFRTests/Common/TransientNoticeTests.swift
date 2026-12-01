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
        state.show("Lien copié")
        let first = state.serial
        state.show("Lien copié")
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
        #expect(sleeper.asked == [MenuFeedbackState.noticeDelay])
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

    // MARK: The image viewer

    private func viewer(_ sleeper: ManualSleeper, voiceOver: Bool) -> ImageViewerModel {
        let shown = url("https://reho.st/thumb/0.jpg")
        let full = url("https://reho.st/0.jpg")
        let model = ImageViewerModel(
            images: [GalleryImage(shown: shown, full: full, allowsThirdParty: true)], index: 0,
            services: ImageViewerServices(
                load: { _, _ in ViewerImage(data: Data([1]), mimeType: "image/png") }, save: { _ in }, copy: { _ in }
            )
        )
        model.feedbackTimer.sleep = { try await sleeper.sleep($0) }
        model.feedbackTimer.isVoiceOverRunning = { voiceOver }
        return model
    }

    @Test func theViewerBannerGoesByItselfAfterTheToastDelay() async {
        let sleeper = ManualSleeper()
        let model = viewer(sleeper, voiceOver: false)
        model.copyLink()
        await sleeper.waitUntilAsked(1)
        #expect(sleeper.asked == [MenuFeedbackState.noticeDelay])
        #expect(model.feedback == "Lien copié")
        await sleeper.finish(0)
        #expect(model.feedback == nil)
    }

    @Test func theViewerBannerStaysWhileVoiceOverRuns() async {
        let sleeper = ManualSleeper()
        let model = viewer(sleeper, voiceOver: true)
        model.copyLink()
        for _ in 0..<20 { await Task.yield() }
        #expect(sleeper.asked.isEmpty)
        #expect(model.feedback == "Lien copié")
        model.dismissFeedback()
        #expect(model.feedback == nil)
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
