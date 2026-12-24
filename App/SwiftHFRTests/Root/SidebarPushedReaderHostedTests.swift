import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #2017: the scenarios of `SidebarDetailHostedTests` where a new reader takes the detail column while a link's reader is pushed there,
/// several times over, each in a new window. On iOS 26 the pushed reader stayed about one time in four, so a single round passed most
/// of the time. A new window matters: ten rounds in one window passed on the code that had the defect.
extension SidebarDetailHostedTests {
    /// What is over the root before the new reader is opened.
    enum Pushed {
        /// One reader, its push ended.
        case one
        /// One reader, its push maybe still in flight.
        case oneInFlight
        /// The reader of a link of the pushed reader too, both pushes ended.
        case two
    }

    /// One list, its reader on screen, and what opens the next reader from the list.
    private struct Column {
        let topic: TopicID
        let reader: TopicReaderModel
        let nextTitle: String
        let openNext: () -> Void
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

    /// Shows topic 1 (its page 1) in `list`; the next reader is its page 2, from the row's menu, or topic 2 beside the list.
    private func column(of list: SidebarDestination, in hosted: Hosted) throws -> Column {
        let root = hosted.root
        switch list {
        case .tab(.messages):
            let topic = TopicID(category: .privateMessages, topic: 1)
            let thread = messageThread(1)
            root.messages.selected = thread
            let reader = try #require(root.messages.reader(for: thread))
            return Column(topic: topic, reader: reader, nextTitle: "Sujet 1 p2") {
                root.messages.open(thread, at: TopicOpening(target: ReaderTarget(source: .topic(topic), page: 2)))
            }
        case .plus(let entry):
            let open = RootSidebarView.detailOpener(model: root, environment: hosted.environment, entry: entry)
            let topic = TopicID(category: .forum(13), topic: 1)
            open(ReaderTarget(source: .topic(topic)), title: "Sujet 1")
            let reader = try #require(root.detailReaders[entry])
            return Column(topic: topic, reader: reader, nextTitle: "Sujet 2 p1") {
                open(ReaderTarget(source: .topic(TopicID(category: .forum(13), topic: 2))), title: "Sujet 2")
            }
        default:
            let navigation = root.categories
            navigation.selectedSource = .forum(.forum(13), title: "Catégorie 13")
            let topic = try #require(favoriteTopic(1).topicID)
            navigation.selectedTopic = favoriteTopic(1)
            let reader = try #require(navigation.reader(for: favoriteTopic(1)))
            return Column(topic: topic, reader: reader, nextTitle: "Sujet 1 p2") {
                navigation.open(favoriteTopic(1), at: TopicOpening(target: ReaderTarget(source: .topic(topic), page: 2)))
            }
        }
    }

