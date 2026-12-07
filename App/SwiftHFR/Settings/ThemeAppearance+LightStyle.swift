import HFRModels
import HFRStorage
import SwiftUI

/// The light style of the Legacy theme (#1213) and what the « Thème » tiles draw. « Blanc » is today's light look and sends and
/// paints nothing; « Doux » is a warm, low-glare light look.
extension ThemeAppearance {
    /// The background of every screen in the light theme, or nil for the system's (« Blanc »).
    var lightScreenBackground: ThemeColor? {
        switch lightStyle {
        case .blanc: nil
        case .doux: Self.douxPage
        }
    }

    /// « Doux »'s page: an off-white, warmer than white (#1213, validated on the PR's screenshot).
    static let douxPage = ThemeColor(hex: 0xF5F4EF)
    /// « Doux »'s native list rows: a warm white a notch lighter than the page (#1221; `#FBFAF7` holds 16.3:1 for `#1C1C1E` text and
    /// 5.74:1 for the `#636366` secondary text).
    static let douxRow = ThemeColor(hex: 0xFBFAF7)
    /// « Doux »'s list separators: the same warm line the reader draws (`--app-light-separator`).
    static let douxSeparator = ThemeColor(hex: 0xD6D3C8)

    /// The `--app-light-*` variables of the light style: none for « Blanc » (the page keeps its own fallbacks), four for « Doux ». The
    /// default quote has no fill (#819), so there is no quote surface to send.
    /// The secondary text is a notch darker than the system's so it keeps 4.5:1 on the warm surfaces (folded quote, classic
    /// header included, `ThemeLightStyleTests`).
    var lightSurfaces: [(variable: String, color: ThemeColor)] {
        switch lightStyle {
        case .blanc: []
        case .doux: Self.douxSurfaces
        }
    }

    /// « Doux »'s four surfaces: the one list the reader variables and `lightVariableNames` both come from.
    private static let douxSurfaces: [(variable: String, color: ThemeColor)] = [
        ("--app-light-background", douxPage), ("--app-light-placeholder", ThemeColor(hex: 0xE9E7DE)),
        ("--app-light-separator", douxSeparator), ("--app-light-secondary", ThemeColor(hex: 0x636366))
    ]

    /// The names of the light variables, to take off the page when the style goes back to « Blanc »: derived from « Doux »'s surfaces,
    /// so a surface added there is removed on the switch back.
    static let lightVariableNames = douxSurfaces.map(\.variable)

    /// The colours « Doux » gives the native lists (#1221), light appearance only: nil for « Blanc » and for a gallery theme (whose
    /// `listColors` own the lists), so those draw no modifier at all. In dark nothing is set (`lightCardFill`, `lightSeparator`):
    /// the system's card and separators stay as they are, elevated levels included.
    var lightListColors: LightListColors? {
        guard themeVariants == nil, lightStyle == .doux else { return nil }
        return LightListColors(row: Color(uiColor: Self.douxRow.uiColor), separator: Color(uiColor: Self.douxSeparator.uiColor))
    }

    /// « Doux »'s card for a Legacy row in `scheme`: nil in dark, for « Blanc » and for a theme (the system's card).
    func lightCardFill(_ scheme: ColorScheme) -> Color? { scheme == .light ? lightListColors?.row : nil }

    /// « Doux »'s list separator in `scheme`, nil where the system's stays: in dark, and with Increase Contrast (the system's line
    /// darkens then; this fixed warm one would not).
    func lightSeparator(_ scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color? {
        scheme == .light && contrast == .standard ? lightListColors?.separator : nil
    }

    /// What a « Thème » tile draws for the light or the dark variant (#1213): the surface the reader shows (the light style's page,
    /// the dark style's page at the chosen brightness, or a gallery theme's `surface`), a secondary-text colour for its two lines,
    /// and the chosen accent for its dot, so the tiles follow the hue slider live.
    struct TileLook: Equatable {
        /// The page of the mock screen.
        var surface: ThemeColor
        /// The two text lines.
        var line: ThemeColor
        /// The accent dot.
        var dot: ThemeColor
    }

    /// The look of the tile's light or dark half.
    func tileLook(dark: Bool) -> TileLook {
        if let variants = themeVariants {
            let tokens = dark ? variants.dark : variants.light
            return TileLook(
                surface: ThemeColor(rgb: tokens.surface), line: ThemeColor(rgb: tokens.textSecondary),
                dot: ThemeColor(rgb: tokens.accentText)
            )
        }
        if dark {
            let page = readerSurfaces.first { $0.variable == "--app-dark-background" }?.color ?? ThemeColor(hex: 0)
            return TileLook(surface: page, line: Self.darkSecondaryText, dot: nightAccent)
        }
        let secondary = lightSurfaces.first { $0.variable == "--app-light-secondary" }?.color ?? ThemeColor(hex: 0x6C6C70)
        return TileLook(surface: lightScreenBackground ?? ThemeColor(hex: 0xFFFFFF), line: secondary, dot: dayAccent)
    }
}

/// What « Doux » draws on a native list (#1221), in light.
struct LightListColors {
    /// The card of a row (and of the large-title row).
    let row: Color
    /// Row and section separators.
    let separator: Color
}

extension View {
    /// « Doux »'s row and section separators on a Legacy list (#1221); nothing for « Blanc », a gallery theme and dark.
    func lightStyleSeparators() -> some View { modifier(LightStyleSeparators()) }
}

private struct LightStyleSeparators: ViewModifier {
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.listLook) private var look

    func body(content: Content) -> some View {
        // The classic card only: the dense look keeps the system's separators (THEMES.md §3).
        let separator = look == .classic ? appearance.lightSeparator(scheme, contrast: contrast) : nil
        content.listRowSeparatorTint(separator).listSectionSeparatorTint(separator)
    }
}
