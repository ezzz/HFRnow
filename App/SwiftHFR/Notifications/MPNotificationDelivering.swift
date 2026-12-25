/// Where the background check shows what it found: the seam its tests replace (`MPNotificationCenter` in the app).
protocol MPNotificationDelivering: Sendable {
    /// Shows « Vous avez un nouveau message privé ».
    func announceNewMessage() async
    /// Sets the app icon badge; 0 hides it. False when iOS does not show it: no badge permission (yet), or the write failed.
    @discardableResult
    func setBadge(_ count: Int) async -> Bool
}
