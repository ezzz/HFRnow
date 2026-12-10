import SwiftUI

// #1107 (operator, 2026-11-18): one look for every list (#572's definition), driven by the switch that draws the rows, so a list
// never mixes the two. Legacy draws its lists with no explicit style on its palette (`Favorites.swift:666`, `MainWindow.swift:663`
// @ 87fe0d1c); the classic look is #803's rounded block per section, the Favoris card.
/// The look of every list: the Favoris card (default) or, behind Réglages › Expérimental › « Lignes denses », the dense look.
enum ListLook: Sendable, Equatable {
    /// One rounded grey card per section, the system's wide side margins (the Favoris look, #803).
    case classic
    /// Rows on the screen's background, side to side, with no card: the dense view (#1107, `DenseListLook`).
    case dense

    /// EXPERIMENTAL(denseRows, #1107): the switch point, the same flag as the rows (`TopicRowStyle.current`); off (or no settings
    /// in the environment), the classic look.
    @MainActor static func current(_ experimental: ExperimentalSettings?) -> ListLook {
        DenseRowFormat.isOn(experimental) ? .dense : .classic
    }

    /// Outer side margin of the list, from the safe-area edge to the card: nil keeps the system's (or the density's), a value
    /// replaces it.
    func outerMargin(_ density: ListDensity) -> CGFloat? {
        switch self {
        case .classic: density.outerMargin
        // EXPERIMENTAL(denseRows, #1107): replaces the card's margin.
        case .dense: DenseListLook.outerMargin
        }
    }

    /// #1073 item 4 (operator, 2026-11-17: a solid accent fill is « un gros bloc de couleur »): the background of a row a list
    /// can select. A selected row is a light accent tint, twice a state pill's strength (`selectedStrength`) so it stays the
    /// strongest mark of the row, and the pill of a super favourite, a flag or an unread MP still shows over it. Nil on an
    /// unselected classic row keeps the card's own background; the dense look's clear row stays clear. Legacy's split-view
    /// topic row is a solid `actionTintColor` rounded rectangle with white text (`Common.swift:3669-3676`, `:3372-3392` @ 87fe0d1c),
    /// so the light tint is the operator's decision, not a port.
    /// `cardFill` is the classic card's colour where the light style tints it (« Doux », #1221); nil keeps the system's.
    func rowBackground(isSelected: Bool, scheme: ColorScheme, contrast: ColorSchemeContrast, cardFill: Color? = nil) -> Color? {
        if isSelected { return Color.accentColor.opacity(Self.selectedStrength(scheme: scheme, contrast: contrast)) }
        return self == .dense ? DenseListLook.rowBackground : cardFill
    }

    /// Opacity of the selected row's tint: twice `RowTint.strength`, held at `maxSelectedStrength`: 0.20 in light, 0.30 in dark and
    /// with Increase Contrast (the cap). It stays a tint and above every pill (the strongest is 0.24).
    static func selectedStrength(scheme: ColorScheme, contrast: ColorSchemeContrast) -> Double {
        min(RowTint.strength(scheme: scheme, contrast: contrast) * 2, maxSelectedStrength)
    }

    /// The light fill of a row being tapped in a stack (#1679): the system's own fill colour, in every look and theme, so a custom
    /// row background (dense, gallery themes, « Doux ») does not hide the tap's feedback.
    static let pressedRowBackground = Color(uiColor: .systemFill)

    /// The most opaque a selection tint gets: 30 %, dark mode and Increase Contrast included.
    static let maxSelectedStrength = 0.30

    /// The inner side inset of a row that keeps the system's vertical insets, and of the section headers: nil keeps the system's.
    func rowSideInset(_ density: ListDensity) -> CGFloat? {
        outerMargin(density) == nil ? nil : density.rowInsets.leading
    }
}

extension EnvironmentValues {
    /// The list's rows open their reader over the list (a stack), so a selected row is a tap on its way to the push, not a row that
    /// stays selected beside the reader (#1679). Set by `TabSplitWidth` where the tab's split collapsed; false everywhere else.
    @Entry var rowSelectionIsTransient = false
    /// The look of the enclosing list, set by `listLook()`.
    @Entry var listLook = ListLook.classic
}

/// Sets the list's style and margins from the look. The style never changes, and the margins and row backgrounds are values (nil
/// for the system's), so switching the look keeps the list's identity: no reload, no lost scroll position (#1107).
private struct ListLookModifier: ViewModifier {
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?
    @Environment(\.screenPaintsLists) private var painted
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    /// Legacy's palette on this list (Catégories, Favoris, category lists; the other lists have none in legacy).
    let legacyPalette: Bool

    func body(content: Content) -> some View {
        let look = ListLook.current(experimental)
        // Legacy's list background at the brightness slider (`Common.swift:833-845` @ 87fe0d1c); nil leaves the system's.
        let legacyBackground = legacyPalette && look == .classic ? appearance.legacyListFill(.background, scheme: scheme) : nil
        // EXPERIMENTAL(denseRows, #1107): the dense look replaces the grouped background by the plain list's, unless a theme or
        // a dark style already paints the screen behind the list. The classic value is the one `AppScreenBackground` set (hidden
        // where it paints, the system's elsewhere), so the classic look is unchanged.
        let hidesBackground = painted || look == .dense || legacyBackground != nil
        content
            .listStyle(.insetGrouped)
            .scrollContentBackground(hidesBackground ? .hidden : .automatic)
            .background(look == .dense && !painted ? DenseListLook.plainBackground : (legacyBackground ?? Color.clear))
            .densityListMargins()
            .environment(\.listLook, look)
            .environment(\.listUsesLegacyPalette, legacyPalette)
    }
}

