import HFRModels
import SwiftUI

// Port of HFRswift/Swift/PollView.swift (PollToolbarButton, :89-121) @ 87fe0d1c. Differences: the glyph on the fill is black or white by
// contrast (`ProminentLabel`, #1830; legacy: the system's white); the bar gives the touch target, not legacy's 32-point frame. GAP-059.
/// What the reader's poll button announces: a vote waits, or only results to read.
enum PollButtonStyle: Equatable {
    case vote, results

    /// As legacy (`PollData.isVotable`): the page carries the voting form.
    init(poll: Poll) {
        self = if case .votable = poll.kind { .vote } else { .results }
    }

    var systemImage: String {
        switch self {
        case .vote: "chart.bar.doc.horizontal.fill"
        case .results: "chart.bar.doc.horizontal"
        }
    }

    /// The filled glass button is the open vote's only.
    var isProminent: Bool { self == .vote }

    var accessibilityLabel: String {
        switch self {
        case .vote: "Sondage, vote disponible"
        case .results: "Sondage, résultats"
        }
    }

    var accessibilityHint: String {
        switch self {
        case .vote: "Ouvre le sondage pour voter"
        case .results: "Ouvre les résultats du sondage"
        }
    }
}

/// The reader's poll button: a filled glass circle while a vote is open, a plain accent symbol for results only.
struct PollToolbarButton: View {
    let style: PollButtonStyle
    let action: () -> Void
    @Environment(\.themeAppearance) private var appearance

    var body: some View {
        Group {
            if style.isProminent {
                Button(action: action) {
                    Label("Sondage", systemImage: style.systemImage)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(appearance.prominentLabelColor)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .controlSize(.small)
                .tint(appearance.accentColor)
            } else {
                Button(action: action) {
                    Label("Sondage", systemImage: style.systemImage).foregroundStyle(appearance.accentColor)
                }
            }
        }
        .accessibilityLabel(style.accessibilityLabel)
        .accessibilityHint(style.accessibilityHint)
    }
}
