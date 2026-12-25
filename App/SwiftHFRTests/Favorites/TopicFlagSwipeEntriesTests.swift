import Foundation
import SwiftUI
import Testing
@testable import SwiftHFR

/// The trailing swipe of a row is legacy's (#1904): « Supprimer » alone, only on a flagged row (`MainWindow.swift:761-770`,
/// `Favorites.swift:1198-1211` @ 87fe0d1c); no « Ajouter aux favoris », no super favourite, no « Retirer des favoris ».
struct TopicFlagSwipeEntriesTests {
    private typealias Buttons = TopicFlagButtons

    @Test func theSwipeIsNamedSupprimerWhateverTheFlag() {
        #expect(Buttons.swipeTitle(TopicRowFlagState(canRemove: true)) == "Supprimer")
        #expect(Buttons.removeTitle == "Supprimer", "the menu and VoiceOver say the same (#2053)")
    }

    /// Legacy's words and icons (`Favorites.swift:1154-1157` @ 87fe0d1c, #2053).
    @Test func theSuperFavouriteEntryFollowsTheRow() {
        let plain = TopicRowFlagState(canToggleSuper: true), marked = TopicRowFlagState(canToggleSuper: true, isSuper: true)
        #expect(plain.superTitle == "Super favori" && plain.superSymbol == "star")
        #expect(marked.superTitle == "Retirer super favori" && marked.superSymbol == "star.slash")
    }

    @Test func theSwipeSaysSuppressionWhileTheRemovalRuns() {
        #expect(Buttons.swipeTitle(TopicRowFlagState(canRemove: true, isRemoving: true)) == "Suppression...")
    }
}

/// The drawn swipe is the one removal button and nothing else: a button added to `swipe(_:_:)` fails here.
struct TopicFlagSwipeSourceTests {
    @Test func theSwipeDrawsOnlyTheRemovalButton() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Navigation/TopicListView+FlagButtons.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        let start = try #require(text.range(of: "func swipe(_ topic: TopicSummary, _ state: TopicRowFlagState)"))
        let end = try #require(text.range(of: "/// The swipes for VoiceOver", range: start.upperBound..<text.endIndex))
        let body = String(text[start.upperBound..<end.lowerBound])
        #expect(body.contains("state.canRemove"))
        #expect(body.matches(of: /Button\(/).count == 1, "one button")
        #expect(!body.contains("uperFavorite") && !body.contains("addFavorite"), "no super favourite or addition in the swipe")
    }
}
