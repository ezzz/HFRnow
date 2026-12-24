import SwiftUI
import UIKit

// Port of HFRswift/Swift/AccountMenuViews.swift (AccountAvatarView, `:28-47`) @ 87fe0d1c.
/// An account's avatar (decoded by `AccountsModel`), or legacy's placeholder, in a circle. The size is fixed, as legacy: 18 pt in
/// the account menu's rows (`:23`), 32 pt in the bar (`MainToolbar.swift:70-77` @ 87fe0d1c).
struct AccountAvatarView: View {
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle")
                    .resizable()
                    .scaledToFit()
                    .padding(2)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}
