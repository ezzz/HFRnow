import HFRModels
import HFRStorage
import SwiftUI

// Port of HFRswift/Swift/Common.swift (AppThemePalette.listBackgroundColor, listRowBackgroundColor, listElevatedBackgroundColor,
// adjustedSurfaceColor, `:833-843, 886-892`; ThemeUserColorStore.adjustedDarkThemeColor, `:693-730`) @ 87fe0d1c, applied where legacy
// applies it: Catégories (`MainWindow.swift:163-194`), the category lists (`:680-790`) and Favoris (`Favorites.swift:430-745`).
// Differences: only the standard dark style (« Plus sombre » and OLED are the user's own choice of surface, no legacy counterpart);
// at 100 % the background and the card set nothing, so the system keeps them (legacy's multiplier 1 returns the same colour); the head
// rows always carry their fill, the one owner of that surface (`MainWindow.swift:680, 697, 708` @ 87fe0d1c).
extension ThemeAppearance {
    /// The three surfaces of legacy's list palette: the list's background, a row's card, and the head rows above the topics.
    enum LegacyListSurface: CaseIterable, Sendable {
        case background
        case row
        case elevatedRow

        /// The floor of the brightness scaling, 0...255 (`adjustedSurfaceColor(minimumWhiteLevel:)`: 0, 12, 20).
        var minimumWhiteLevel: Double {
            switch self {
            case .background: 0
            case .row: 12
            case .elevatedRow: 20
            }
        }

        /// The system colour legacy scales (`systemGroupedBackground`, `secondarySystemGroupedBackground`,
        /// `tertiarySystemGroupedBackground`).
        var systemColor: UIColor {
            switch self {
            case .background: .systemGroupedBackground
            case .row: .secondarySystemGroupedBackground
            case .elevatedRow: .tertiarySystemGroupedBackground
            }
        }
    }

    /// Whether the lists of Catégories, Favoris and the category topics take legacy's palette: Legacy (no gallery theme) in the
    /// standard dark style, where the brightness slider is the user's only say on the surfaces.
    var usesLegacyDarkListPalette: Bool { themeVariants == nil && darkStyle == .standard }

    /// `systemDark` (the system colour of `surface`, resolved dark) scaled by the brightness slider above the surface's floor.
    func legacyDarkSurface(_ surface: LegacyListSurface, systemDark: ThemeColor) -> ThemeColor {
        adjustedDark(systemDark, minimumWhiteLevel: surface.minimumWhiteLevel)
    }

    /// The fill of `surface` in `scheme`, or nil where the system's stays: light, another theme or dark style, and a slider at
    /// 100 % (the scaling would return the system colour) for the background and the card. The head rows (`.elevatedRow`) are
    /// legacy's `tertiarySystemGroupedBackground` at every value, 100 % included: with no fill they would look like cards.
    func legacyListFill(_ surface: LegacyListSurface, scheme: ColorScheme) -> Color? {
        guard scheme == .dark, usesLegacyDarkListPalette else { return nil }
        guard surface == .elevatedRow || darkBrightness != Self.defaultDarkBrightness else { return nil }
        let dark = surface.systemColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        guard dark.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        let system = ThemeColor(red: Double(red), green: Double(green), blue: Double(blue), alpha: Double(alpha))
        return Color(uiColor: legacyDarkSurface(surface, systemDark: system).uiColor)
    }
}

extension EnvironmentValues {
    /// The enclosing list takes legacy's palette (`listLook(legacyPalette: true)`): Catégories, Favoris and the category lists.
    @Entry var listUsesLegacyPalette = false
}

extension View {
    /// A head row of a legacy list (the sub-forum menu, the filter): legacy's elevated surface in dark, the system's elsewhere.
    func legacyElevatedRow() -> some View { modifier(LegacyListRowFill(surface: .elevatedRow)) }
}

private struct LegacyListRowFill: ViewModifier {
    let surface: ThemeAppearance.LegacyListSurface
    @Environment(\.listUsesLegacyPalette) private var usesPalette
    @Environment(\.listLook) private var look
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme

    @ViewBuilder func body(content: Content) -> some View {
        // Nothing is set without a fill, not a nil `listRowBackground`: the row keeps what the list look gave it (dense, « Doux »).
        if usesPalette, look == .classic, let fill = appearance.legacyListFill(surface, scheme: scheme) {
            content.listRowBackground(fill)
        } else {
            content
        }
    }
}
