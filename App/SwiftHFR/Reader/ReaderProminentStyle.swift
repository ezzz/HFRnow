import HFRStorage
import SwiftUI

extension View {
    /// The bar's one primary action (#1830), filled with the app tint and labelled in the better of black and white
    /// (`ProminentLabel`), because the tint is a light colour (`dayTint`, brightness 1) on which the system's white label fails
    /// 4.5:1 for most hues. Through `AccentProminentButtonStyle`, so the label never depends on the system style; the rows of the
    /// lists keep `.borderedProminent`. Not prominent: the view unchanged, in the container's style.
    func readerProminent(_ isProminent: Bool) -> some View { modifier(ReaderProminentStyle(isProminent: isProminent)) }
}

/// The label colour on the accent fill (#1830, 4.5:1).
enum ProminentLabel {
    /// Black or white, whichever contrasts more with `fill`: at least 4.58:1 for any colour.
    static func color(on fill: ThemeColor) -> ThemeColor {
        let (white, black) = (ThemeColor(hex: 0xFFFFFF), ThemeColor(hex: 0x000000))
        return white.contrast(with: fill) >= black.contrast(with: fill) ? white : black
    }
}

extension ThemeAppearance {
    /// The label colour of a control filled with the accent (`ProminentLabel`), resolved in light and dark.
    var prominentLabelColor: Color {
        let (day, night) = (dayAccent, nightAccent)
        return Color(uiColor: UIColor { ProminentLabel.color(on: $0.userInterfaceStyle == .dark ? night : day).uiColor })
    }
}

private struct ReaderProminentStyle: ViewModifier {
    let isProminent: Bool
    @Environment(\.themeAppearance) private var appearance

    @ViewBuilder func body(content: Content) -> some View {
        if !isProminent {
            content
        } else {
            content.buttonStyle(AccentProminentButtonStyle(fill: appearance.accentColor, label: appearance.prominentLabelColor))
        }
    }
}

/// A prominent button that draws its own fill and label colours, so neither depends on how the system style orders them.
struct AccentProminentButtonStyle: ButtonStyle {
    let fill: Color
    let label: Color
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .body) private var horizontal = 14.0
    @ScaledMetric(relativeTo: .body) private var vertical = 7.0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(label)
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .background(fill, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .contentShape(Capsule())
    }
}
