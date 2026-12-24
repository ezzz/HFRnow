@testable import SwiftHFR
import Testing

/// The account menu's rows, as legacy's `AccountMenuRow` (`AccountMenuViews.swift:11-26` @ 87fe0d1c).
@MainActor
struct AccountMenuRowTests {
    /// #1166: the check mark follows the name of the current account only; no row says it with its icon.
    @Test func onlyTheCurrentAccountIsMarked() {
        let current = AccountRow(id: "user1", displayName: "User1", isMain: true, avatar: nil, status: .valid)
        let other = AccountRow(id: "user2", displayName: "User2", isMain: false, avatar: nil, status: .valid)
        let rows = [current, other].map(AccountMenuRowContent.init)
        #expect(rows.map(\.name) == ["User1", "User2"])
        #expect(rows.map(\.isCurrent) == [true, false])
    }
}
