import SwiftUI

/// Presents one of the reader's composers (a reply, an edit, the author menu's MP) at its `ComposerPlacement`. Docked (the
/// modern composer only, #904), the composer is a bottom bar of the reader (`safeAreaInset`, so it rides on the keyboard and
/// the page's safe area ends above it) until it closes, whatever the keyboard does; as a sheet, the system's; as legacy's
/// full-screen cover (an iPhone with the option off, #855), the system's `fullScreenCover`. All three are always attached and
/// the content is never wrapped in a branch: a change of the placement while writing (the switch, flipped in another window)
/// moves the composer without rebuilding the page; a rotation no longer does (#1568: docked at any width). While docked, the
/// open composer is handed to the split's `DockedComposerLeaveGuard` (`dockedComposerLeaveGuard`). The presenter alone watches
/// the composer's close (once, whichever view shows it, `initial` for a close that landed before), and clears the binding, which
/// removes the bar or dismisses the sheet or cover. The page learns about the bar through `dockedComposer`, set only while this
/// presenter's composer is docked. A move between the bar and a sheet rebuilds the composer's view: its text, draft and history
/// are the model's and stay; the "Aa" bar, the chosen height and an image upload in flight are the view's and start over.
struct ReaderComposerPresenter: ViewModifier {
    @Binding var composer: ReplyComposerModel?
    /// Forces a placement (tests); nil follows the device and « Composer moderne ».
    var placement: ComposerPlacement?
    /// Called once with the composer and the reason, right before it goes away.
    let onClose: (ReplyComposerModel, ReplyComposerModel.CloseReason) -> Void
    /// Réglages › Expérimental (#903); nil keeps each option's default (hosted tests, previews).
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?
    /// The idiom `RootLayout` decided for the scene; nil outside the roots (`ComposerPlacement.isPhone`).
    @Environment(\.rootLayoutIdiom) private var rootIdiom: UIUserInterfaceIdiom?
    /// The split's guard of its other columns (#1568); nil outside the split root.
    @Environment(\.dockedComposerLeaveGuard) private var leaveGuard
    @State private var dockedHeight: ComposerHeight?
    @State private var live = LivePlacement()

    func body(content: Content) -> some View {
        content
            // Backstop: the page takes what the bar leaves it, never more. A page with a minimum height (the reader's bottom pull
            // icon once gave it about 135 pt, #1207, fixed at its source in `ReaderStateOverlay`) made the page and the bar
            // together taller than the space above the keyboard, and the stack overflowed both ways, the bar's bottom behind the
            // keyboard (#1285, #1286; iPhone 18 Pro simulator, iOS 27.2). A page that still has one overflows under the bars
            // (its insets are then wrong), never the bar: `ComposerDockedBarRoomHostedTests`.
            .frame(minHeight: 0, maxHeight: .infinity)
            .transformEnvironment(\.dockedComposer) { value in
                if let docked = Self.docked(isDocked: isDocked, composerIsOpen: composer != nil, height: dockedHeight) {
                    value = docked
                }
            }
            // EXPERIMENTAL(modernComposer, #904): replaces legacy's cover, on an iPhone at any width with the option on (#1568), by
            // a bar docked on the keyboard (#853); with the option off, or on an iPad, `isDocked` is false.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isDocked, let model = composer {
                    ReplyComposerView(model: model, placement: .docked)
                        .id(model.id)
                        .transition(.move(edge: .bottom))
                }
            }
            // The action is `@Sendable` (iOS 18.2 SDK on): it writes through the state's binding, never the main-actor view.
            .onPreferenceChange(DockedComposerHeightKey.self) { [height = $dockedHeight] in height.wrappedValue = $0 }
            // The bar's slide only: a sheet animates itself, and the reader under it must not animate what changes with it.
            .animation(isDocked ? .snappy : nil, value: composer?.id)
            .sheet(item: presented(.sheet)) { model in ReplyComposerView(model: model) }
            // Legacy's composer (`MessagesView.swift:5429-5443`, `coverVerticalFullScreen` @ 87fe0d1c, #855).
            .fullScreenCover(item: presented(.cover)) { model in ReplyComposerView(model: model, placement: .cover) }
            .onChange(of: composer?.closeReason, initial: true) { _, reason in
                guard let reason, let model = composer else { return }
                onClose(model, reason)
                composer = nil
            }
            // EXPERIMENTAL(modernComposer, #904): replaces the sheet's modality on the split's other columns (#1568).
            .onChange(of: isDocked ? composer?.id : nil, initial: true) { old, _ in
                if let old { leaveGuard?.closed(old) }
                if isDocked, let composer { leaveGuard?.opened(composer) }
            }
            // A full-screen presentation over the reader (the image viewer) calls both: the guard comes back with the reader.
            .onAppear { if isDocked, let composer { leaveGuard?.opened(composer) } }
            .onDisappear { if let composer { leaveGuard?.closed(composer.id) } }
    }

    /// What the page sees of this presenter's composer: docked and open, its height (partial until the composer says).
    static func docked(isDocked: Bool, composerIsOpen: Bool, height: ComposerHeight?) -> DockedComposer? {
        guard isDocked, composerIsOpen else { return nil }
        return height == .full ? .full : .partial
    }

    private var current: ComposerPlacement {
        placement ?? .reader(experimental: experimental, rootIdiom: rootIdiom)
    }

    private var isDocked: Bool { current == .docked }

    /// The composer while it is shown as `presentation` (a sheet or the cover). One dismissed because the composer moved
    /// elsewhere (the switch flipped while writing; a rotation no longer moves it, #1568) keeps it: SwiftUI calls the setter of
    /// the binding it was presented with, whose own placement is from before the move, so it reads the latest update's placement.
    private func presented(_ presentation: ComposerPlacement) -> Binding<ReplyComposerModel?> {
        let current = current
        live.placement = current // every update builds this binding: the latest placement
        return Binding(
            get: { current == presentation ? composer : nil },
            set: { [live] in if $0 == nil, live.placement == presentation { composer = nil } }
        )
    }

    /// The placement of the presenter's latest update, for a setter SwiftUI calls on an older binding.
    @MainActor
    private final class LivePlacement {
        var placement = ComposerPlacement.sheet
    }
}
