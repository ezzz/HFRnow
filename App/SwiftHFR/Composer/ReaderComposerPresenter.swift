import SwiftUI

/// Presents one of the reader's composers (a reply, an edit, the author menu's MP) at its `ComposerPlacement`: legacy's
/// full-screen cover on an iPhone (#855), the system's `fullScreenCover`, and a sheet on an iPad. Both are always attached and
/// the content is never wrapped in a branch. The presenter alone watches the composer's close (once, whichever view shows it,
/// `initial` for a close that landed before), and clears the binding, which dismisses the sheet or cover.
struct ReaderComposerPresenter: ViewModifier {
    @Binding var composer: ReplyComposerModel?
    /// Forces a placement (tests); nil follows the device.
    var placement: ComposerPlacement?
    /// Called once with the composer and the reason, right before it goes away.
    let onClose: (ReplyComposerModel, ReplyComposerModel.CloseReason) -> Void
    /// The idiom `RootLayout` decided for the scene; nil outside the roots (`ComposerPlacement.isPhone`).
    @Environment(\.rootLayoutIdiom) private var rootIdiom: UIUserInterfaceIdiom?

    func body(content: Content) -> some View {
        content
            .sheet(item: presented(.sheet)) { model in ReplyComposerView(model: model) }
            // Legacy's composer (`MessagesView.swift:5429-5443`, `coverVerticalFullScreen` @ 87fe0d1c, #855).
            .fullScreenCover(item: presented(.cover)) { model in ReplyComposerView(model: model, placement: .cover) }
            .onChange(of: composer?.closeReason, initial: true) { _, reason in
                guard let reason, let model = composer else { return }
                onClose(model, reason)
                composer = nil
            }
    }

    private var current: ComposerPlacement {
        placement ?? .reader(rootIdiom: rootIdiom)
    }

    /// The composer while it is shown as `presentation` (a sheet or the cover).
    private func presented(_ presentation: ComposerPlacement) -> Binding<ReplyComposerModel?> {
        let current = current
        return Binding(
            get: { current == presentation ? composer : nil },
            set: { if $0 == nil, current == presentation { composer = nil } }
        )
    }
}
