import SwiftUI

/// What the detail column shows when no page can be built for the selected row: its link names no topic page (#1537).
struct ReaderUnavailableView: View {
    let title: LocalizedStringKey

    var body: some View {
        ContentUnavailableView(title, systemImage: "questionmark.folder").appScreenBackground()
    }
}
