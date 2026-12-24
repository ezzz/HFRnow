import SwiftUI

/// Presents one of the reader's composers (a reply, an edit, the author menu's MP) as legacy does, full screen on every device
/// (`coverVerticalFullScreen`, `MessagesView.swift:5429-5443` @ 87fe0d1c, #855, #2032), with the system's `fullScreenCover`. The
/// presenter alone watches the composer's close (once, `initial` for a close that landed before), and clears the binding, which
/// dismisses the cover.
struct ReaderComposerPresenter: ViewModifier {
    @Binding var composer: ReplyComposerModel?
    /// Called once with the composer and the reason, right before it goes away.
    let onClose: (ReplyComposerModel, ReplyComposerModel.CloseReason) -> Void

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $composer) { model in ReplyComposerView(model: model, placement: .cover) }
            .onChange(of: composer?.closeReason, initial: true) { _, reason in
                guard let reason, let model = composer else { return }
                onClose(model, reason)
                composer = nil
            }
    }
}
