import SwiftUI

// #1107 (operator, 2026-11-18): one look for every list (#572's definition). Legacy draws its lists with no explicit style on its
// palette (`Favorites.swift:666`, `MainWindow.swift:663` @ 87fe0d1c); the look is #803's rounded block per section, the Favoris card.
/// The look of every list: one rounded grey card per section, the system's wide side margins (the Favoris look, #803).
enum ListLook {
    /// The opacity of the sidebar's selected destination: the accent at twice `RowTint.strength`, held at
    /// `maxDestinationStrength`. The lists of topics draw legacy's solid row instead (`SelectedTopicRow`, #2036).
    static func destinationStrength(scheme: ColorScheme, contrast: ColorSchemeContrast) -> Double {
        min(RowTint.strength(scheme: scheme, contrast: contrast) * 2, maxDestinationStrength)
    }

    /// The light fill of a row being tapped in a stack (#1679): the system's own fill colour, so a custom row background
    /// (legacy's palette) does not hide the tap's feedback.
    static let pressedRowBackground = Color(uiColor: .systemFill)

    /// The most opaque the sidebar's selection gets: 30 %, dark mode and Increase Contrast included.
    static let maxDestinationStrength = 0.30
}

extension EnvironmentValues {
    /// The list's rows open their reader over the list (a stack), so a selected row is a tap on its way to the push, not a row that
    /// stays selected beside the reader (#1679). Set by `TabSplitWidth` where the tab's split collapsed; false everywhere else.
    @Entry var rowSelectionIsTransient = false
    /// The row is the open topic's in the split, drawn on the solid accent: its texts, icons and capsule turn white (`SelectedTopicRow`).
    @Entry var isOnSelectedTopicRow = false
}

extension ListRowFill: Equatable {
    nonisolated static func == (lhs: ListRowFill, rhs: ListRowFill) -> Bool {
        lhs.card == rhs.card && lhs.showsOpenTopic == rhs.showsOpenTopic
    }
}

// Port of HFRswift/Swift/Common.swift (TopicListRowView: `unreadBadgeTextColor`, `unreadBadgeBackgroundColor`, `stickySymbolColor`,
// `titleForegroundColor`, `secondaryForegroundColor`, `:3371-3393`; the selected background, `:3668-3676`) @ 87fe0d1c. Difference: the
// rectangle is placed from the cell's edges, where Swift's row insets hold what legacy's `contentPadding` does (as `RowTint`).
/// The row of the topic open beside the list: a solid accent rectangle, everything written on it in white.
enum SelectedTopicRow {
    /// The title, the pin and the unread capsule's number.
    static let text = Color.white
    /// The lock, the info line and a detail text.
    static let secondaryText = Color.white.opacity(0.82)
    /// The unread capsule's fill.
    static let capsuleFill = Color.white.opacity(0.22)
    /// The rectangle's corner (`Common.swift:3671`).
    static let cornerRadius: CGFloat = 6
    /// What is left of the card around the rectangle: legacy's row insets (4 or 5 pt, 12 at the sides) less its overflow (2 and 10).
    static let edgeGap: CGFloat = 2
}

/// A row's background: `card`, and over it legacy's solid accent rectangle on the open topic's row.
struct ListRowFill: View {
    let card: Color
    var showsOpenTopic = false

    var body: some View {
        card.overlay {
            if showsOpenTopic {
                RoundedRectangle(cornerRadius: SelectedTopicRow.cornerRadius, style: .continuous)
                    .fill(Color.accentColor)
                    .padding(SelectedTopicRow.edgeGap)
            }
        }
    }
}

/// Sets the list's style and margins. The margins and row backgrounds are values (nil for the system's), so a change of density
/// or palette keeps the list's identity: no reload, no lost scroll position (#1107).
private struct ListLookModifier: ViewModifier {
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    /// Legacy's palette on this list (Catégories, Favoris, category lists; the other lists have none in legacy).
    let legacyPalette: Bool

    func body(content: Content) -> some View {
        // Legacy's list background at the brightness slider (`Common.swift:833-843` @ 87fe0d1c); nil leaves the system's.
        let legacyBackground = legacyPalette ? appearance.legacyListFill(.background, scheme: scheme) : nil
        content
            .listStyle(.insetGrouped)
            .scrollContentBackground(legacyBackground != nil ? .hidden : .automatic)
            .background(legacyBackground ?? Color.clear)
            .densityListMargins()
            .environment(\.listUsesLegacyPalette, legacyPalette)
    }
}

