import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// What the empty state says per reason on the lists that share it (#1543).
@MainActor
struct EmptyReasonViewTests {
    private func view(_ reason: EmptyReason, _ texts: EmptyReasonTexts) -> EmptyReasonView {
        EmptyReasonView(reason: reason, texts: texts, refresh: {})
    }

    @Test func aTopicListSaysNothingIsThereOrShowsHFRsNotice() {
        let nothing = view(.nothing, .topics)
        #expect(nothing.title == "Aucun sujet" && nothing.symbol == "tray" && nothing.message == nil)
        let notice = view(.notice("Aucun sujet dans cette catégorie."), .topics)
        #expect(notice.title == "Rien à afficher" && notice.message == "Aucun sujet dans cette catégorie.")
    }

    @Test func theLoginWallIsALockOnEveryListWithItsOwnSentenceWhenHFRGaveNone() {
        let topics = view(.signInRequired(nil), .topics)
        #expect(topics.title == "Connexion requise" && topics.symbol == "lock")
        #expect(topics.message == "Connecte-toi pour voir cette liste.")
        let messages = view(.signInRequired(nil), .messages)
        #expect(messages.symbol == "lock" && messages.message == "Connecte-toi pour lire tes messages privés.")
        #expect(view(.signInRequired("Il faut être connecté."), .topics).message == "Il faut être connecté.")
    }

    @Test func anEmptyMessagesListSaysSo() {
        #expect(view(.nothing, .messages).title == "Aucun message privé")
        #expect(view(.nothing, .messages).symbol == "envelope")
    }
}
