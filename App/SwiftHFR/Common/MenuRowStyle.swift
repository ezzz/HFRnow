import SwiftUI

// Port of HFRswift/Classes/PlusTableViewController.m (`heightForRowAtIndexPath:` `:249-252`, `accessoryType` `:237`) and
// ForumsTableViewController.m (`accessoryType` `:1037`) @ 87fe0d1c. Differences: the chevron is the SwiftUI one, in the system's
// tertiary grey (legacy's disclosure indicator is the system's grey one, not the accent). #825.
/// The metrics of a menu table, a list of entries that each open a screen (Plus, Catégories): legacy's row height and its grey
/// chevron, defined once so every such table keeps them (#825, #836).
enum MenuRowStyle {
    /// A Plus row's height: legacy returns 60 for every row (`PlusTableViewController.m:249-252` @ 87fe0d1c); SwiftUI's own
    /// row is about 44.
    static let plusRowHeight: CGFloat = 60
}

/// The disclosure chevron of a menu row: neutral grey (`.tertiary`), never the accent, hidden from accessibility (the row's
/// own button trait already says it opens something).
struct MenuRowChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .scaledFont(.footnote).fontWeight(.semibold)
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}
