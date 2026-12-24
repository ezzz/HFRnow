import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (the notices over the page while a composer, an alert, an AQ or a delete is on its way,
// :5358-5394) @ 87fe0d1c (#2051).
/// Legacy's notice over a page it dims: a spinner and its text on the floating glass card. The dimmed page takes no tap; the bars do.
private struct LoadingPanel: View {
    let text: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.18).ignoresSafeArea()
            ProgressView(text)
                .tint(Color.secondary)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .floatingCard(.glass)
        }
    }
}

extension View {
    /// The notice while there is a `text`, nothing otherwise.
    func loadingPanel(_ text: String?) -> some View {
        overlay {
            if let text { LoadingPanel(text: text) }
        }
    }
}
