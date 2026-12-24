import SwiftUI
import UIKit

// Port of HFRswift/Swift/AccountMenuViews.swift (AccountMenuRow, `:11-26`) @ 87fe0d1c. The label keeps legacy's structure (a stack
// as title, the avatar view as icon), so the system menu draws the same row from it.
/// An account in the account menu: its avatar (a placeholder when it has none, #1718), then the name, then a check mark on the current
/// account (#1166).
struct AccountMenuRow: View {
    let content: AccountMenuRowContent

    var body: some View {
        Label {
            HStack(spacing: 6) {
                Text(content.name)
                if content.isCurrent {
                    Image(systemName: "checkmark")
                }
            }
        } icon: {
            AccountAvatarView(image: content.avatar, size: 18)
        }
    }
}

/// What a row of the account menu shows.
struct AccountMenuRowContent: Equatable {
    /// The account's name.
    let name: String
    /// The account the app uses: the check mark after the name.
    let isCurrent: Bool
    /// The account's picture, decoded by `AccountsModel`; nil draws the placeholder.
    let avatar: UIImage?

    init(_ account: AccountRow) {
        name = account.displayName
        isCurrent = account.isMain
        avatar = account.avatar
    }
}
