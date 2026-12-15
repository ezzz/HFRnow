import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (composerHeader `:765-819`, composerCloseButtonStyle, composerDraftButtonStyle,
// composerSendButtonStyle `:1704-1745`) @ 87fe0d1c. Differences: the drafts button only where LOT-101 archives drafts (a topic's
// reply); the title follows Dynamic Type; the buttons take the control row tools' diameter, glyph size and weight
// (`ComposerToolSize`, #1126).
/// The composer's top bar, as legacy's (#653): close `xmark` and the drafts `tray` on the left, the title in the middle, send
/// `arrow.up` on the right, greyed while there is nothing to send and a spinner while sending.
struct ComposerHeader: View {
    let title: String
    let isSending: Bool
    let canSend: Bool
    /// LOT-101's drafts of this topic: nil hides the button (legacy shows it only with a draft context).
    let drafts: Drafts?
    let close: () -> Void
    let send: () -> Void
    @Environment(\.listDensity) private var density
    @Environment(\.textScale) private var scale
    @ScaledMetric(relativeTo: .body) private var dynamicType: CGFloat = 1

    /// The most the text size (Dynamic Type times the app's text scale) grows these three buttons: past it they keep that size and
    /// offer the Large Content Viewer, as the system's bars do. At 1.8 the cell is 86 pt at most, so three of them and the bar's
    /// insets fit the narrowest supported width (320 pt) in both rows (#1126).
    static let maxScaleFactor: CGFloat = 1.8

    /// The size of the bar's close, drafts and send buttons: the control row tools' (#1126), one source for both rows, up to
    /// `maxScaleFactor`.
    static func buttonSize(metrics: ComposerBarMetrics) -> ComposerToolSize {
        ComposerToolSize(metrics: metrics.capped(at: maxScaleFactor))
    }

    /// What the bar's sides and the gaps between its buttons take: legacy's bar's 16 pt insets and 8 pt spacing.
    static func reservedWidth(buttons: Int) -> CGFloat {
        32 + 8 * CGFloat(max(0, buttons - 1))
    }

    /// Around the bar: legacy's insets.
    static let insets = EdgeInsets(top: 14, leading: 16, bottom: 6, trailing: 16)

    private var toolSize: ComposerToolSize {
        Self.buttonSize(metrics: ComposerBarMetrics(density: density, scale: scale, dynamicType: dynamicType))
    }

    /// The drafts button's state and action.
    struct Drafts {
        /// Some drafts are archived: the button is prominent, as legacy's.
        let hasDrafts: Bool
        let isEnabled: Bool
        let open: () -> Void
    }

    /// The send button's look: greyed with nothing to send, prominent with something, a spinner while sending.
    struct SendState: Equatable {
        let isEnabled: Bool
        let isProminent: Bool
        let showsSpinner: Bool
        /// VoiceOver's label.
        let label: String

        init(isSending: Bool, canSend: Bool) {
            isEnabled = canSend
            isProminent = canSend
            showsSpinner = isSending
            label = isSending ? "Envoi en cours" : "Envoyer"
        }
    }

    /// Close waits for a send to end.
    static func closeIsEnabled(isSending: Bool) -> Bool { !isSending }

    /// The drafts open once the draft is read, never during a send.
    static func draftsAreEnabled(_ drafts: Drafts, isSending: Bool) -> Bool { drafts.isEnabled && !isSending }

    /// The HIG's minimum hit area, 44 pt.
    /// A constant, so `nonisolated`: `MinimumHitRegion.overhang(of:)` reads it off the main actor (#1364).
    nonisolated static let hitSize: CGFloat = 44

    /// Legacy's bar, the title centred over the row.
    var body: some View {
        HStack(spacing: 8) {
            closeButton
            if let drafts {
                draftsButton(drafts)
            }
            Spacer()
            sendButton
        }
        // An overlay, so the title never widens the bar: it takes what the buttons leave (and none when they take it all).
        .overlay {
            Text(title)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.tail)
                // Room for the close and drafts buttons on each side, whatever the metrics make them (#1126).
                .padding(.horizontal, 2 * toolSize.diameter + 28)
                .accessibilityAddTraits(.isHeader)
                // Drawn over the buttons' row (an overlay, so it never widens the bar): it takes no tap, so the edge of the drafts
                // button under it at large text sizes keeps its own (#1137, review of #1129). No test covers it: a hit test on the
                // overlay needs a device (#893).
                .allowsHitTesting(false)
                .composerProbe(.title)
        }
        .frame(minHeight: 44)
        .padding(Self.insets)
    }

    private var closeButton: some View {
        Button(action: close) { symbol("xmark", circle: .closeCircle) }
            .buttonBorderShape(.circle)
            .buttonStyle(.glass)
            .disabled(!Self.closeIsEnabled(isSending: isSending))
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Fermer")
            .accessibilityShowsLargeContentViewer()
    }

    private func draftsButton(_ drafts: Drafts) -> some View {
        Button(action: drafts.open) { symbol("tray", circle: .draftsCircle) }
            .buttonBorderShape(.circle)
            .modifier(GlassStyle(isProminent: drafts.hasDrafts))
            .disabled(!Self.draftsAreEnabled(drafts, isSending: isSending))
            .accessibilityLabel("Brouillons")
            .accessibilityShowsLargeContentViewer()
    }

    private var sendButton: some View {
        let state = SendState(isSending: isSending, canSend: canSend)
        return Button(action: send) {
            if state.showsSpinner {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: toolSize.diameter, height: toolSize.diameter)
                    .accessibilityLabel(state.label)
            } else {
                symbol("arrow.up", circle: .sendCircle)
            }
        }
        .buttonBorderShape(.circle)
        .modifier(GlassStyle(isProminent: state.isProminent))
        .disabled(!state.isEnabled)
        .accessibilityLabel(state.label)
        .accessibilityShowsLargeContentViewer()
    }

    /// A glyph in the card tools' circle: their diameter, glyph size and weight (#1126); the glass behind it is the bar's own.
    private func symbol(_ name: String, circle: ComposerLayoutProbe.Part) -> some View {
        Image(systemName: name)
            .font(.system(size: toolSize.glyph, weight: ComposerToolSize.glyphWeight))
            .frame(width: toolSize.diameter, height: toolSize.diameter)
            .composerProbe(circle)
    }
}

/// Legacy's glass button, prominent (tinted) when it leads somewhere: the send button with something to send, the drafts
/// button with drafts.
private struct GlassStyle: ViewModifier {
    let isProminent: Bool

    func body(content: Content) -> some View {
        if isProminent { content.buttonStyle(.glassProminent) } else { content.buttonStyle(.glass) }
    }
}
