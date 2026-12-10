import HFRStorage
import SwiftUI

extension View {
    /// The bar's one primary action (#1830), filled with the accent: under a gallery theme its `accent` labelled in its `onAccent`
    /// (held at 4.5:1 by the theme's contrast rules); under Legacy the app tint labelled in the better of black and white
    /// (`ProminentLabel`), because the tint is a light colour (`dayTint`, brightness 1) on which the system's white label fails
    /// 4.5:1 for most hues. Both through `ThemedProminentButtonStyle`, so the label never depends on the system style. This
    /// mirrors `appProminentButtonStyle` (`ThemeAppearance.swift`) with another Legacy branch: that one keeps `.borderedProminent`
    /// for the rows of the lists. Not prominent: the view unchanged, in the container's style.
    func readerProminent(_ isProminent: Bool) -> some View { modifier(ReaderProminentStyle(isProminent: isProminent)) }
}

/// The label colour on a Legacy accent fill (#1830, 4.5:1).
enum ProminentLabel {
    /// Black or white, whichever contrasts more with `fill`: at least 4.58:1 for any colour.
    static func color(on fill: ThemeColor) -> ThemeColor {
        let (white, black) = (ThemeColor(hex: 0xFFFFFF), ThemeColor(hex: 0x000000))
        return white.contrast(with: fill) >= black.contrast(with: fill) ? white : black
    }
}

private struct ReaderProminentStyle: ViewModifier {
    let isProminent: Bool
    @Environment(\.themeAppearance) private var appearance

    @ViewBuilder func body(content: Content) -> some View {
        if !isProminent {
            content
        } else if let fill = appearance.themeColor(\.accent), let label = appearance.themeColor(\.onAccent) {
            content.buttonStyle(ThemedProminentButtonStyle(fill: Color(uiColor: fill), label: Color(uiColor: label)))
        } else {
            let (day, night) = (appearance.dayAccent, appearance.nightAccent)
            let label = UIColor { ProminentLabel.color(on: $0.userInterfaceStyle == .dark ? night : day).uiColor }
            content.buttonStyle(ThemedProminentButtonStyle(fill: appearance.accentColor, label: Color(uiColor: label)))
        }
    }
}
