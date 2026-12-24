import SwiftUI

// Port of HFRswift/Swift/Common.swift (TopicListRowView, `:3307-3337, 3602-3650`) and Favorites.swift (`titleBaseSize`, `:1128`) @
// 87fe0d1c: the same sizes in every list, « Mode compact » included (#2053).
/// Text sizes and gaps of a list row (topics, conversations, search results, bookmarks, alerts).
enum ListRowMetrics {
    /// Point size of a title at the default size: legacy's `titleBaseSize` (#1677).
    static let titleBaseSize: CGFloat = 14.3
    /// The text style `titleBaseSize` grows with (Dynamic Type and the type scale).
    static let titleSizeStyle = Font.TextStyle.subheadline
    /// Text style of the info line: legacy's 13 pt footer (`Common.swift:3335-3337`, #1677).
    static let infoStyle = Font.TextStyle.footnote
    /// Vertical space between the lines (`Common.swift:3610`).
    static let lineSpacing: CGFloat = 4
    /// Side of a conversation's avatar, before Dynamic Type and the type scale (`MPListView.swift:883`).
    static let avatarSize: CGFloat = 34
}
