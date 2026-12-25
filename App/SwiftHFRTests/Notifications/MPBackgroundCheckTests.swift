import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// LOT-140: the background check, from the forum to the notification and the badge (spec "Check"). As legacy, one general
/// notification (#2054), no interval and no « Notifications » setting (#1903).
struct MPBackgroundCheckTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private static let account = Account(pseudo: "fakeuser", isMain: true)

    struct Ready {
        let check: MPBackgroundCheck
        let forum: FakeMPCheckForum
        let delivery: FakeMPDelivery
        let ledger: NotificationLedgerStore
        let settings: InMemorySettingsStore
    }

    private func ready(
        _ readings: [MPForumReading], account: Account? = MPBackgroundCheckTests.account,
        settings: InMemorySettingsStore = InMemorySettingsStore(),
        ledger: NotificationLedgerStore = NotificationLedgerStore(persistence: InMemorySmallStorePersistence())
    ) -> Ready {
        let forum = FakeMPCheckForum(readings)
        let delivery = FakeMPDelivery()
        let check = MPBackgroundCheck(
            currentAccount: { account }, ledger: ledger, settings: settings, forum: forum, delivery: delivery
        )
        return Ready(check: check, forum: forum, delivery: delivery, ledger: ledger, settings: settings)
    }

    /// Runs `count` checks, each one interval after the previous.
    private func run(_ ready: Ready, times count: Int) async -> [MPCheckOutcome] {
        var outcomes: [MPCheckOutcome] = []
        for index in 0..<count {
            outcomes.append(await ready.check.run(now: Self.start.addingTimeInterval(Double(index) * 1800)))
        }
        return outcomes
    }

    /// #1903: what an earlier build stored under `mp_check_interval` and `mp_notifications_enabled` changes nothing: the check
    /// runs and notifies.
    @Test("The removed interval and « Notifications » keys are ignored")
    func removedKeysAreIgnored() async {
        let settings = InMemorySettingsStore(["mp_check_interval": .int(0), "mp_notifications_enabled": .bool(false)])
        let ready = ready([
            MPForumReading(count: 1, page: mpPage(unread: [10], read: [11])),
            MPForumReading(count: 2, page: mpPage(unread: [11, 10]))
        ], settings: settings)
        #expect(await run(ready, times: 2) == [.checked(notifications: 0), .checked(notifications: 1)])
        #expect(await ready.delivery.announcements == 1)
    }

    @Test("No stored account, or a store that cannot be read: nothing is read")
    func noAccount() async {
        let none = ready([MPForumReading(count: 1)], account: nil)
        #expect(await none.check.run(now: Self.start) == .noAccount)
        #expect(none.forum.reads.isEmpty)

        struct Unreadable: Error {}
        let forum = FakeMPCheckForum([MPForumReading(count: 1)])
        let failing = MPBackgroundCheck(
            currentAccount: { throw Unreadable() }, ledger: NotificationLedgerStore(persistence: InMemorySmallStorePersistence()),
            settings: InMemorySettingsStore(), forum: forum, delivery: FakeMPDelivery()
        )
        #expect(await failing.run(now: Self.start) == .noAccount)
        #expect(forum.reads.isEmpty)
    }

    @Test("No minimum between two checks, as legacy: each one reads the forum and stamps the ledger")
    func noInterval() async {
        let ready = ready([MPForumReading(count: 0, page: mpPage(unread: [])), MPForumReading(count: 0, page: mpPage(unread: []))])
        #expect(await ready.check.run(now: Self.start) == .checked(notifications: 0))
        #expect(await ready.check.run(now: Self.start.addingTimeInterval(1)) == .checked(notifications: 0))
        #expect(ready.forum.reads == ["fakeuser", "fakeuser"])
        #expect(await ready.ledger.ledger(for: "fakeuser").lastCheck == Self.start.addingTimeInterval(1))
    }

    @Test("No information (logged out, unknown page, expired, failure): no notification, no badge, nothing recorded")
    func noInformation() async {
        let ready = ready([
            MPForumReading(count: 2, page: mpPage(unread: [1])),
            MPForumReading(),
            MPForumReading(count: 2, page: mpPage(unread: [1, 2]))
        ])
        _ = await ready.check.run(now: Self.start)
        let before = await ready.ledger.ledger(for: "fakeuser")
        #expect(await ready.check.run(now: Self.start.addingTimeInterval(1800)) == .noInformation)
        #expect(await ready.delivery.announcements == 0)
        #expect(await ready.delivery.badges == [2])
        let after = await ready.ledger.ledger(for: "fakeuser")
        #expect(after.unreadThreads == before.unreadThreads)
        #expect(after.unreadPrivateMessages == before.unreadPrivateMessages)
        // The baseline kept: the conversation that becomes unread afterwards is news.
        #expect(await ready.check.run(now: Self.start.addingTimeInterval(3600)) == .checked(notifications: 1))
        #expect(await ready.delivery.announcements == 1)
    }

    @Test("The first check is silent; a conversation that becomes unread is announced once; no change gives nothing")
    func newsOnce() async {
        let ready = ready([
            MPForumReading(count: 1, page: mpPage(unread: [10], read: [11])),
            MPForumReading(count: 2, page: mpPage(unread: [11, 10])),
            MPForumReading(count: 2, page: mpPage(unread: [11, 10]))
        ])
        #expect(await run(ready, times: 3) == [.checked(notifications: 0), .checked(notifications: 1), .checked(notifications: 0)])
        #expect(await ready.delivery.announcements == 1)
        #expect(await ready.delivery.badges == [1, 2, 2])
    }

    @Test("The badge follows the count, or 0 when the badge setting is off")
    func badgeSetting() async {
        let settings = InMemorySettingsStore()
        settings.set(false, for: SettingKey.privateMessageBadge)
        let ready = ready([MPForumReading(count: 3, page: mpPage(unread: [1, 2, 3]))], settings: settings)
        _ = await ready.check.run(now: Self.start)
        #expect(await ready.delivery.badges == [0])
    }

    @Test("The list could not be read: the count is recorded; a rise from a recorded count is announced")
    func listUnreadable() async {
        let ready = ready([
            MPForumReading(count: 1, page: nil),
            MPForumReading(count: 1, page: nil),
            MPForumReading(count: 3, page: nil)
        ])
        // First check: no count recorded before, silent (as the thread baseline).
        #expect(await run(ready, times: 3) == [.checked(notifications: 0), .checked(notifications: 0), .checked(notifications: 1)])
        #expect(await ready.delivery.announcements == 1)
        #expect(await ready.ledger.ledger(for: "fakeuser").unreadPrivateMessages == 3)
    }

    @Test("A count the app recorded is not notified again by a check without the list")
    func countSeenInTheApp() async {
        let ready = ready([MPForumReading(count: 1, page: nil), MPForumReading(count: 3, page: nil)])
        _ = await ready.check.run(now: Self.start)
        await MPNotificationLedger.recordSeen(NotificationSummary(unreadPrivateMessages: 3), account: "fakeuser", store: ready.ledger)
        #expect(await ready.check.run(now: Self.start.addingTimeInterval(1800)) == .checked(notifications: 0))
        #expect(await ready.delivery.announcements == 0)
    }

    @Test("A conversation the app showed unread on page 1 is not notified by the next check")
    func threadSeenInTheApp() async {
        let ready = ready([
            MPForumReading(count: 0, page: mpPage(unread: [], read: [5])), MPForumReading(count: 1, page: mpPage(unread: [5]))
        ])
        _ = await ready.check.run(now: Self.start)
        let seen = MPNotificationLedger.seenSummary(of: mpPage(unread: [5]))
        await MPNotificationLedger.recordSeen(seen, account: "fakeuser", store: ready.ledger)
        #expect(await ready.check.run(now: Self.start.addingTimeInterval(1800)) == .checked(notifications: 0))
        #expect(await ready.delivery.announcements == 0)
    }

    /// An MP list page 1 whose conversation 5 is unread with `replies` replies, last posted `minutes` after `start` (#571).
    private static func unreadPage(replies: Int, minutes: Double) -> PrivateMessageListPage {
        var thread = messageThread(5, unread: true)
        thread.summary.repliesCount = replies
        thread.summary.lastPost = LastPost(author: "pseudo5", path: "/last", date: start.addingTimeInterval(minutes * 60))
        return PrivateMessageListPage(threads: [thread])
    }

    /// Legacy's count does not move for it (`MPBackgroundService.swift:99` @ 87fe0d1c): the MP was announced already (#2054).
    @Test("A reply in a conversation still unread is not announced again; once read, its next reply is")
    func replyInAnUnreadConversation() async {
        let ready = ready([
            MPForumReading(count: 0, page: mpPage(unread: [], read: [5])),
            MPForumReading(count: 1, page: Self.unreadPage(replies: 0, minutes: 1)),
            MPForumReading(count: 1, page: Self.unreadPage(replies: 1, minutes: 2)),
            MPForumReading(count: 0, page: mpPage(unread: [], read: [5])),
            MPForumReading(count: 1, page: Self.unreadPage(replies: 2, minutes: 90))
        ])
        #expect(await run(ready, times: 5) == [0, 1, 0, 0, 1].map(MPCheckOutcome.checked(notifications:)))
        #expect(await ready.delivery.announcements == 2)
    }

    /// Conversation 5 is announced, newer ones push it off page 1, then it is answered and comes back. Still unread, legacy's count does
    /// not move and it says nothing (`MPBackgroundService.swift:99` @ 87fe0d1c).
    @Test("A conversation still unread, pushed off page 1 then answered, is not announced again")
    func anUnreadConversationThatComesBackToPageOne() async {
        let ready = ready([
            MPForumReading(count: 0, page: mpPage(unread: [], read: [5])),
            MPForumReading(count: 1, page: Self.unreadPage(replies: 0, minutes: 1)),
            MPForumReading(count: 2, page: mpPage(unread: [6], read: [7, 8])),
            MPForumReading(count: 2, page: Self.unreadPage(replies: 1, minutes: 90))
        ])
        #expect(await run(ready, times: 4) == [0, 1, 1, 0].map(MPCheckOutcome.checked(notifications:)))
    }

    @Test("Read elsewhere while off page 1, then answered: announced, as the count went down and up", arguments: [1, 2])
    func aConversationReadOffPageOneThenAnswered(unreadElsewhere: Int) async {
        // The count without conversation 5: with one unread left outside the list, 5 stays recorded and the count tells the news.
        let ready = ready([
            MPForumReading(count: 0, page: mpPage(unread: [], read: [5])),
            MPForumReading(count: unreadElsewhere, page: Self.unreadPage(replies: 0, minutes: 1)),
            MPForumReading(count: unreadElsewhere - 1, page: mpPage(unread: [], read: [7, 8])),
            MPForumReading(count: unreadElsewhere, page: Self.unreadPage(replies: 1, minutes: 90))
        ])
        #expect(await run(ready, times: 4) == [0, 1, 0, 1].map(MPCheckOutcome.checked(notifications:)))
    }

    @Test("The list was read and no conversation became unread: nothing, even when the count rose (review r3 #1)")
    func countRoseWithoutNewConversation() async {
        let ready = ready([
            MPForumReading(count: 1, page: mpPage(unread: [10])),
            MPForumReading(count: 2, page: mpPage(unread: [10]))
        ])
        #expect(await run(ready, times: 2) == [.checked(notifications: 0), .checked(notifications: 0)])
        #expect(await ready.delivery.announcements == 0)
    }

    @Test("An MP announced from the count, the list unreadable, is not announced again once the list is read (#2054)")
    func anMPAnnouncedFromTheCountIsNotRepeated() async {
        let ready = ready([
            MPForumReading(count: 0, page: mpPage(unread: [])),
            MPForumReading(count: 1, page: nil),
            MPForumReading(count: 1, page: nil),
            MPForumReading(count: 1, page: mpPage(unread: [10])),
            MPForumReading(count: 1, page: mpPage(unread: [10])),
            MPForumReading(count: 2, page: mpPage(unread: [11, 10]))
        ])
        #expect(await run(ready, times: 6) == [0, 1, 0, 0, 0, 1].map(MPCheckOutcome.checked(notifications:)))
        #expect(await ready.delivery.announcements == 2)
    }

    @Test("A new MP that comes with the first list read after an announcement from the count is announced")
    func aNewMPAfterAnAnnouncementFromTheCount() async {
        let ready = ready([
            MPForumReading(count: 0, page: mpPage(unread: [])),
            MPForumReading(count: 1, page: nil),
            MPForumReading(count: 2, page: mpPage(unread: [11, 10])),
            MPForumReading(count: 2, page: mpPage(unread: [11, 10]))
        ])
        #expect(await run(ready, times: 4) == [0, 1, 1, 0].map(MPCheckOutcome.checked(notifications:)))
    }

    @Test("Several new MPs at once give one notification, legacy's")
    func burst() async {
        let ready = ready([
            MPForumReading(count: 0, page: mpPage(unread: [])),
            MPForumReading(count: 6, page: mpPage(unread: [1, 2, 3, 4, 5, 6]))
        ])
        #expect(await run(ready, times: 2) == [.checked(notifications: 0), .checked(notifications: 1)])
        #expect(await ready.delivery.announcements == 1)
    }
}
