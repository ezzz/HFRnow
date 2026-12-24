import HFRModels
import SwiftUI

/// The detail column when no topic can be shown: nothing chosen yet, or a row whose link names no topic page.
struct MessagePlaceholderView: View {
    let topic: TopicSummary?
    /// What the column says while nothing is chosen.
    let empty: DetailPlaceholder

    var body: some View {
        if let topic {
            ContentUnavailableView {
                Label(topic.displayTitle, systemImage: "text.bubble")
            } description: {
                Text("Ce sujet ne peut pas être ouvert : son lien n'est pas reconnu.")
            }
        } else {
            DetailPlaceholderView(placeholder: empty)
        }
    }
}

/// `placeholder` on screen.
struct DetailPlaceholderView: View {
    let placeholder: DetailPlaceholder

    var body: some View {
        ContentUnavailableView(placeholder.title, systemImage: placeholder.symbol, description: Text(placeholder.description))
    }
}