    @Test(arguments: [
        (SidebarDestination.tab(.categories), [Pushed.one, .one, .one, .oneInFlight, .two]),
        (.tab(.messages), [.one, .one, .oneInFlight]),
        (.plus(.bookmarks), [.one, .oneInFlight, .oneInFlight])
    ])
    func aNewReaderIsAloneInTheColumnEveryTime(list: SidebarDestination, rounds: [Pushed]) async throws {
        for (round, pushed) in rounds.enumerated() {
            let hosted = try host(initial: list)
            defer { hosted.window.isHidden = true }
            let window = hosted.window
            let shown = try column(of: list, in: hosted)
            try await push(pushed, over: shown.reader, titled: "Sujet 1 p1", of: shown.topic, in: window)
            shown.openNext()
            let alone = await settle(window) { stack(topped: shown.nextTitle, in: window) == [shown.nextTitle] }
            #expect(alone, "\(list) round \(round), \(pushed): \(stacks(in: window))")
        }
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
            let pushed = try #require(reader.linkedReader)
            linked[entry] = pushed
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

    // MARK: Temporary: the proof run of #2017

    /// Shared by the rounds of both setups.
    private func outcome(replaced title: String, in window: UIWindow, every poll: Duration, noting note: () -> Void) async throws -> String {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(40)
        var keptSince: ContinuousClock.Instant?
        while clock.now < deadline {
            window.layoutIfNeeded()
            note()
            let detail = stacks(in: window).first { $0.first == title }
            if detail?.count == 1 { return "ok" }
            if detail == nil {
                keptSince = nil
            } else if let since = keptSince {
                if clock.now - since > .seconds(4) { return "KEPT" }
            } else {
                keptSince = clock.now
            }
            try await Task.sleep(for: poll)
        }
        return "TIMEOUT"
    }

    /// The scenario of run 51585153893 (`diagRace`), line for line up to the wait for the result.
    private func roundOfTheFailingRun(loaded: Bool) async throws -> String {
        let box = BurnBox(isOn: loaded)
        if loaded {
            for _ in 0..<6 {
                Thread.detachNewThread {
                    var value = 1.0
                    while box.isOn {
                        for _ in 0..<10_000 { value = (value * 1.0001).truncatingRemainder(dividingBy: 97) }
                    }
                    if value == -1 { print(value) }
                }
            }
        }
        defer { box.isOn = false }
        let hosted = try host(initial: .tab(.categories))
        let (window, navigation) = (hosted.window, hosted.root.categories)
        defer { window.isHidden = true }
        var trail: [String] = []
        func note(_ tag: String) {
            let line = "\(tag) \(stacks(in: window).last ?? []) idle \(isIdle(window))"
            if trail.last != line { trail.append(line) }
        }
        navigation.selectedSource = .forum(.forum(13), title: "Catégorie 13")
        let topic = try #require(favoriteTopic(1).topicID)
        navigation.selectedTopic = favoriteTopic(1)
        let first = try #require(navigation.reader(for: favoriteTopic(1)))
        _ = await settle(window) {
            note("root")
            return first.page != nil && stack(topped: "Sujet 1 p1", in: window) != nil
        }
        first.follow(ReaderTarget(source: .topic(topic), page: 4))
        let linked = try #require(first.linkedReader)
        _ = await settle(window) {
            note("push")
            return linked.page != nil && stack(topped: "Sujet 1 p4", in: window)?.count == 2
        }
        _ = await settle(window) {
            note("idle")
            return isIdle(window)
        }
        navigation.open(favoriteTopic(1), at: TopicOpening(target: ReaderTarget(source: .topic(topic), page: 2)))
        let result = try await outcome(replaced: "Sujet 1 p2", in: window, every: .milliseconds(5)) { note("open") }
        return result == "ok" ? result : "\(result) \(trail)"
    }

    /// The scenario of the PR's test, Catégories, one link, its push ended.
    private func roundOfThePullRequest() async throws -> String {
        let hosted = try host(initial: .tab(.categories))
        defer { hosted.window.isHidden = true }
        let window = hosted.window
        let shown = try column(of: .tab(.categories), in: hosted)
        try await push(.one, over: shown.reader, titled: "Sujet 1 p1", of: shown.topic, in: window)
        shown.openNext()
        let result = try await outcome(replaced: shown.nextTitle, in: window, every: .milliseconds(20)) {}
        return result == "ok" ? result : "\(result) \(stacks(in: window))"
    }

    private func proof(expecting code: String) async throws {
        let clock = ContinuousClock()
        let start = clock.now
        var kept: [String: Int] = [:]
        var total: [String: Int] = [:]
        var round = 0
        while clock.now - start < .seconds(5 * 60) {
            DiagColumn.drawn = []
            let setup = ["failing-run idle", "failing-run load", "pull-request"][round % 3]
            let result: String
            switch round % 3 {
            case 0: result = try await roundOfTheFailingRun(loaded: false)
            case 1: result = try await roundOfTheFailingRun(loaded: true)
            default: result = try await roundOfThePullRequest()
            }
            let drawn = DiagColumn.drawn.sorted()
            print("[D2017] round \(round) \(setup) drew \(drawn): \(result)")
            try #require(drawn == [code], "the build is not the expected one")
            total[setup, default: 0] += 1
            if result != "ok" { kept[setup, default: 0] += 1 }
            round += 1
        }
        for setup in total.keys.sorted() {
            print("[D2017] TOTAL \(code) \(setup): \(kept[setup] ?? 0) not ok of \(total[setup] ?? 0)")
        }
    }

    @Test func proofOld() async throws { try await proof(expecting: "old") }

    @Test func proofNew() async throws { try await proof(expecting: "new") }
}

private final class BurnBox: @unchecked Sendable {
    var isOn: Bool

    init(isOn: Bool) { self.isOn = isOn }
}