/// The background of the rows: the card's in the classic look (the system's, or « Doux »'s warm one in light, #1221).
private struct ListLookRows: ViewModifier {
    @Environment(\.listLook) private var look
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.listUsesLegacyPalette) private var legacyPalette

    @ViewBuilder func body(content: Content) -> some View {
        if appearance.listColors != nil {
            // #842: a gallery theme's rows, in this look (`themedListRow`).
            content.themedListRow()
        } else {
            // EXPERIMENTAL(denseRows, #1107): the dense look's clear row replaces the card's background.
            content
                .listRowBackground(
                    look == .dense
                        ? DenseListLook.rowBackground
                        : appearance.lightCardFill(scheme) ?? (legacyPalette ? appearance.legacyListFill(.row, scheme: scheme) : nil)
                )
                .lightStyleSeparators()
        }
    }
}

/// The background of a row a list can select: both looks draw a light tint (`ListLook.rowBackground`). The dense look's clear
/// row would hide the list's selection, and the classic look's system fill is solid.
struct ListLookRow: ViewModifier {
    let isSelected: Bool
    var isAlternate = false
    @Environment(\.rowSelectionIsTransient) private var selectionIsTransient
    @Environment(\.listLook) private var look
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.backgroundProminence) private var backgroundProminence
    @Environment(\.listUsesLegacyPalette) private var legacyPalette

    /// What a selected row draws (#1679). In a stack (the tab root's split collapsed: iPhone, a large iPhone in landscape, a narrow
    /// iPad window; `TabSplitWidth` says so) the selection is the moment before the push, not a row that stays selected: the tint
    /// of #1347 flashed as « un gros bloc de couleur ». The row shows the system's light fill (`pressedRowBackground`) instead;
    /// in the split, and everywhere `TabSplitWidth` does not apply, it keeps the tint. Legacy marks a row selected only by the open
    /// topic's id (`isSelected`, `Common.swift:3395-3397` @ 87fe0d1c), never by the tap.
    enum Selection: Equatable {
        case none, tint, pressed

        /// The rule, apart from the view: `transient` is `\.rowSelectionIsTransient`.
        static func of(isSelected: Bool, transient: Bool) -> Selection {
            isSelected ? (transient ? .pressed : .tint) : .none
        }

        /// What `themedListRow(isSelected:isPressed:)` is given for this selection: the tint is `isSelected`, the press fill `isPressed`.
        var themedFlags: (isSelected: Bool, isPressed: Bool) { (self == .tint, self == .pressed) }
    }

    @ViewBuilder func body(content: Content) -> some View {
        let selection = Selection.of(isSelected: isSelected, transient: selectionIsTransient)
        if appearance.listColors != nil {
            // #842: a gallery theme's row and selection, in this look (`themedListRow`).
            content.themedListRow(
                isSelected: selection.themedFlags.isSelected, isAlternate: isAlternate, isPressed: selection.themedFlags.isPressed
            )
        } else {
            // EXPERIMENTAL(denseRows, #1107): the dense look's clear or selected row replaces the card's background.
            // #1073: the classic look no longer leaves the system's solid accent fill on the selected row (iPad split).
            // A selected row is a prominent background to the system, which draws the primary text white (LOT-126, `ReadTitleStyle`):
            // that is for its solid fill. On the light tint, and on the press fill, the text keeps its normal colours.
            content
                .environment(\.backgroundProminence, isSelected ? .standard : backgroundProminence)
                .listRowBackground(
                    selection == .pressed
                        ? ListLook.pressedRowBackground
                        : look.rowBackground(
                            isSelected: isSelected, scheme: scheme, contrast: contrast,
                            cardFill: appearance.lightCardFill(scheme)
                                ?? (legacyPalette ? appearance.legacyListFill(.row, scheme: scheme) : nil)
                        )
                )
                .lightStyleSeparators()
        }
    }
}

extension View {
    /// The look of a list (#1107): the inset-grouped style, its margins, and the look its rows and headers read. Every list of
    /// #572's definition sets it instead of its own style.
    /// `legacyPalette` is for the three lists whose legacy screen sets `AppThemePalette` (Catégories, Favoris, the category lists):
    /// under Legacy in dark, their background, cards and head rows follow the brightness slider (#1846).
    func listLook(legacyPalette: Bool = false) -> some View { modifier(ListLookModifier(legacyPalette: legacyPalette)) }

    /// The rows' background in the list's look: put it once around the whole content of the list (`List { Group { … }
    /// .listLookRows() }`), so no row keeps the card in the dense look. A row's own `listRowBackground` (a selected row's accent)
    /// wins over it.
    func listLookRows() -> some View { modifier(ListLookRows()) }

    /// The background of a row of a list with a selection (Catégories, the topic lists, Messages): the selected row keeps a
    /// highlight in the dense look (#1107, iPad columns). `isAlternate` marks every other row for the table look (LOT-193).
    func listLookRow(isSelected: Bool, isAlternate: Bool = false) -> some View {
        modifier(ListLookRow(isSelected: isSelected, isAlternate: isAlternate))
    }
}
