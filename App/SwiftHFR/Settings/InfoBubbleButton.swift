import SwiftUI

/// An `info.circle` button that opens a bubble with a row's explanation: the pattern of « Bouton + » (#1062) and of the iCloud
/// account sync (#1065), instead of a paragraph under the row (operator decision of 2026-11-17). The bubble comes over the
/// screen near the ⓘ, on every device and width (#1457, replacing #1181's sheet on compact width and popover on wide views):
/// `InfoBubbleOverlay` sizes and places it. The label is the button's accessibility label; the bubble's content is read in full.
struct InfoBubbleButton<Bubble: View>: View {
    let label: String
    @ViewBuilder let bubble: () -> Bubble
    @State private var isShown: Bool
    /// The ⓘ's frame in the window, where the bubble opens.
    @State private var anchor = CGRect.zero

    /// `isShown` opens the bubble as soon as the button is on screen (hosted tests and screenshots, which cannot tap).
    init(label: String, isShown: Bool = false, @ViewBuilder bubble: @escaping () -> Bubble) {
        self.label = label
        self.bubble = bubble
        _isShown = State(initialValue: isShown)
    }

    var body: some View {
        Button(label, systemImage: "info.circle") { show(true) }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { anchor = $0 })
            // A cover with a clear background is a layer over the whole window that VoiceOver treats as modal; the bubble draws
            // itself inside it, so nothing of the screen under it moves.
            .fullScreenCover(isPresented: $isShown) {
                InfoBubbleOverlay(anchor: anchor, dismiss: { show(false) }, content: bubble)
                    .presentationBackground(.clear)
            }
    }

    /// Without the cover's slide: the bubble fades in where it is, as a popover does.
    private func show(_ shown: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { isShown = shown }
    }
}

/// A help text of plain paragraphs, as the ⓘ bubbles of Réglages show them.
struct InfoBubbleText: View {
    let paragraphs: [String]

    init(_ paragraphs: [String]) { self.paragraphs = paragraphs }

    var body: some View {
        VStack(alignment: .leading) {
            ForEach(paragraphs, id: \.self) { Text($0) }
        }
        .padding()
        .fixedSize(horizontal: false, vertical: true)
    }
}
