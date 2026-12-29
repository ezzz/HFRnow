import SwiftUI

// Port of HFRswift/Swift/PlusTab.swift (PlusHomeView, `NavigationLink` rows: the system's grey chevron) and
// MainWindow.swift (CategoriesListView, `:170-189`) @ 87fe0d1c. Differences: the screens select a row instead of pushing, so the
// chevron is drawn here, in the system's tertiary grey. #825.
/// The disclosure chevron of a menu row (Plus, Catégories, the archived drafts): neutral grey (`.tertiary`), never the accent, hidden
/// from accessibility (the row's own button trait already says it opens something). The one definition: no chevron image of a
/// screen's own (#825, #836).
struct MenuRowChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .scaledFont(.footnote).fontWeight(.semibold)
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}
