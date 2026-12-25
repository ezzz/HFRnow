import Foundation
@testable import SwiftHFR
import Testing

/// LOT-140: where a tap leads and what a notification carries (#2054).
@MainActor
struct MPNotificationRoutingTests {
    @Test("An MP notification opens the list, one an earlier build left with a conversation's number too; another kind opens nothing")
    func everyTapOpensTheList() {
        #expect(MPNotificationDestination.list.userInfo["destination"] as? String == "messages")
        #expect(MPNotificationDestination.list.userInfo.count == 1)
        #expect(MPNotificationDestination(userInfo: MPNotificationDestination.list.userInfo) == .list)
        #expect(MPNotificationDestination(userInfo: ["destination": "messages", "mpTopic": NSNumber(value: 42)]) == .list)
        #expect(MPNotificationDestination(userInfo: [:]) == .list)
        #expect(MPNotificationDestination(userInfo: ["destination": "aq"]) == nil)
    }

    /// `MPBackgroundService.swift:100, 140-146` @ 87fe0d1c: nothing of the MP itself, no pseudo and no title.
    @Test("The notification is legacy's fixed text and nothing else")
    func systemContent() {
        let content = MPNotificationCenter.content()
        #expect(content.body == "Vous avez un nouveau message privé")
        #expect(content.title.isEmpty && content.subtitle.isEmpty && content.categoryIdentifier.isEmpty)
        #expect(content.sound != nil)
        #expect(MPNotificationDestination(userInfo: content.userInfo) == .list)
    }

    @Test("A tap is held until the root takes it, once")
    func router() {
        let router = MPNotificationRouter()
        #expect(router.consume() == nil)
        router.receive(.list)
        #expect(router.pending == .list)
        #expect(router.consume() == .list)
        #expect(router.consume() == nil)
    }

    @Test("The earliest date of the next check is legacy's 60 s after now (`MPBackgroundService.swift:37` @ 87fe0d1c, #1903)")
    func schedule() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        #expect(MPBackgroundScheduler.earliestBeginDate(now: now) == now.addingTimeInterval(60))
        #expect(MPBackgroundScheduler.taskIdentifier == "com.hfrplus.refresh_mp")
    }
}
