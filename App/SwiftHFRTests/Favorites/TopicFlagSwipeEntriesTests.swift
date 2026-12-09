import Foundation
import SwiftUI
import Testing
@testable import SwiftHFR

/// #1691: the trailing swipe has no super favourite button (it stays in the menu and the VoiceOver actions), and its removal is red.
struct TopicFlagSwipeEntriesTests {
    private typealias Buttons = TopicFlagButtons

    @Test func aFavouriteOffersOnlyRetirerDesFavoris() {
        let state = TopicRowFlagState(canRemove: true, isFavorite: true, canToggleSuper: true)
        #expect(Buttons.swipeEntries(state) == [.remove])
        #expect(state.removeTitle == "Retirer des favoris")
    }

    @Test func aRowThatIsNoFavouriteOffersAddThenLegacySupprimer() {
        let state = TopicRowFlagState(canAdd: true, canRemove: true, canToggleSuper: true)
        #expect(Buttons.swipeEntries(state) == [.add, .remove])
    }

    @Test func aRowThatOnlyCanBeAddedOffersAdd() {
        #expect(Buttons.swipeEntries(TopicRowFlagState(canAdd: true, canToggleSuper: true)) == [.add])
    }

    /// The search results (cookie-less: no favourite state) kept only the super favourite in their swipe; now they have none.
    @Test func aRowWithOnlyTheSuperFavouriteHasNoSwipe() {
        #expect(Buttons.swipeEntries(TopicRowFlagState(canToggleSuper: true, isMarkedSuper: true)).isEmpty)
    }

    @Test func theRemovalIsDestructiveAndTheAdditionIsNot() {
        #expect(Buttons.SwipeEntry.remove.role == .destructive)
        #expect(Buttons.SwipeEntry.add.role == nil)
    }
}

/// The drawn swipe takes its buttons from `swipeEntries` only: a button written into `swipe(_:_:)` would bypass the tests above.
struct TopicFlagSwipeSourceTests {
    @Test func theSwipeDrawsOnlySwipeEntriesAndNeverTheSuperFavourite() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Navigation/TopicListView+FlagButtons.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        let start = try #require(text.range(of: "func swipe(_ topic: TopicSummary, _ state: TopicRowFlagState)"))
        let end = try #require(text.range(of: "/// The trailing swipe, its state read", range: start.upperBound..<text.endIndex))
        let body = String(text[start.upperBound..<end.lowerBound])
        #expect(body.contains("Self.swipeEntries(state)"))
        #expect(!body.contains("uperFavorite"), "the super favourite is not a swipe button (#1691)")
    }
}
