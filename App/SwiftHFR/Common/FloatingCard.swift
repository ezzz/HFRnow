import SwiftUI

/// The app's one floating card (#693): the 12-pt rounded surface behind a banner or a progress panel. Every card goes through
/// `floatingCard(_:)`, so the shape and the two surfaces are defined here only (`FloatingCardSourceTests` keeps it so).
enum FloatingCard {
    /// The card's shape; the one place the app spells it (the issue's `git grep "RoundedRectangle(cornerRadius: 12)"` finds only it).
    static var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12) }

    /// The topic search's progress panel, legacy's 14 pt (`TopicSearchSheetView.swift:165` @ 87fe0d1c, #545).
    static var searchPanelShape: RoundedRectangle { RoundedRectangle(cornerRadius: 14) }

    /// What the card is made of.
    enum Surface {
        /// A material: a banner that pushes the content down, with no counterpart in legacy (whose cards are all glass, #545).
        case material
        /// Liquid Glass, as every card of legacy (LOT-185, LOT-186, #545).
        case glass
    }
}

extension View {
    /// Puts the view on the floating card; padding stays with the caller (a banner pads 12, a progress panel the default).
    @ViewBuilder
    func floatingCard(_ surface: FloatingCard.Surface = .material, in shape: RoundedRectangle = FloatingCard.shape) -> some View {
        switch surface {
        case .material: background(.regularMaterial, in: shape)
        case .glass: glassEffect(.regular, in: shape).glassShadow(radius: 12)
        }
    }

    /// The soft shadow legacy draws under its glass surfaces (`hfrGlassSurface`, `HFRswift/Swift/LiquidGlass.swift:31-44` @ 87fe0d1c):
    /// black, 4 pt down. 18 % on a panel or a banner (radius 12, `hfrLoadingPanel` `:70-72`) and on a toast (radius 10,
    /// `hfrToastSurface` `:74-76`), 16 % under a list's pager,
    /// the search banner and the login card (radius 10, the default).
    func glassShadow(opacity: Double = 0.18, radius: CGFloat) -> some View {
        shadow(color: .black.opacity(opacity), radius: radius, y: 4)
    }

    /// The background legacy gives the smiley panel, the image panel and the profile (`presentationGlassBackground`,
    /// `HFRswift/Swift/LiquidGlass.swift:20-29`, set at `AnswerView.swift:2145, 2936` and `MessagesView.swift:5228, 5739, 5946`
    /// @ 87fe0d1c, #545). Goes on the sheet's content.
    func glassSheetBackground() -> some View { presentationBackground(.thinMaterial) }
}

/// HFR's confirmation of a write (a new topic, a private message, a reply), on a floating card above the content, with a close button.
struct ConfirmationBanner: View {
    let text: String
    var surface: FloatingCard.Surface = .material
    let close: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
            Text(text).scaledFont(.subheadline)
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44).contentShape(.rect) // 44 pt target
            }
            .accessibilityLabel("Masquer")
        }
        .padding(12)
        .floatingCard(surface)
        .padding(.horizontal)
    }
}
