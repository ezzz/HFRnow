import SwiftUI

// Port of HFRswift/Swift/MPListView.swift (MPRowView `nonLuBadge`, :761-772) @ 87fe0d1c. Difference: the font follows the app's text
// size, as every row text (`scaledFont`).
/// The « non lu » capsule of a conversation its correspondent has not read: legacy's own, drawn even where less readable than the
/// #646 contrast colours, as the topic rows' capsule (`UnreadPagesCapsule`).
struct NonLuCapsule: View {
    /// The member has viewed the conversation: the fill is at half opacity.
    let isViewed: Bool

    static let horizontalPadding: CGFloat = 6
    static let verticalPadding: CGFloat = 2

    /// The opacity of the grey fill (`MPListView.swift:770`).
    static func fillOpacity(isViewed: Bool) -> Double { isViewed ? 0.5 : 1 }

    var body: some View {
        Text("non lu")
            .scaledFont(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .padding(.horizontal, Self.horizontalPadding)
            .padding(.vertical, Self.verticalPadding)
            .background(Color(uiColor: .systemGray).opacity(Self.fillOpacity(isViewed: isViewed)), in: .capsule)
    }
}
