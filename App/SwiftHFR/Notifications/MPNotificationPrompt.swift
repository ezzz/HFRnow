// Port of HFRswift/Swift/HFRswiftApp.swift (the launch `.task` calling `requestNotificationAuthorization`, :27-29) @ 87fe0d1c.
// Differences: asked when an account becomes current instead of at every launch (HIG › Privacy, « Requesting permission »;
// GAP-1172, #1172).
/// When the app shows iOS's notification prompt: once an account is current (a stored one restored, a login, a switch), while
/// iOS never asked. Logged out, nothing the app would show needs it. The background check notifies whenever it finds news, as
/// legacy, so no setting decides.
@MainActor
struct MPNotificationPrompt {
    let permission: any NotificationPermissionReading

    /// The app's prompt, over iOS.
    static let live = MPNotificationPrompt(permission: LiveNotificationPermission())

    /// `account` (its key, nil when logged out) became current: shows the prompt when the rule says so. iOS shows it once.
    func accountBecameCurrent(_ account: String?) async {
        guard account != nil else { return }
        let current = await permission.current()
        guard Self.asks(account: account, authorization: current.authorization) else { return }
        await permission.requestAuthorization()
    }

    /// The rule on its inputs: an account, and iOS never asked.
    static func asks(account: String?, authorization: NotificationPermission.Authorization) -> Bool {
        account != nil && authorization == .notDetermined
    }
}
