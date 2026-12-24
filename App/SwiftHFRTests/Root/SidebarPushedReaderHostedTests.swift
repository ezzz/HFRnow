import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #2017: the scenarios of `SidebarDetailHostedTests` where a new reader takes the detail column while a link's reader is pushed there,
/// over and over in one window. The pushed reader stayed about one time in four on iOS 26 once the push had ended, as for a user, so
/// a single round passed most of the time.
extension SidebarDetailHostedTests {
    private static let rounds = 2...9

    /// What a round leaves over the root before the new reader is opened.
    private enum Pushed: CaseIterable {
        /// One reader, its push ended.
        case one
        /// One reader, its push maybe still in flight.
        case oneInFlight
        /// The reader of a link of the pushed reader too, both pushes ended.
        case two

        static func of(round: Int) -> Pushed { allCases[round % allCases.count] }
    }

    /// Follows a link of `reader`, which shows `title`, to page 40 (and from there to page 41), as `pushed` says.
    private func push(
        _ pushed: Pushed, over reader: TopicReaderModel, titled title: String, of topic: TopicID, in window: UIWindow
    ) async throws {
        let isAlone = await settle(window) { reader.page != nil && stack(topped: title, in: window) == [title] }
        try #require(isAlone, "\(title) is not alone: \(stacks(in: window))")
        var top = reader
        for depth in 1...(pushed == .two ? 2 : 1) {
            top.follow(ReaderTarget(source: .topic(topic), page: 39 + depth))
            top = try #require(top.linkedReader)
            let shown = await settle(window) {
                top.page != nil && stack(topped: "Sujet \(topic.topic) p\(39 + depth)", in: window)?.count == depth + 1
                    && (pushed == .oneInFlight || isIdle(window))
            }
            try #require(shown, "link \(depth) over \(title), \(pushed): \(stacks(in: window))")
        }
    }

    @Test(arguments: [RootTab.favorites, .categories])
    func everyRowMenuPageDropsThePushedReader(tab: RootTab) async throws {
        let hosted = try host(initial: .tab(tab))
        defer { hosted.window.isHidden = true }
        let (window, root) = (hosted.window, hosted.root)
        let navigation = tab == .favorites ? root.favorites : root.categories
        if tab == .categories {
            navigation.selectedSource = .forum(.forum(13), title: "Catégorie 13")
        }
        let topic = try #require(favoriteTopic(1).topicID)
        navigation.selectedTopic = favoriteTopic(1)
        var title = "Sujet 1 p1"
        for page in Self.rounds {
            let reader = try #require(navigation.reader(for: favoriteTopic(1)))
            try await push(.of(round: page), over: reader, titled: title, of: topic, in: window)
            navigation.open(favoriteTopic(1), at: TopicOpening(target: ReaderTarget(source: .topic(topic), page: page)))
            title = "Sujet 1 p\(page)"
        }
        #expect(await settle(window) { stack(topped: title, in: window) == [title] }, "\(stacks(in: window))")
    }

    @Test func everyMPRowMenuPageDropsThePushedReader() async throws {
        let hosted = try host(initial: .tab(.messages))
        defer { hosted.window.isHidden = true }
        let (window, messages) = (hosted.window, hosted.root.messages)
        let topic = TopicID(category: .privateMessages, topic: 4242)
        let thread = messageThread(4242)
        messages.selected = thread
        var title = "Sujet 4242 p1"
        for page in Self.rounds {
            let reader = try #require(messages.reader(for: thread))
            try await push(.of(round: page), over: reader, titled: title, of: topic, in: window)
            messages.open(thread, at: TopicOpening(target: ReaderTarget(source: .topic(topic), page: page)))
            title = "Sujet 4242 p\(page)"
        }
        #expect(await settle(window) { stack(topped: title, in: window) == [title] }, "\(stacks(in: window))")
    }

    @Test(arguments: [PlusEntry.qualityAlerts, .bookmarks])
    func everyRowBesideTheListDropsThePushedReader(entry: PlusEntry) async throws {
        let hosted = try host(initial: .plus(entry))
        defer { hosted.window.isHidden = true }
        let (window, root) = (hosted.window, hosted.root)
        let open = RootSidebarView.detailOpener(model: root, environment: hosted.environment, entry: entry)
        var topic = TopicID(category: .forum(13), topic: 1)
        open(ReaderTarget(source: .topic(topic)), title: "Sujet 1")
        for number in Self.rounds {
            let reader = try #require(root.detailReaders[entry])
            try await push(.of(round: number), over: reader, titled: "Sujet \(topic.topic) p1", of: topic, in: window)
            topic = TopicID(category: .forum(13), topic: number)
            open(ReaderTarget(source: .topic(topic)), title: "Sujet \(number)")
        }
        let title = "Sujet \(topic.topic) p1"
        #expect(await settle(window) { stack(topped: title, in: window) == [title] }, "\(stacks(in: window))")
    }

    /// Bookmarks and Alertes Qualitay share the detail column's stack. With a link's reader pushed in both, a switch goes from one
    /// pushed reader to the other without a pop: the one shown must be a view of its own, which loads its page.
    @Test func aSwitchBetweenBookmarksAndAlertsShowsEachOnesPushedReader() async throws {
        let hosted = try host(initial: .plus(.bookmarks))
        defer { hosted.window.isHidden = true }
        let (window, root) = (hosted.window, hosted.root)
        var linked: [PlusEntry: TopicReaderModel] = [:]
        for (entry, number) in [(PlusEntry.bookmarks, 5), (.qualityAlerts, 6)] {
            let topic = TopicID(category: .forum(13), topic: number)
            let open = RootSidebarView.detailOpener(model: root, environment: hosted.environment, entry: entry)
            open(ReaderTarget(source: .topic(topic)), title: "Sujet \(number)")
            let reader = try #require(root.detailReaders[entry])
            if entry == .bookmarks {
                try await push(.one, over: reader, titled: "Sujet 5 p1", of: topic, in: window)
            } else {
                // Not on screen yet: its pushed reader has loaded nothing.
                reader.follow(ReaderTarget(source: .topic(topic), page: 40))
            }
            linked[entry] = try #require(reader.linkedReader)
        }
        let alerts = try #require(linked[.qualityAlerts])
        try #require(alerts.page == nil)
        for (entry, number) in [(PlusEntry.qualityAlerts, 6), (.bookmarks, 5), (.qualityAlerts, 6)] {
            root.selectedDestination = .plus(entry)
            let expected = ["Sujet \(number) p1", "Sujet \(number) p40"]
            let shown = await settle(window) { stack(topped: expected[1], in: window) == expected && isIdle(window) }
            #expect(shown, "\(entry): \(stacks(in: window)), loaded \(linked[entry]?.page != nil)")
        }
    }
}
