import HFRNetwork
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// Issues #820 and #649: the reader's bottom bar at the end of a page (legacy `shouldShowBottomRefreshButton` and
/// `shouldPromoteBottomNextPageButton`, `MessagesView.swift:4972-4978` @ 87fe0d1c), its place beside a visible tab bar, and the
/// one refresh behind every "Actualiser". Topic and private conversation share this bar. The page has no pull (legacy has none).
@MainActor
struct ReaderBottomBarTests {
    private typealias State = ReaderBottomBar.State

    @Test func midPageTheBarShowsOnlyTheArrows() {
        let mid = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: false, voiceOver: false)
        #expect(mid == State(showsPageBubble: false, showsRefresh: false, canGoPrevious: true, canGoNext: true))
        #expect(mid.centre.isEmpty && mid.trailing == [.reply])
    }

    @Test func atTheEndOfAPageTheBubbleAndTheRefreshAppear() {
        #expect(ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: true, voiceOver: false, pageBubble: true)
            == State(showsPageBubble: true, showsRefresh: true, canGoPrevious: true, canGoNext: true, offersPageBubble: true,
                prominent: .next))
    }

    /// Issue #965: ‹ is greyed and disabled on the first page, › on the last, mid-page and at the end of the page alike; elsewhere
    /// both carry the accent. The filled pill of the end of a page is `State.prominent` (#1830), tested apart.
    @Test(arguments: [false, true])
    func theArrowsAreGreyedAtTheFirstAndLastPage(atPageEnd: Bool) {
        func state(_ page: Int, of max: Int) -> State {
            ReaderBottomBar.state(currentPage: page, maxPage: max, atPageEnd: atPageEnd, voiceOver: false)
        }
        let first = state(1, of: 5)
        #expect(!first.canGoPrevious && first.canGoNext)
        #expect(first.previousTint == .grey && first.nextTint == .accent)
        let middle = state(3, of: 5)
        #expect(middle.canGoPrevious && middle.canGoNext)
        #expect(middle.previousTint == .accent && middle.nextTint == .accent)
        let last = state(5, of: 5)
        #expect(last.canGoPrevious && !last.canGoNext)
        #expect(last.previousTint == .accent && last.nextTint == .grey)
        // A one-page topic has nowhere to go.
        let only = state(1, of: 1)
        #expect(only.previousTint == .grey && only.nextTint == .grey)
    }

    /// Hiding the bubble is visual only: with the option on, VoiceOver keeps the page menu anywhere on the page.
    @Test func voiceOverKeepsThePageBubbleMidPage() {
        let state = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: false, voiceOver: true, pageBubble: true)
        #expect(state.showsPageBubble)
        #expect(!state.showsRefresh)
    }

    /// Issue #961: the "N / M" bubble is its own pill between ‹ › (left) and refresh + reply (right).
    @Test func thePageBubbleIsItsOwnCentredPill() {
        let end = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: true, voiceOver: false, pageBubble: true)
        #expect(end.leading == [.previous, .next] && end.separatesArrows, "‹ and › are two pills at the end of the page (#965)")
        #expect(!ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: false, voiceOver: true, pageBubble: true).separatesArrows)
        #expect(end.centre == [.pageBubble])
        #expect(end.trailing == [.refresh, .reply])
        #expect(!end.trailing.contains(.pageBubble) && !end.leading.contains(.pageBubble))
        // VoiceOver mid-page: the same layout, the bubble still apart, with the reply alone on the right.
        let voiceOver = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: false, voiceOver: true, pageBubble: true)
        #expect(voiceOver.centre == [.pageBubble])
        #expect(voiceOver.trailing == [.reply])
        // Mid-page without VoiceOver and without a reply button: arrows only.
        let mid = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: false, voiceOver: false, showsReply: false)
        #expect(mid.centre.isEmpty && mid.trailing.isEmpty)
    }

    /// Issue #649: a Pro Max in landscape is regular width with the tab bar shown: the system bottom bar would sit under it.
    @Test func besideAVisibleTabBarTheControlsAreAStripAboveIt() {
        func placement(root tabBar: Bool, _ sizeClass: UserInterfaceSizeClass, selected: Bool = true) -> ReaderBottomBar.Placement {
            ReaderBottomBar.placement(
                rootHasTabBar: tabBar, tabBar: ReaderTabBar.visibility(sizeClass: sizeClass, isSelectedTab: selected)
            )
        }
        #expect(placement(root: true, .regular) == .inset)
        // Compact width hides the tab bar while the reader is open: the system bottom bar is free.
        #expect(placement(root: true, .compact) == .bottomBar)
        // The iPad sidebar root has no tab bar.
        #expect(placement(root: false, .regular) == .bottomBar)
        #expect(placement(root: false, .compact) == .bottomBar)
    }

    /// Legacy has no pull and no end-of-page hint in the reader: its bottom « Actualiser » button (`MessagesView.swift:5051-5058`).
    @Test func theReadersPageHasNoPullHint() async {
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic), page: 1), source: FakeTopicPages())
        await reader.onAppear()
        let html = reader.document?.html ?? ""
        #expect(!html.isEmpty)
        #expect(!html.contains("pull-hint") && !html.contains("Tirer vers le haut"))
    }

    @MainActor
    private final class Box {
        var atPageEnd = false
    }

    private struct Wired {
        let reader: TopicReaderModel
        let controller: ReaderWebController
        let pages: FakeTopicPages
        let box: Box
        let token: Int
    }

    private func wired() async throws -> Wired {
        let pages = FakeTopicPages()
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic), page: 2), title: "Sujet", source: pages)
        await reader.onAppear()
        let controller = ReaderWebController(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            autoLoadsThirdPartyImages: { false }
        )
        let box = Box()
        let binding = Binding(get: { box.atPageEnd }, set: { box.atPageEnd = $0 })
        ReaderRefresh.wirePageEnd(of: controller, model: reader, atPageEnd: binding)
        return Wired(reader: reader, controller: controller, pages: pages, box: box, token: try #require(reader.document?.token))
    }

    @Test func thePageEndFollowsTheShownDocumentOnly() async throws {
        let setup = try await wired()
        let (controller, box, token) = (setup.controller, setup.box, setup.token)
        controller.events.pageEnd(true, token + 1)
        #expect(!box.atPageEnd, "a late report of another document changes nothing")
        controller.events.pageEnd(true, token)
        #expect(box.atPageEnd)
        controller.events.pageEnd(false, token)
        #expect(!box.atPageEnd)
    }
}
