import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (`topicBottomBarButtonStyle`, `topicBottomBarCircularIconButtonStyle`, `:7371-7403`)
// @ 87fe0d1c: the system's prominent glass, its label's colour included (#545, which reverses the opaque capsule of #1830).
extension View {
    /// The bar's one primary action, on prominent glass; not prominent, the view unchanged, in the container's style.
    @ViewBuilder
    func readerProminent(_ isProminent: Bool) -> some View {
        if isProminent { buttonStyle(.glassProminent) } else { self }
    }
}
