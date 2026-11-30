import SwiftUI

/// The sheet's safety, kept for the reader's docked composer in the split (#1568). The composer was a modal sheet beside the list
/// column, so choosing another topic, list or sidebar entry could not tear the reader down with the composer in it; docked, the
/// split's other columns stay live. While the open docked composer would lose something (`blocks`: text that differs from what
/// it opened on, or a send in flight), a tap in those columns switches nothing: it asks the composer's own close question, the
/// one its ✕ asks (« Garder ce texte ? »: keep the draft, delete it or go on typing, #429, UXD-15; `DiscardConfirmation`
/// copies it for sheets), and during a send it does nothing, so the send's outcome is never dropped. Closed, the columns work
/// again; an empty composer blocks nothing (closing it loses nothing). The reader's presenter hands its composer over
/// (`ReaderComposerPresenter`); the split's columns carry the shield (`dockedComposerLeaveShield`), and so does a topic list
/// pushed in one, whose back button is hidden meanwhile (`dockedComposerShieldsPushedScreen`).
@MainActor
@Observable
final class DockedComposerLeaveGuard {
    /// The reader's open docked composer; nil when none is.
    private(set) var composer: ReplyComposerModel?

    /// The presenter docked `composer`.
    func opened(_ composer: ReplyComposerModel) { self.composer = composer }

    /// The presenter's composer `id` went away (closed, moved to a sheet, or the reader left).
    func closed(_ id: ReplyComposerModel.ID) {
        if composer?.id == id { composer = nil }
    }

    /// The other columns are shielded now.
    var isShielding: Bool { composer.map(Self.blocks) ?? false }

    /// Leaving would lose something: a send in flight, or text the composer would ask about on ✕ (`closeNeedsChoice`).
    static func blocks(_ composer: ReplyComposerModel) -> Bool {
        composer.closeReason == nil && (composer.isSending || composer.closeNeedsChoice)
    }

    /// A tap in a shielded column: the ✕'s question, never during a send (`requestClose` refuses then too).
    func tapOutside() async {
        guard let composer, Self.blocks(composer), !composer.isSending else { return }
        await composer.requestClose()
    }
}

extension EnvironmentValues {
    /// The split's guard of its other columns (#1568); nil outside the split root.
    @Entry var dockedComposerLeaveGuard: DockedComposerLeaveGuard?
}

extension View {
    /// Covers this column while `leaveGuard` shields (#1568): its taps ask the composer's close question instead of reaching the
    /// column, and its toolbar items are off.
    func dockedComposerLeaveShield(_ leaveGuard: DockedComposerLeaveGuard) -> some View {
        modifier(DockedComposerLeaveShield(leaveGuard: leaveGuard))
    }

    /// Shields a list screen pushed in a column (#1568, review of #1574), with the split's guard from the environment. In
    /// Catégories the topic list is pushed over the forum list: the column's shield covers the stack's root only (measured on the
    /// Duo simulator: a row of the pushed list took the touch), and its back button (and edge swipe) would clear the source, then
    /// the topic, then the reader with its composer (`NavigationModel.selectedSource`). The back button is hidden meanwhile.
    func dockedComposerShieldsPushedScreen() -> some View {
        modifier(DockedComposerPushedShield())
    }
}

private struct DockedComposerPushedShield: ViewModifier {
    @Environment(\.dockedComposerLeaveGuard) private var leaveGuard

    func body(content: Content) -> some View {
        if let leaveGuard {
            content
                .dockedComposerLeaveShield(leaveGuard)
                .navigationBarBackButtonHidden(leaveGuard.isShielding)
                // A hidden back button leaves the stack's edge swipe on (measured on the Duo simulator), and the swipe's
                // recogniser sits on the stack's view, above the shield.
                .background { PopGestureLock(isLocked: leaveGuard.isShielding) }
        } else {
            content
        }
    }
}

/// Turns off the edge swipe of the navigation controller that shows this view while `isLocked`, and back on after.
private struct PopGestureLock: UIViewRepresentable {
    let isLocked: Bool

    func makeUIView(context: Context) -> LockView { LockView() }

    func updateUIView(_ view: LockView, context: Context) { view.isLocked = isLocked }

    final class LockView: UIView {
        var isLocked = false { didSet { apply() } }
        /// The swipe this view turned off, to turn back on.
        private weak var locked: UIGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { release() } else { apply() }
        }

        private func apply() {
            guard isLocked else { return release() }
            guard locked == nil, window != nil, let swipe = navigationController?.interactivePopGestureRecognizer else { return }
            swipe.isEnabled = false
            locked = swipe
        }

        private func release() {
            locked?.isEnabled = true
            locked = nil
        }

        private var navigationController: UINavigationController? {
            sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UINavigationController }.first
        }
    }
}

private struct DockedComposerLeaveShield: ViewModifier {
    let leaveGuard: DockedComposerLeaveGuard

    func body(content: Content) -> some View {
        let shielding = leaveGuard.isShielding
        content
            .disabled(shielding)
            .accessibilityHidden(shielding)
            .overlay {
                if shielding {
                    Button {
                        Task { await leaveGuard.tapOutside() }
                    } label: {
                        Color.clear.contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .ignoresSafeArea()
                    .accessibilityLabel("Réponse en cours")
                    .accessibilityHint("Termine ou ferme la réponse pour changer de sujet.")
                }
            }
    }
}
