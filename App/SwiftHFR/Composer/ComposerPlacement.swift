import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (the reader's composer, `coverVerticalFullScreen`, :5429-5443) @ 87fe0d1c. Differences: none
// (#2032: the iPad's sheet of #855 is gone); a list's new topic keeps its sheet, as legacy's (`MainWindow.swift:904-921` @ 87fe0d1c).
/// How a composer is shown.
enum ComposerPlacement: Equatable {
    /// A sheet over a list (a new topic).
    case sheet
    /// Legacy's full-screen cover over the reader, on an iPhone and on an iPad (#855, #2032).
    case cover
}

/// The settings a composer sheet gives its presentation (a list's composer): legacy's full height (`.large`) and no swipe-down
/// while a send runs. None for legacy's full-screen cover.
struct ComposerSheetSettings: ViewModifier {
    let isSheet: Bool
    /// Blocked while a send runs; otherwise a swipe down closes and the text is kept as the draft (#1943).
    let dismissDisabled: Bool

    func body(content: Content) -> some View {
        if isSheet {
            content
                .presentationDetents([.large])
                .interactiveDismissDisabled(dismissDisabled)
        } else {
            content
        }
    }
}
