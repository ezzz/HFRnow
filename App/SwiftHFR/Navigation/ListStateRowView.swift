import SwiftUI

/// One in-line state row: a `Text` in the list's own body font, red or secondary as legacy's.
struct ListStateRowView: View {
    let row: ListStateRow

    var body: some View {
        switch row {
        case .loading:
            // `AQPlusView.swift:381-388` @ 87fe0d1c: `HStack { Spacer(); ProgressView("Chargement..."); Spacer() }`.
            HStack {
                Spacer()
                ProgressView("Chargement...")
                Spacer()
            }
        case .error(let text):
            Text(text).foregroundStyle(.red)
        case .empty(let text):
            Text(text).foregroundStyle(.secondary)
        }
    }
}
