// Port of HFRswift/Swift/Common.swift (MessagesNotificationNavigation) @ 87fe0d1c. No difference: a tap opens the MP list (#2054).
/// Where a tap on an MP notification leads: the list, whatever the notification says. One an earlier build left with a conversation's
/// number opens the list too.
enum MPNotificationDestination: Sendable, Equatable {
    /// The MP list.
    case list

    /// Legacy key and value (`Common.swift:58-59`), so the notifications of both apps read alike.
    static let destinationKey = "destination"
    static let messagesValue = "messages"

    /// Reads a notification's `userInfo`; nil for a notification that is not an MP one. Legacy also opened the list for a
    /// notification without a destination (`HFRplusAppDelegate.m:192-193`); SwiftHFR posts no other kind.
    init?(userInfo: [AnyHashable: Any]) {
        let destination = userInfo[Self.destinationKey] as? String
        guard destination == nil || destination == Self.messagesValue else { return nil }
        self = .list
    }

    /// What the notification carries.
    var userInfo: [AnyHashable: Any] { [Self.destinationKey: Self.messagesValue] }
}
