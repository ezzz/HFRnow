import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (the recipient block of `metadataSection`, `:826-831`) @ 87fe0d1c (#2034). Differences: none.
/// Who a new private message goes to, read-only: « Destinataire » over the pseudo.
struct ComposerRecipientRow: View {
    let recipient: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Destinataire").scaledFont(.caption).foregroundStyle(.secondary)
            Text(recipient).scaledFont(.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
