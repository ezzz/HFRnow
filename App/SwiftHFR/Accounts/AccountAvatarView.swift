import SwiftUI
import UIKit

// Port of HFRswift/Swift/AccountMenuViews.swift (AccountAvatarView, `:28-47`) @ 87fe0d1c. Was in the removed « Comptes »
// screen's file (#1951); the account button's label draws it.
/// An account's avatar (decoded by `AccountsModel`), or a placeholder; scales with Dynamic Type.
struct AccountAvatarView: View {
    let image: UIImage?
    /// False in a bar, where legacy's avatar is a fixed 32 pt (`MainToolbar.swift:70-77` @ 87fe0d1c) and a larger one would outgrow it.
    var scales = true
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 32
    private var size: CGFloat { scales ? scaledSize : 32 }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
