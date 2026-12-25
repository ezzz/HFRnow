import Foundation
import OSLog
import UserNotifications

// Port of HFRswift/Swift/MPBackgroundService.swift (updateAppIconBadge, scheduleNotification, :60-66, 140-160) @ 87fe0d1c. No difference
// in the notification (#2054): one fixed text, no title, no pseudo, no category. The permission request
// (`requestNotificationAuthorization`) is `MPNotificationPrompt`'s and `LiveNotificationPermission`'s (#1172).
/// The live notification center of the MP check: the notification and the icon badge.
struct MPNotificationCenter: MPNotificationDelivering {
    /// The one text of an MP notification (`:100`).
    static let text = "Vous avez un nouveau message privé"

    private static let log = Logger(subsystem: "SwiftHFR", category: "MPNotificationCenter")

    func announceNewMessage() async {
        // 3 s later and under a random identifier, as legacy (`:148-153`).
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: Self.content(),
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            Self.log.error("Notification not added")
        }
    }

    @discardableResult
    func setBadge(_ count: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        // Read before the write: the first launch's count can come while the permission prompt is still on screen (#1060).
        let allowed = await center.notificationSettings().badgeSetting == .enabled
        do {
            try await center.setBadgeCount(max(count, 0))
        } catch {
            Self.log.error("Badge not set")
            return false
        }
        return allowed
    }

    /// The text, the default sound and where a tap leads: the MP list (`:141-146`).
    static func content() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.body = text
        content.sound = .default
        content.userInfo = MPNotificationDestination.list.userInfo
        return content
    }
}