/// The background of the rows: the card's (the system's, or legacy's palette, #1846).
private struct ListLookRows: ViewModifier {
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.listUsesLegacyPalette) private var legacyPalette

    func body(content: Content) -> some View {
        content.listRowBackground(legacyPalette ? appearance.legacyListFill(.row, scheme: scheme) : nil)
    }
}

/// The background of a row a list can select, and the colours of what is written on it.
struct ListLookRow: ViewModifier {
    /// What selecting the row means, which decides what a selected row draws.
    enum Role {
        /// A topic, a conversation, a bookmark or an alert: it stays open beside the list.
        case topic
        /// A category: its topics are pushed over the list. Legacy never marks it (`MainWindow.swift:170-189` @ 87fe0d1c, plain rows).
        case category
        /// A destination of the split's sidebar.
        case destination
    }

    let isSelected: Bool
    var role = Role.topic
    @Environment(\.rowSelectionIsTransient) private var selectionIsTransient
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.backgroundProminence) private var backgroundProminence
    @Environment(\.listUsesLegacyPalette) private var legacyPalette

    /// What a selected row draws. Legacy marks a row selected only by the open topic's id in the split (`isSelected`,
    /// `Common.swift:3395-3397` @ 87fe0d1c), never by the tap: where the tap pushes a screen (the tab root's stack, `TabSplitWidth`;
    /// a category's row) the row shows the system's light press fill until the push (#1679).
    enum Selection: Equatable {
        case none, openTopic, destination, pressed

        /// The rule, apart from the view: `transient` is `\.rowSelectionIsTransient`.
        static func of(isSelected: Bool, transient: Bool, role: Role = .topic) -> Selection {
            guard isSelected else { return .none }
            return switch role {
            case .category: .pressed
            case .topic: transient ? .pressed : .openTopic
            case .destination: transient ? .pressed : .destination
            }
        }
    }

    /// The row's background; nil keeps the card's own. A selected row always sets one, or the list would draw its own selection.
    static func fill(
        _ selection: Selection, scheme: ColorScheme, contrast: ColorSchemeContrast, cardFill: Color?
    ) -> ListRowFill? {
        switch selection {
        case .none: cardFill.map { ListRowFill(card: $0) }
        case .openTopic: ListRowFill(card: cardFill ?? Color(uiColor: .secondarySystemGroupedBackground), showsOpenTopic: true)
        case .destination:
            ListRowFill(card: Color.accentColor.opacity(ListLook.destinationStrength(scheme: scheme, contrast: contrast)))
        case .pressed: ListRowFill(card: ListLook.pressedRowBackground)
        }
    }

    func body(content: Content) -> some View {
        let selection = Selection.of(isSelected: isSelected, transient: selectionIsTransient, role: role)
        // A selected row is a prominent background to the system, which would draw the primary text white on every selection: the
        // rows take their colours from `isOnSelectedTopicRow` instead, on legacy's solid row only.
        content
            .environment(\.backgroundProminence, isSelected ? .standard : backgroundProminence)
            .environment(\.isOnSelectedTopicRow, selection == .openTopic)
            .animation(nil, value: isSelected) // `Common.swift:3690` @ 87fe0d1c
            .listRowBackground(
                Self.fill(
                    selection, scheme: scheme, contrast: contrast,
                    cardFill: legacyPalette ? appearance.legacyListFill(.row, scheme: scheme) : nil
                )
            )
    }
}

extension View {
    /// The look of a list (#1107): the inset-grouped style and its margins. Every list of #572's definition sets it instead of its
    /// own style.
    /// `legacyPalette` is for the three lists whose legacy screen sets `AppThemePalette` (Catégories, Favoris, the category lists):
    /// in dark, their background, cards and head rows follow the brightness slider (#1846).
    func listLook(legacyPalette: Bool = false) -> some View { modifier(ListLookModifier(legacyPalette: legacyPalette)) }

    /// The rows' background in the list's look: put it once around the whole content of the list (`List { Group { … }
    /// .listLookRows() }`). A row's own `listRowBackground` (a selected row's accent) wins over it.
    func listLookRows() -> some View { modifier(ListLookRows()) }

    /// The background of a row of a list with a selection (Catégories, the topic lists, Messages, the Plus lists, the sidebar), and
    /// the colours of what it holds.
    func listLookRow(isSelected: Bool, role: ListLookRow.Role = .topic) -> some View {
        modifier(ListLookRow(isSelected: isSelected, role: role))
    }
}
