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
