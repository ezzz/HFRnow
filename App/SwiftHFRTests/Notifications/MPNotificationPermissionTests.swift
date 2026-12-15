import Foundation
@testable import SwiftHFR
import Testing

/// What iOS says about the app's notifications, scripted: no real notification center in unit tests.
actor FakeNotificationPermission: NotificationPermissionReading {
    private(set) var permission: NotificationPermission
    private(set) var requests = 0
    private(set) var reads = 0
    /// What the system prompt answers.
    private let answer: NotificationPermission

    init(_ permission: NotificationPermission, answer: NotificationPermission = .allowed) {
        self.permission = permission
        self.answer = answer
    }

    func current() -> NotificationPermission {
        reads += 1
        return permission
    }

    func requestAuthorization() {
        requests += 1
        permission = answer
    }

    func change(to permission: NotificationPermission) { self.permission = permission }
}

extension NotificationPermission {
    static let allowed = NotificationPermission(authorization: .allowed)
    static let denied = NotificationPermission(authorization: .denied)
    static let notDetermined = NotificationPermission(authorization: .notDetermined)
}
